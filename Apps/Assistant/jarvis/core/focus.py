"""Focus Mode & distraction nudger for J.A.R.V.I.S.

Inspired by Roamies' ``focus.mjs``:
- Timed work blocks (5–240 minutes) with optional task label.
- Distraction list matching by host/subdomain (when URL is known) or app/window title.
- Streak-gated nudging (``DRIFT_CHECKS=2`` consecutive hits, ``NUDGE_GAP_MS=3 min``
  cooldown) so a quick glance never triggers a nag.
- Safe macOS frontmost-window probe via AppleScript with clean non-GUI fallback.
"""

from __future__ import annotations

import json
import platform
import re
import subprocess
import threading
import time
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

from .paths import get_config_dir

CHECK_SECONDS = 20
DRIFT_CHECKS = 2
NUDGE_GAP_MS = 3 * 60_000
MIN_MINUTES = 5
MAX_MINUTES = 240

DEFAULT_DISTRACTIONS: tuple[str, ...] = (
    "youtube.com",
    "YouTube",
    "reddit.com",
    "x.com",
    "twitter.com",
    "tiktok.com",
    "instagram.com",
    "facebook.com",
    "netflix.com",
    "Netflix",
    "twitch.tv",
    "Twitch",
    "Steam",
    "Epic Games",
    "Roblox",
    "Minecraft",
    "League of Legends",
    "Fortnite",
    "Valorant",
    "Counter-Strike",
    "Battle.net",
    "disneyplus.com",
    "primevideo.com",
    "9gag.com",
)

_DOMAIN_RE = re.compile(r"^[a-z0-9-]+(\.[a-z0-9-]+)+$")
_SELF_APP_RE = re.compile(r"^(?:jarvis|j\.?a\.?r\.?v\.?i\.?s\.?|roamies)$", re.I)


def parse_distractions(text: str) -> list[str]:
    """Parse a comma/semicolon/newline-separated distraction list cleanly."""
    out: list[str] = []
    seen: set[str] = set()
    for raw in re.split(r"[,;\n]", str(text or "")):
        item = raw.strip()
        item = re.sub(r"^https?://", "", item, flags=re.I)
        item = re.sub(r"^www\.", "", item, flags=re.I)
        item = re.sub(r"/.*$", "", item)
        if not (2 <= len(item) <= 60):
            continue
        key = item.lower()
        if key in seen:
            continue
        seen.add(key)
        out.append(item)
        if len(out) >= 60:
            break
    return out


def _host_of(url: str) -> str:
    try:
        candidate = url if re.match(r"^[a-z]+:", url, re.I) else f"https://{url}"
        host = (urlparse(candidate).hostname or "").lower()
        return host[4:] if host.startswith("www.") else host
    except ValueError:
        return ""


def match_distraction(front: dict[str, Any] | None, distractions: list[str] | tuple[str, ...] = DEFAULT_DISTRACTIONS) -> str | None:
    """Return the matching distraction entry for ``front = {app, title, url}``, else ``None``."""
    if not front or not front.get("app"):
        return None
    app_raw = str(front.get("app") or "")
    if _SELF_APP_RE.match(app_raw.strip()):
        return None

    host = _host_of(str(front.get("url") or "")) if front.get("url") else ""
    app_l = app_raw.lower()
    title = str(front.get("title") or "")

    for entry in distractions:
        e = entry.lower()
        if _DOMAIN_RE.match(e):
            if host and (host == e or host.endswith(f".{e}")):
                return entry
            if not host and re.search(rf"(?:^|[^a-z0-9]){re.escape(e)}(?:$|[^a-z0-9])", title, re.I):
                return entry
        elif e in app_l:
            return entry
        elif not host and re.search(rf"(?:^|[^\w]){re.escape(e)}(?:$|[^\w])", title, re.I):
            return entry
    return None


def start_block(minutes: int | float = 25, task: str = "", now_ms: int | None = None) -> dict[str, Any]:
    now = int(time.time() * 1000) if now_ms is None else int(now_ms)
    m = round(min(MAX_MINUTES, max(MIN_MINUTES, float(minutes or 25))))
    return {
        "startedAt": now,
        "until": now + m * 60_000,
        "minutes": m,
        "task": str(task or "").strip()[:120],
        "streak": 0,
        "drifts": 0,
        "nudgedAt": 0,
        "on": None,
    }


def check_block(
    block: dict[str, Any],
    front: dict[str, Any] | None,
    distractions: list[str] | tuple[str, ...] = DEFAULT_DISTRACTIONS,
    now_ms: int | None = None,
) -> dict[str, Any]:
    """Mutate ``block`` for one front-window observation; return ``{end: True}``, ``{nudge: entry}``, or ``{}``."""
    now = int(time.time() * 1000) if now_ms is None else int(now_ms)
    if now >= int(block["until"]):
        return {"end": True}
    hit = match_distraction(front, distractions)
    if not hit:
        block["streak"] = 0
        block["on"] = None
        return {}
    if block.get("on") != hit:
        block["drifts"] = int(block.get("drifts") or 0) + 1
    block["on"] = hit
    block["streak"] = int(block.get("streak") or 0) + 1
    nudged_at = int(block.get("nudgedAt") or 0)
    if block["streak"] >= DRIFT_CHECKS and (nudged_at == 0 or now - nudged_at >= NUDGE_GAP_MS):
        block["nudgedAt"] = now
        return {"nudge": hit}
    return {}


def get_front_window() -> dict[str, str] | None:
    """Best-effort macOS frontmost app & window title inspection (safe headless fallback)."""
    if platform.system() != "Darwin":
        return None
    script = (
        'tell application "System Events"\n'
        '  set frontApp to name of first application process whose frontmost is true\n'
        '  set winTitle to ""\n'
        '  try\n'
        '    set winTitle to name of front window of application process frontApp\n'
        '  end try\n'
        '  return frontApp & "\n" & winTitle\n'
        'end tell'
    )
    try:
        res = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=2)
        if res.returncode != 0:
            return None
        lines = res.stdout.splitlines()
        if not lines:
            return None
        return {
            "app": lines[0].strip(),
            "title": lines[1].strip() if len(lines) > 1 else "",
            "url": "",
        }
    except Exception:
        return None


class FocusManager:
    """Stateful Focus Mode controller persisted to ``<config_dir>/focus.json``."""

    def __init__(self, path: Path | None = None):
        self._file = Path(path) if path is not None else (get_config_dir() / "focus.json")
        self._lock = threading.RLock()
        self._block: dict[str, Any] | None = None
        self._distractions: list[str] = list(DEFAULT_DISTRACTIONS)
        self._load()

    def _load(self) -> None:
        if not self._file.exists():
            return
        try:
            data = json.loads(self._file.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                d = data.get("distractions")
                if isinstance(d, list) and d:
                    self._distractions = [str(x) for x in d]
                b = data.get("block")
                if isinstance(b, dict) and int(b.get("until", 0)) > int(time.time() * 1000):
                    self._block = b
        except (OSError, json.JSONDecodeError, ValueError, TypeError):
            pass

    def _save(self) -> None:
        try:
            self._file.parent.mkdir(parents=True, exist_ok=True)
            self._file.write_text(
                json.dumps({"block": self._block, "distractions": self._distractions}, indent=2),
                encoding="utf-8",
            )
        except OSError:
            pass

    def start(self, minutes: int | float = 25, task: str = "", now_ms: int | None = None) -> dict[str, Any]:
        with self._lock:
            self._block = start_block(minutes, task=task, now_ms=now_ms)
            self._save()
            return self.status(now_ms=now_ms)

    def stop(self) -> dict[str, Any] | None:
        with self._lock:
            prev = self._block
            self._block = None
            self._save()
            return prev

    def set_distractions(self, text: str) -> list[str]:
        parsed = parse_distractions(text)
        with self._lock:
            self._distractions = parsed if parsed else list(DEFAULT_DISTRACTIONS)
            self._save()
            return list(self._distractions)

    def get_distractions(self) -> list[str]:
        with self._lock:
            return list(self._distractions)

    def check(self, front: dict[str, Any] | None = None, now_ms: int | None = None) -> dict[str, Any]:
        with self._lock:
            if not self._block:
                return {"active": False}
            obs = front if front is not None else get_front_window()
            outcome = check_block(self._block, obs, self._distractions, now_ms=now_ms)
            if outcome.get("end"):
                self._block = None
            self._save()
            return {**outcome, "status": self.status(now_ms=now_ms)}

    def status(self, now_ms: int | None = None) -> dict[str, Any]:
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        with self._lock:
            if not self._block:
                return {"active": False, "distractions": list(self._distractions)}
            remaining_ms = max(0, int(self._block["until"]) - now)
            if remaining_ms == 0:
                self._block = None
                self._save()
                return {"active": False, "distractions": list(self._distractions)}
            return {
                "active": True,
                "minutes": self._block["minutes"],
                "task": self._block.get("task", ""),
                "startedAt": self._block["startedAt"],
                "until": self._block["until"],
                "remainingSeconds": remaining_ms // 1000,
                "drifts": int(self._block.get("drifts") or 0),
                "streak": int(self._block.get("streak") or 0),
                "on": self._block.get("on"),
                "distractions": list(self._distractions),
            }
