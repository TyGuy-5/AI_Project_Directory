"""Data-leak redaction, SQLite action audit log, and confirmation gate for J.A.R.V.I.S."""

from __future__ import annotations

import json
import os
import re
import secrets
import sqlite3
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable

from ..core.paths import get_config_dir
from .file_utils import secure_create

HIDDEN = "[hidden]"

# ── Secret Redaction ────────────────────────────────────────

_PATTERNS = (
    re.compile(
        r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|$)",
        re.S,
    ),
    re.compile(r"\b(?:sk|rk|pk)[-_](?:live_|test_)?[A-Za-z0-9_-]{16,}"),
    re.compile(r"\bnvapi-[A-Za-z0-9_-]{20,}"),
    re.compile(r"\brm-[A-Za-z0-9_-]{16,}"),
    re.compile(r"\b(?:ghp|gho|ghu|ghs|github_pat)_[A-Za-z0-9_]{20,}"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b"),
    re.compile(r"\bxox[abpr]-[A-Za-z0-9-]{10,}"),
    re.compile(r"\b\d{8,10}:AA[A-Za-z0-9_-]{30,}"),
    re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]*"),
)

_LABELLED = re.compile(
    r"(?i)\b(password|passcode|passwd|pwd|pin|cvv|cvc|secret|api[ _-]?key|access[ _-]?token|auth[ _-]?token)"
    r"(\s*(?:is|:|=|-)\s*)([^\s&]+)"
)
_OTP = re.compile(
    r"(?i)\b(otp|2fa|two[- ]factor|one[- ]time|verification|security|login|sign[- ]?in|auth\w*|confirmation)\b"
    r"([^.\n\d]{0,40}?)\b(\d{4,8})\b"
)
_CARD = re.compile(r"\b(?:\d[ -]?){12,18}\d\b")

_STRONG_PARTS = frozenset(
    {
        "PASSWORD",
        "PASSWD",
        "PASSPHRASE",
        "PASSCODE",
        "SECRET",
        "SECRETS",
        "TOKEN",
        "CREDENTIAL",
        "CREDENTIALS",
        "AUTHORIZATION",
        "BEARER",
        "ICS",
        "APIKEY",
    }
)
_KEY_QUALIFIERS = frozenset(
    {
        "API",
        "SECRET",
        "PRIVATE",
        "ACCESS",
        "CLIENT",
        "SIGNING",
        "ENCRYPTION",
        "MASTER",
        "AUTH",
        "ACCOUNT",
    }
)
_NAME_SPLIT = re.compile(r"[^A-Za-z0-9]+|(?<=[a-z])(?=[A-Z])")
_WIDE_WORDS = ("KEY", "TOKEN", "PASSWORD", "SECRET", "_ICS")

_JSON_SECRET = re.compile(
    r"(?i)(\"[A-Za-z0-9_.-]*(?:api[_-]?key|access[_-]?token|refresh[_-]?token|"
    r"auth[_-]?token|id[_-]?token|launch[_-]?token|session[_-]?id|sessionid|"
    r"session[_-]?token|secret|password|passwd|cookie|set-cookie|bearer|token|"
    r"authorization)\"\s*:\s*\")((?:\\.|[^\"\\]){4,})(\")"
)
_ENV_LINE = re.compile(r"^([ \t]*(?:export[ \t]+)?)([A-Za-z0-9_.-]+)([ \t]*=)(.*)$")
_COOKIE_HEADER = re.compile(r"(?im)^([ \t]*(?:set-)?cookie[ \t]*:[ \t]*).*$")
_COOKIE_PAIR = re.compile(
    r"(?i)\b(sessionid|session_id|sid|hsid|ssid|apisid|sapisid|__secure-[a-z0-9_-]+|"
    r"xs|s|nid|launch_token|connect\.sid|csrf_token|csrftoken|_gh_sess|"
    r"__requestverificationtoken)(\s*=\s*)([^;&\s\"']+)"
)
_COOKIE_TOKEN = re.compile(r"^[A-Za-z0-9._~+/=-]+$")
_BEARER = re.compile(r"(?i)\b(bearer[ \t]+)([A-Za-z0-9._~+/=-]{8,})")
_AUTH_HEADER = re.compile(r"(?im)^([ \t]*authorization[ \t]*:[ \t]*)(.+)$")
_QUERY_PARAM = re.compile(
    r"(?i)([?&](?:access_token|refresh_token|id_token|api_key|apikey|key|token|"
    r"password|passwd|secret|session|sessionid|auth|authorization|cookie)=)([^&#\s]+)"
)


def _luhn(digits: str) -> bool:
    total, alt = 0, False
    for ch in reversed(digits):
        d = int(ch)
        if alt:
            d = d * 2 - 9 if d > 4 else d * 2
        total += d
        alt = not alt
    return total % 10 == 0


def _name_parts(name: str) -> list[str]:
    return [p.upper() for p in _NAME_SPLIT.split(name or "") if p]


def _name_is_secret(name: str) -> bool:
    parts = _name_parts(name)
    if any(p in _STRONG_PARTS for p in parts):
        return True
    for i, part in enumerate(parts):
        if part == "KEY" and i and parts[i - 1] in _KEY_QUALIFIERS:
            return True
        if part in ("ID", "COOKIE", "SESSION") and i and parts[i - 1] == "SESSION":
            return True
    return False


def _name_names_a_secret(name: str) -> bool:
    upper = (name or "").upper()
    return any(word in upper for word in _WIDE_WORDS)


def _is_cookie_value(value: str) -> bool:
    if not _COOKIE_TOKEN.match(value):
        return False
    has_digit = any(ch.isdigit() for ch in value)
    has_alpha = any(ch.isalpha() for ch in value)
    return (has_digit and has_alpha) or len(value) >= 16


def _looks_like_credential(value: str) -> bool:
    if any(ch.isdigit() for ch in value):
        return True
    if value != value.lower() and value != value.upper():
        return True
    return len(value) >= 32


def _env_secrets() -> list[str]:
    return sorted(
        {
            v.strip()
            for k, v in os.environ.items()
            if _name_names_a_secret(k) and len(v.strip()) >= 8
        },
        key=len,
        reverse=True,
    )


_FILE_SECRETS_CACHE: dict[str, Any] = {"path": None, "stamp": None, "values": []}
_FILE_SECRETS_LOCK = threading.Lock()


def _file_secrets() -> list[str]:
    try:
        path = get_config_dir() / "cloud-keys.env"
        try:
            mtime = path.stat().st_mtime
        except OSError:
            return []
        with _FILE_SECRETS_LOCK:
            if (
                _FILE_SECRETS_CACHE["path"] == path
                and _FILE_SECRETS_CACHE["stamp"] == mtime
            ):
                return list(_FILE_SECRETS_CACHE["values"])
        try:
            text = path.read_text(encoding="utf-8-sig")
        except OSError:
            text = ""
        values: list[str] = []
        for raw in text.splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            v = v.strip().strip("\"'")
            if _name_names_a_secret(k) and len(v) >= 8:
                values.append(v)
        values = sorted(set(values), key=len, reverse=True)
        with _FILE_SECRETS_LOCK:
            _FILE_SECRETS_CACHE.update(path=path, stamp=mtime, values=values)
        return list(values)
    except Exception:
        return []


def _redact_lines(text: str) -> str:
    if "=" not in text:
        return text
    out: list[str] = []
    for line in text.split("\n"):
        m = _ENV_LINE.match(line)
        if m and _name_is_secret(m.group(2)):
            out.append(f"{m.group(1)}{m.group(2)}{m.group(3)}{HIDDEN}")
        else:
            out.append(line)
    return "\n".join(out)


def redact(text: str) -> str:
    """Mask secrets, tokens, keys, credentials, OTPs, and Luhn card numbers."""
    if not text:
        return text
    for value in (*_env_secrets(), *_file_secrets()):
        text = text.replace(value, HIDDEN)
    for pat in _PATTERNS:
        text = pat.sub(HIDDEN, text)
    text = _JSON_SECRET.sub(lambda m: f"{m.group(1)}{HIDDEN}{m.group(3)}", text)
    text = _redact_lines(text)
    text = _COOKIE_HEADER.sub(lambda m: f"{m.group(1)}{HIDDEN}", text)
    text = _COOKIE_PAIR.sub(
        lambda m: (
            f"{m.group(1)}{m.group(2)}{HIDDEN}"
            if _is_cookie_value(m.group(3))
            else m.group(0)
        ),
        text,
    )
    text = _BEARER.sub(
        lambda m: (
            f"{m.group(1)}{HIDDEN}"
            if _looks_like_credential(m.group(2))
            else m.group(0)
        ),
        text,
    )
    text = _LABELLED.sub(lambda m: f"{m.group(1)}{m.group(2)}{HIDDEN}", text)
    text = _OTP.sub(lambda m: f"{m.group(1)}{m.group(2)}{HIDDEN}", text)
    text = _AUTH_HEADER.sub(lambda m: f"{m.group(1)}{HIDDEN}", text)
    text = _QUERY_PARAM.sub(lambda m: f"{m.group(1)}{HIDDEN}", text)

    def _mask_card(m: re.Match[str]) -> str:
        digits = re.sub(r"\D", "", m.group(0))
        return HIDDEN if 13 <= len(digits) <= 19 and _luhn(digits) else m.group(0)

    return _CARD.sub(_mask_card, text)


def looks_secret(text: str) -> bool:
    """Return True if *text* contains content that ``redact()`` would mask."""
    return redact(text) != text


# ── Thread-Safe SQLite Action Audit Log ─────────────────────

_MAX_AUDIT_ROWS = 5000


class ActionAuditLog:
    """Thread-safe SQLite audit log in ``<config_dir>/safety.db`` (5000-row cap)."""

    def __init__(self, db_path: str | Path | None = None):
        if db_path is None:
            resolved = get_config_dir() / "safety.db"
        else:
            resolved = Path(db_path).expanduser() if str(db_path) != ":memory:" else None
        self._db_path = ":memory:" if resolved is None else str(resolved)
        if resolved is not None:
            secure_create(resolved, mode=0o600)
        self._lock = threading.RLock()
        self._conn = sqlite3.connect(self._db_path, timeout=10, check_same_thread=False)
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute(
            """
            CREATE TABLE IF NOT EXISTS actions (
                ts REAL NOT NULL,
                channel TEXT NOT NULL,
                tool TEXT NOT NULL,
                args TEXT NOT NULL,
                result TEXT NOT NULL
            )
            """
        )
        self._conn.commit()

    def log(self, channel: str, tool: str, args: Any, result: str) -> None:
        """Record an action with redacted arguments and result, capped at 5000 rows."""
        if isinstance(args, str):
            raw_args = args
        else:
            try:
                raw_args = json.dumps(args, ensure_ascii=False, default=str)
            except Exception:
                raw_args = str(args)
        row = (
            time.time(),
            str(channel or "cli"),
            str(tool or ""),
            redact(raw_args)[:500],
            redact(str(result or ""))[:500],
        )
        with self._lock:
            with self._conn:
                self._conn.execute(
                    "INSERT INTO actions (ts, channel, tool, args, result) VALUES (?, ?, ?, ?, ?)",
                    row,
                )
                self._conn.execute(
                    f"DELETE FROM actions WHERE rowid <= (SELECT MAX(rowid) - {_MAX_AUDIT_ROWS} FROM actions)"
                )

    def recent(self, limit: int = 100) -> list[dict[str, Any]]:
        """Return most recent audit entries (newest first)."""
        bounded = max(1, min(int(limit), 500))
        with self._lock:
            rows = self._conn.execute(
                "SELECT ts, channel, tool, args, result FROM actions ORDER BY rowid DESC LIMIT ?",
                (bounded,),
            ).fetchall()
        return [
            {
                "ts": r[0],
                "channel": r[1],
                "tool": r[2],
                "args": r[3],
                "result": r[4],
            }
            for r in rows
        ]

    def count(self) -> int:
        with self._lock:
            row = self._conn.execute("SELECT COUNT(*) FROM actions").fetchone()
            return int(row[0]) if row else 0

    def close(self) -> None:
        with self._lock:
            self._conn.close()


# ── Confirmation Gate & Destructive Action Rules ────────────

DEFAULT_CONFIRMATION_TTL = 120

_YES_RE = re.compile(
    r"^\s*(?:yes|y|confirm|confirmed|proceed|approve|approved|ok|okay|do it)\b[\s.!,]*((?:please|sir|jarvis)[\s.!,]*){0,2}$",
    re.I,
)
_NO_RE = re.compile(
    r"^\s*(?:no|n|cancel|abort|deny|denied|stop|nevermind|never mind)\b",
    re.I,
)


@dataclass(slots=True)
class PendingConfirmation:
    token_id: str
    action_type: str
    summary: str
    tool_name: str
    args: str
    callback: Callable[[], Any] | None = None
    created_at: float = field(default_factory=time.time)
    expires_at: float = 0.0
    channel: str = "cli"


class ConfirmationManager:
    """In-memory pending confirmation store with 120s TTL."""

    def __init__(self, ttl_seconds: int = DEFAULT_CONFIRMATION_TTL):
        self.ttl_seconds = max(1, int(ttl_seconds))
        self._lock = threading.RLock()
        self._pending: dict[str, PendingConfirmation] = {}

    def _prune_expired(self, now: float | None = None) -> None:
        now = time.time() if now is None else now
        expired = [k for k, v in self._pending.items() if now > v.expires_at]
        for k in expired:
            self._pending.pop(k, None)

    def create(
        self,
        action_type: str,
        summary: str,
        tool_name: str,
        args: str,
        callback: Callable[[], Any] | None = None,
        *,
        channel: str = "cli",
    ) -> PendingConfirmation:
        now = time.time()
        with self._lock:
            self._prune_expired(now)
            token_id = secrets.token_hex(4)
            while token_id in self._pending:
                token_id = secrets.token_hex(4)
            item = PendingConfirmation(
                token_id=token_id,
                action_type=action_type,
                summary=summary,
                tool_name=tool_name,
                args=args,
                callback=callback,
                created_at=now,
                expires_at=now + self.ttl_seconds,
                channel=channel,
            )
            self._pending[token_id] = item
            return item

    def has_pending(self) -> bool:
        with self._lock:
            self._prune_expired()
            return bool(self._pending)

    def list_pending(self) -> list[PendingConfirmation]:
        with self._lock:
            self._prune_expired()
            return list(self._pending.values())

    def peek(self, token_id: str | None = None) -> PendingConfirmation | None:
        with self._lock:
            self._prune_expired()
            if not self._pending:
                return None
            if token_id:
                return self._pending.get(token_id.strip())
            # Most recent pending confirmation
            return list(self._pending.values())[-1]

    @staticmethod
    def is_affirmative(text: str) -> bool:
        return bool(_YES_RE.match((text or "").strip()))

    @staticmethod
    def is_negative(text: str) -> bool:
        return bool(_NO_RE.match((text or "").strip()))

    def resolve(
        self,
        decision_or_text: str,
        token_id: str | None = None,
    ) -> PendingConfirmation | None:
        """Resolve a pending confirmation by natural reply or explicit decision.

        Returns the approved ``PendingConfirmation`` on affirmative input (removing
        it from pending). On negative input, cancels and removes the pending entry
        and returns ``None``. If the text is neither affirmative nor negative (or
        no matching active entry exists), returns ``None`` without disturbing other
        pending entries.
        """
        raw = (decision_or_text or "").strip()
        with self._lock:
            self._prune_expired()
            if not self._pending:
                return None

            target_id = token_id.strip() if token_id else None
            if target_id is None:
                target_id = list(self._pending.keys())[-1]
            if target_id not in self._pending:
                return None

            if self.is_affirmative(raw):
                return self._pending.pop(target_id)
            if self.is_negative(raw):
                self._pending.pop(target_id, None)
                return None
            return None

    def cancel(self, token_id: str | None = None) -> PendingConfirmation | None:
        """Cancel a specific pending confirmation (or the latest if token_id is None)."""
        with self._lock:
            self._prune_expired()
            if not self._pending:
                return None
            if token_id:
                return self._pending.pop(token_id.strip(), None)
            last_id = list(self._pending.keys())[-1]
            return self._pending.pop(last_id, None)


# ── Exact Hard-Block & Gated Action Rules ───────────────────

_RM_CMD_RE = re.compile(r"(?:^|[;&|]\s*|\bsudo\s+)(?:/bin/)?rm\s+([^;&|\n]+)")


def _rm_flags_and_targets(args_str: str) -> tuple[bool, bool, list[str]]:
    has_r = False
    has_f = False
    targets: list[str] = []
    end_opts = False
    for tok in args_str.split():
        if end_opts:
            targets.append(tok)
            continue
        if tok == "--":
            end_opts = True
            continue
        if tok == "--recursive":
            has_r = True
            continue
        if tok == "--force":
            has_f = True
            continue
        if tok.startswith("-") and not tok.startswith("--") and len(tok) > 1:
            flags = tok[1:]
            if "r" in flags or "R" in flags:
                has_r = True
            if "f" in flags:
                has_f = True
            continue
        targets.append(tok)
    return has_r, has_f, targets


_HARD_BLOCK_SHELL_PATTERNS = (
    (re.compile(r"\bmkfs\b"), "Filesystem formatting command (mkfs)"),
    (re.compile(r"\bdd\s+if="), "Raw disk/block write command (dd if=)"),
    (re.compile(r":\(\)\{:\|:&\};:"), "Fork bomb pattern"),
)

_GATED_SHELL_PATTERNS = (
    re.compile(r"\brm\s+(?:-[a-zA-Z]*[rR]|--recursive\b)"),
    re.compile(r"\bsudo\b"),
    re.compile(r"\bshutdown\b"),
    re.compile(r"\breboot\b"),
    re.compile(r"\bhalt\b"),
    re.compile(r"\bkillall\b"),
    re.compile(r"\bchmod\s+777\b"),
    re.compile(r"(?:curl|wget)[^|]*\|\s*(?:sh|bash|zsh)"),
    re.compile(r">\s*/dev/"),
)


def is_hard_blocked_shell(command: str) -> str | None:
    """Return a refusal reason if *command* matches an unconditionally hard-blocked pattern."""
    cmd = command or ""
    for m in _RM_CMD_RE.finditer(cmd):
        has_r, has_f, targets = _rm_flags_and_targets(m.group(1))
        if has_r and has_f:
            for t in targets:
                cleaned = t.strip("\"'")
                if cleaned in ("/", "/*", "//") or (
                    cleaned.startswith("/") and set(cleaned) <= {"/", "*"}
                ):
                    return "Destructive root filesystem deletion (rm -rf /)"
    for pattern, reason in _HARD_BLOCK_SHELL_PATTERNS:
        if pattern.search(cmd):
            return reason
    return None


def needs_shell_confirmation(command: str) -> bool:
    """Return True if *command* requires explicit confirmation before execution."""
    cmd = command or ""
    for m in _RM_CMD_RE.finditer(cmd):
        has_r, _has_f, _targets = _rm_flags_and_targets(m.group(1))
        if has_r:
            return True
    return any(pat.search(cmd) for pat in _GATED_SHELL_PATTERNS)


def needs_tool_confirmation(
    tool_name: str,
    args: str,
    *,
    confirm_destructive_memory: bool = False,
    via_web: bool = False,
) -> tuple[bool, str]:
    """Evaluate whether a tool invocation requires confirmation.

    Returns ``(requires_confirmation, human_summary)``.
    """
    name = (tool_name or "").strip().lower()
    raw_args = (args or "").strip()
    lower_args = raw_args.lower()

    if name == "shell":
        if needs_shell_confirmation(raw_args):
            return True, f"Execute dangerous shell command: {raw_args}"
        return False, ""

    if name == "uninstall" and "--trash" in lower_args:
        return True, f"Trash application via /uninstall: {raw_args}"

    if name == "clean" and "empty-trash" in lower_args:
        return True, "Empty macOS Trash (/clean empty-trash)"

    if name == "quitapps" and "all-others" in lower_args:
        return True, "Quit all other running applications (/quitapps all-others)"

    if name == "toggle":
        tokens = lower_args.split()
        if tokens and tokens[0] in ("lock", "trash"):
            return True, f"System toggle action: /toggle {raw_args}"

    if name == "pilot":
        if "--dry-run" not in lower_args and "dry_run" not in lower_args and not lower_args.startswith("dry "):
            risky = risky_kind(raw_args)
            if risky:
                return True, f"Run HIGH-RISK UI action ('{risky}'): /pilot {raw_args}"
            return True, f"Run UI automation action: /pilot {raw_args}"

    if name == "mv":
        parts = raw_args.split(None, 1)
        if len(parts) == 2:
            dest = Path(os.path.expanduser(parts[1].strip("\"'")))
            if dest.exists():
                return True, f"Overwrite existing destination via /mv: {dest}"

    if name == "write":
        if "--force" not in lower_args:
            parts = raw_args.split(None, 1)
            if parts:
                target = Path(os.path.expanduser(parts[0].strip("\"'")))
                try:
                    if target.exists() and target.is_file() and target.stat().st_size > 0:
                        return True, f"Overwrite existing non-empty file via /write: {target}"
                except OSError:
                    pass

    if name == "delnote" and (confirm_destructive_memory or via_web):
        return True, f"Delete note #{raw_args}"

    return False, ""


# ── Risky UI Click Detection (adapted from Roamies safety.mjs) ───────────

_RISKY_CLICK_RE = re.compile(
    r"(?:^|[^\w])(delete|remove|erase|destroy|wipe|reset|deactivate|"
    r"close (?:my |your )?account|"
    r"cancel (?:my |your |the )?(?:subscription|plan|membership|account|order)|"
    r"unsubscribe|pay|purchase|buy|place (?:the |your )?order|checkout|check out|"
    r"confirm (?:payment|order|purchase|transfer)|send|transfer|withdraw|"
    r"uninstall|empty trash|discard|sign out|log out|logout|format|revoke|publish|"
    r"eliminar|borrar|pagar|comprar|enviar|supprimer|effacer|payer|acheter|"
    r"l[oö]schen|entfernen|bezahlen|kaufen|senden)(?![\w])",
    re.I,
)


def is_risky_click(label: str) -> bool:
    """Return True if a UI button/control label implies deletion, payment, sending, or sign-out."""
    return bool(_RISKY_CLICK_RE.search(label or ""))


def risky_kind(label: str) -> str | None:
    """Return the normalized risky-action category (e.g. ``'delete'``, ``'pay'``), or ``None``."""
    m = _RISKY_CLICK_RE.search(label or "")
    if not m:
        return None
    return re.sub(r"\s+", " ", (m.group(1) or m.group(0)).lower()).strip()


__all__ = [
    "ActionAuditLog",
    "ConfirmationManager",
    "DEFAULT_CONFIRMATION_TTL",
    "HIDDEN",
    "PendingConfirmation",
    "is_hard_blocked_shell",
    "is_risky_click",
    "looks_secret",
    "needs_shell_confirmation",
    "needs_tool_confirmation",
    "redact",
    "risky_kind",
]
