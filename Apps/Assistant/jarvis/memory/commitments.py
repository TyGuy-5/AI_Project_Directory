"""Commitments, repeating reminders, and snooze subsystem for J.A.R.V.I.S.

Inspired by Roamies' ``store.mjs`` and ``snooze.mjs``:
- Natural due-time parsing (``in 15m``, ``in 1h30m``, ``in 2 days``, ``tomorrow``,
  ``tonight``, ``YYYY-MM-DD``, ``YYYY-MM-DDTHH:MM``).
- DST-safe local calendar recurrence rules (``daily``, ``weekdays``, ``weekly``,
  ``monthly``, ``yearly``, ``every 2 hours``, ``every 3 days``, ``mon,wed,fri``).
- Smart snoozing targeting the most recently fired reminder within 30 minutes
  (``keep_series=True`` shifts only the current occurrence on repeating series).
- Today / Later grouping with overdue flags and completed-today strikethrough.
- Cross-process ``fcntl.flock`` locking, reload-before-write, atomic ``os.replace``.
"""

from __future__ import annotations

import calendar
import json
import os
import re
import secrets
import sys
import tempfile
import threading
import time
from contextlib import contextmanager
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Iterator

from ..core.paths import get_config_dir

if sys.platform != "win32":
    import fcntl

SNOOZE_WINDOW_MS = 30 * 60_000
MIN_REPEAT_MS = 5 * 60_000
COMMITMENT_CAP = 200

_UNIT_MS: dict[str, int] = {
    "s": 1_000,
    "sec": 1_000,
    "secs": 1_000,
    "second": 1_000,
    "seconds": 1_000,
    "m": 60_000,
    "min": 60_000,
    "mins": 60_000,
    "minute": 60_000,
    "minutes": 60_000,
    "h": 3_600_000,
    "hr": 3_600_000,
    "hrs": 3_600_000,
    "hour": 3_600_000,
    "hours": 3_600_000,
    "d": 86_400_000,
    "day": 86_400_000,
    "days": 86_400_000,
}

# Python weekday(): Monday=0 .. Sunday=6; we normalize JS-style Sunday=0 .. Saturday=6
# inside the rule dictionary so behavior matches cleanly.
_DAYS = ("sun", "mon", "tue", "wed", "thu", "fri", "sat")
_DAY_WORDS: dict[str, int] = {
    "sun": 0, "sunday": 0, "sundays": 0,
    "mon": 1, "monday": 1, "mondays": 1,
    "tue": 2, "tues": 2, "tuesday": 2, "tuesdays": 2,
    "wed": 3, "wednesday": 3, "wednesdays": 3,
    "thu": 4, "thur": 4, "thurs": 4, "thursday": 4, "thursdays": 4,
    "fri": 5, "friday": 5, "fridays": 5,
    "sat": 6, "saturday": 6, "saturdays": 6,
}

_REL_PAIR_RE = re.compile(r"(\d+(?:\.\d+)?)\s*([a-z]+)")
_REL_FULL_RE = re.compile(r"^in\s+((?:\d+(?:\.\d+)?\s*[a-z]+\s*)+)$")
_EVERY_RE = re.compile(r"^every\s+(\d+)\s*([a-z]+)$")
_DATE_ONLY_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
_TIME_12H_RE = re.compile(r"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$")
_TIME_24H_RE = re.compile(r"^(\d{1,2}):(\d{2})$")
_TOMORROW_AT_RE = re.compile(r"^tomorrow(?:\s+(?:at\s+)?(.+))?$")
_TONIGHT_AT_RE = re.compile(r"^tonight(?:\s+(?:at\s+)?(.+))?$")
_TODAY_AT_RE = re.compile(r"^today\s+(?:at\s+)?(.+)$")


def _js_weekday(dt: datetime) -> int:
    """Convert Python weekday (Mon=0..Sun=6) to Sun=0..Sat=6."""
    return (dt.weekday() + 1) % 7


def start_of_day_ms(ms: int) -> int:
    dt = datetime.fromtimestamp(ms / 1000.0)
    midnight = dt.replace(hour=0, minute=0, second=0, microsecond=0)
    return int(midnight.timestamp() * 1000)


def _parse_clock(text: str) -> tuple[int, int] | None:
    s = text.strip().lower()
    m12 = _TIME_12H_RE.match(s)
    if m12:
        h = int(m12.group(1))
        m = int(m12.group(2) or 0)
        ampm = m12.group(3)
        if not (1 <= h <= 12 and 0 <= m <= 59):
            return None
        if ampm == "am":
            h = 0 if h == 12 else h
        else:
            h = 12 if h == 12 else h + 12
        return h, m
    m24 = _TIME_24H_RE.match(s)
    if m24:
        h, m = int(m24.group(1)), int(m24.group(2))
        if 0 <= h <= 23 and 0 <= m <= 59:
            return h, m
    return None


def parse_due(due: Any, now_ms: int | None = None) -> int | None:
    """Parse a due time into epoch milliseconds.

    Returns ``None`` for empty input, or raises ``ValueError`` if unreadable.
    """
    if due is None or str(due).strip() == "":
        return None
    now = int(time.time() * 1000) if now_ms is None else int(now_ms)
    raw = str(due).strip()
    s = re.sub(r"\s+", " ", raw.lower())

    # "in 90s", "in 5m", "in 1h30m", "in 2 days"
    rel = _REL_FULL_RE.match(s)
    if rel:
        total_ms = 0.0
        for num_s, unit in _REL_PAIR_RE.findall(rel.group(1)):
            mult = _UNIT_MS.get(unit)
            if mult is None:
                raise ValueError(f"Unknown duration unit '{unit}' in '{raw}'")
            total_ms += float(num_s) * mult
        if total_ms <= 0:
            raise ValueError(f"Duration must be positive in '{raw}'")
        return int(now + total_ms)

    now_dt = datetime.fromtimestamp(now / 1000.0)

    # "tomorrow [at 9am]"
    mt = _TOMORROW_AT_RE.match(s)
    if mt:
        h, m = (9, 0)
        if mt.group(1):
            parsed = _parse_clock(mt.group(1))
            if parsed is None:
                raise ValueError(f"Invalid time '{mt.group(1)}' in '{raw}'")
            h, m = parsed
        target = (now_dt + timedelta(days=1)).replace(hour=h, minute=m, second=0, microsecond=0)
        return int(target.timestamp() * 1000)

    # "tonight [at 9pm]"
    mn = _TONIGHT_AT_RE.match(s)
    if mn:
        h, m = (20, 0)
        if mn.group(1):
            parsed = _parse_clock(mn.group(1))
            if parsed is None:
                raise ValueError(f"Invalid time '{mn.group(1)}' in '{raw}'")
            h, m = parsed
        target = now_dt.replace(hour=h, minute=m, second=0, microsecond=0)
        if int(target.timestamp() * 1000) <= now:
            target += timedelta(days=1)
        return int(target.timestamp() * 1000)

    # "today at 3pm"
    md = _TODAY_AT_RE.match(s)
    if md:
        parsed = _parse_clock(md.group(1))
        if parsed is None:
            raise ValueError(f"Invalid time '{md.group(1)}' in '{raw}'")
        h, m = parsed
        target = now_dt.replace(hour=h, minute=m, second=0, microsecond=0)
        return int(target.timestamp() * 1000)

    # Bare clock like "3pm" or "15:30" (today if ahead, else tomorrow)
    bare_clock = _parse_clock(s)
    if bare_clock is not None:
        h, m = bare_clock
        target = now_dt.replace(hour=h, minute=m, second=0, microsecond=0)
        if int(target.timestamp() * 1000) <= now:
            target += timedelta(days=1)
        return int(target.timestamp() * 1000)

    # Date only: YYYY-MM-DD -> 10:00 local
    if _DATE_ONLY_RE.match(s):
        dt = datetime.fromisoformat(f"{s}T10:00:00")
        return int(dt.timestamp() * 1000)

    # Full ISO timestamp (with optional trailing Z)
    iso = raw[:-1] + "+00:00" if raw.endswith("Z") else raw
    try:
        dt = datetime.fromisoformat(iso)
        return int(dt.timestamp() * 1000)
    except ValueError as exc:
        raise ValueError(f"Unreadable due time '{raw}'") from exc


def parse_repeat(text: Any) -> tuple[str, dict[str, Any]] | None:
    """Parse repeat text into ``(canonical_spec, rule_dict)`` or ``None`` for no repeat.

    Raises ``ValueError`` if unreadable or shorter than ``MIN_REPEAT_MS``.
    """
    if text is None:
        return None
    s = re.sub(r"\s+", " ", str(text).strip().lower())
    s = re.sub(r"^(?:repeat(?:s|ing)?|recurring)\s+", "", s)
    if s in ("", "none", "never", "no", "off"):
        return None

    named = {
        "daily": "daily",
        "every day": "daily",
        "each day": "daily",
        "weekdays": "weekdays",
        "every weekday": "weekdays",
        "on weekdays": "weekdays",
        "weekly": "weekly",
        "every week": "weekly",
        "monthly": "monthly",
        "every month": "monthly",
        "yearly": "yearly",
        "annually": "yearly",
        "every year": "yearly",
        "hourly": "every 1 hour",
        "every hour": "every 1 hour",
        "weekends": "sat,sun",
        "every weekend": "sat,sun",
        "on weekends": "sat,sun",
        "fortnightly": "every 2 weeks",
    }
    s = named.get(s, s)

    if s == "daily":
        return ("daily", {"days": 1})
    if s == "weekdays":
        return ("weekdays", {"days": 1, "on": [1, 2, 3, 4, 5]})
    if s == "weekly":
        return ("weekly", {"days": 7})
    if s == "monthly":
        return ("monthly", {"months": 1})
    if s == "yearly":
        return ("yearly", {"months": 12})

    em = _EVERY_RE.match(s)
    if em:
        n = int(em.group(1))
        u = em.group(2).rstrip("s")
        if not (1 <= n <= 1000):
            raise ValueError(f"Repeat count out of range: {n}")

        def _plural(w: str) -> str:
            return f"every {n} {w}{'' if n == 1 else 's'}"

        if u in ("m", "min", "minute", "h", "hr", "hour"):
            unit = "hour" if u.startswith("h") else "minute"
            ms = n * (3_600_000 if unit == "hour" else 60_000)
            if ms < MIN_REPEAT_MS:
                raise ValueError("Repeat interval must be at least 5 minutes.")
            return (_plural(unit), {"ms": ms})
        if u in ("d", "day"):
            return ("daily" if n == 1 else _plural("day"), {"days": n})
        if u in ("w", "wk", "week"):
            return ("weekly" if n == 1 else _plural("week"), {"days": 7 * n})
        if u in ("mo", "month"):
            return ("monthly" if n == 1 else _plural("month"), {"months": n})
        if u in ("y", "yr", "year"):
            return ("yearly" if n == 1 else _plural("year"), {"months": 12 * n})
        raise ValueError(f"Unknown repeat unit '{u}'")

    cleaned = re.sub(r"^(?:every|on|each)\s+", "", s)
    words = [w for w in re.split(r"\s*(?:,|\band\b|&|/|\s)\s*", cleaned) if w]
    if words and all(w in _DAY_WORDS for w in words):
        on = sorted({_DAY_WORDS[w] for w in words})
        if len(on) == 7:
            return ("daily", {"days": 1})
        if on == [1, 2, 3, 4, 5]:
            return ("weekdays", {"days": 1, "on": on})
        return (",".join(_DAYS[d] for d in on), {"days": 1, "on": on})

    raise ValueError(f"Unreadable repeat rule '{text}'")


def _step_local(start_ms: int, *, days: int = 0, months: int = 0) -> int:
    s = datetime.fromtimestamp(start_ms / 1000.0)
    if months:
        total_m = (s.year * 12 + (s.month - 1)) + months
        y, m0 = divmod(total_m, 12)
        m = m0 + 1
        last = calendar.monthrange(y, m)[1]
        d = min(s.day, last)
        dt = datetime(y, m, d, s.hour, s.minute, s.second, s.microsecond)
        return int(dt.timestamp() * 1000)
    target = datetime(s.year, s.month, s.day, s.hour, s.minute, s.second, s.microsecond) + timedelta(days=days)
    return int(target.timestamp() * 1000)


def next_occurrence(rule: dict[str, Any], start_ms: int, after_ms: int) -> int | None:
    """Return first occurrence of ``rule`` starting at ``start_ms`` strictly after ``after_ms``."""
    if "ms" in rule:
        step = int(rule["ms"])
        if start_ms > after_ms:
            return start_ms
        return start_ms + ((after_ms - start_ms) // step + 1) * step

    if "months" in rule:
        months = int(rule["months"])
        a = datetime.fromtimestamp(after_ms / 1000.0)
        s = datetime.fromtimestamp(start_ms / 1000.0)
        k = max(0, (a.year - s.year) * 12 + (a.month - s.month) - 1)
        k -= k % months
        while True:
            t = _step_local(start_ms, months=k)
            if t > after_ms:
                return t
            k += months

    step_days = int(rule.get("days", 1))
    on = rule.get("on")
    approx_days = round((start_of_day_ms(after_ms) - start_of_day_ms(start_ms)) / 86_400_000)
    k = max(0, approx_days - 1)
    k -= k % step_days
    for _ in range(400):
        t = _step_local(start_ms, days=k)
        if t > after_ms and (not on or _js_weekday(datetime.fromtimestamp(t / 1000.0)) in on):
            return t
        k += step_days
    return None


def repeat_label(spec: str | None) -> str:
    if not spec:
        return ""
    if re.fullmatch(r"[a-z]{3}(,[a-z]{3})*", spec) and all(d in _DAYS for d in spec.split(",")):
        return ", ".join(d.capitalize() for d in spec.split(","))
    return spec


def snooze_until(until: Any, due_ms: int | None = None, now_ms: int | None = None) -> int:
    """Compute a future epoch-ms timestamp for snoozing a reminder."""
    now = int(time.time() * 1000) if now_ms is None else int(now_ms)
    s = str(until if until is not None else "").strip().lower()
    if s in ("tomorrow", "tomorrow same time", "same time tomorrow"):
        base_dt = datetime.fromtimestamp((due_ms if due_ms is not None else now) / 1000.0)
        now_dt = datetime.fromtimestamp(now / 1000.0)
        h = base_dt.hour if due_ms is not None else 9
        m = base_dt.minute if due_ms is not None else 0
        target = (now_dt + timedelta(days=1)).replace(hour=h, minute=m, second=0, microsecond=0)
        t = int(target.timestamp() * 1000)
    elif s == "tonight":
        now_dt = datetime.fromtimestamp(now / 1000.0)
        target = now_dt.replace(hour=20, minute=0, second=0, microsecond=0)
        if int(target.timestamp() * 1000) <= now:
            target += timedelta(days=1)
        t = int(target.timestamp() * 1000)
    else:
        rel = f"in {s}" if re.match(r"^\d+(?:\.\d+)?\s*[a-z]+", s) else s
        parsed = parse_due(rel, now_ms=now)
        if parsed is None:
            raise ValueError(f"Unreadable snooze duration '{until}'")
        t = parsed

    if t <= now:
        raise ValueError(f"Snooze time must be in the future ('{until}')")
    return t


def snooze_target(
    commitment_id: str | None,
    fired: list[dict[str, Any]],
    now_ms: int | None = None,
) -> str | None:
    """Select the target reminder id for a snooze command."""
    if commitment_id:
        return commitment_id
    now = int(time.time() * 1000) if now_ms is None else int(now_ms)
    recent = [f for f in fired if now - int(f.get("at", 0)) <= SNOOZE_WINDOW_MS and f.get("id")]
    recent.sort(key=lambda f: int(f.get("at", 0)), reverse=True)
    return str(recent[0]["id"]) if recent else None


@contextmanager
def _cross_process_lock(lock_path: Path) -> Iterator[None]:
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    handle = open(lock_path, "a+b")
    try:
        if sys.platform != "win32":
            fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            if sys.platform != "win32":
                fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
    finally:
        handle.close()


class CommitmentStore:
    """Persistent, atomic, lock-protected store for commitments and reminders."""

    def __init__(self, path: Path | None = None):
        self._file = Path(path) if path is not None else (get_config_dir() / "memory" / "commitments.json")
        self._file.parent.mkdir(parents=True, exist_ok=True)
        self._lock_file = self._file.parent / ".commitments.lock"
        self._thread_lock = threading.RLock()

    @contextmanager
    def _locked(self) -> Iterator[None]:
        with self._thread_lock:
            with _cross_process_lock(self._lock_file):
                yield

    def _load_unlocked(self) -> dict[str, Any]:
        if not self._file.exists():
            return {"version": 1, "commitments": [], "fired": []}
        try:
            data = json.loads(self._file.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return {"version": 1, "commitments": [], "fired": []}
        if not isinstance(data, dict) or not isinstance(data.get("commitments"), list):
            return {"version": 1, "commitments": [], "fired": []}
        if not isinstance(data.get("fired"), list):
            data["fired"] = []
        return data

    def _save_atomic(self, data: dict[str, Any]) -> None:
        self._file.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(prefix=f".{self._file.name}.", suffix=".tmp", dir=str(self._file.parent))
        tmp_path = Path(tmp_name)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(data, f, indent=2)
                f.flush()
                os.fsync(f.fileno())
            try:
                os.chmod(tmp_path, 0o600)
            except OSError:
                pass
            os.replace(tmp_path, self._file)
        except Exception:
            tmp_path.unlink(missing_ok=True)
            raise

    @staticmethod
    def _new_id(existing: list[dict[str, Any]]) -> str:
        taken = {str(x.get("id")) for x in existing}
        while True:
            cid = f"c{secrets.token_hex(3)}"
            if cid not in taken:
                return cid

    @staticmethod
    def _advance(c: dict[str, Any], now_ms: int) -> bool:
        parsed = parse_repeat(c.get("repeat")) if c.get("repeat") else None
        if parsed is None:
            return False
        _, rule = parsed
        start_ms = int(c.get("repeatFrom") or c.get("due") or now_ms)
        after_ms = max(now_ms, int(c.get("due") or now_ms))
        nxt = next_occurrence(rule, start_ms, after_ms)
        if nxt is None:
            return False
        c["due"] = nxt
        c["remindedAt"] = None
        c["status"] = "open"
        c.pop("doneAt", None)
        return True

    @staticmethod
    def _missed_at(c: dict[str, Any]) -> int | None:
        if not c.get("repeat") or not c.get("remindedAt") or c.get("due") is None or c.get("kind") == "reminder":
            return None
        parsed = parse_repeat(c.get("repeat"))
        if parsed is None:
            return None
        _, rule = parsed
        start_ms = int(c.get("repeatFrom") or c["due"])
        return next_occurrence(rule, start_ms, int(c["due"]))

    def add(
        self,
        text: str,
        due: Any = None,
        *,
        kind: str = "commitment",
        repeat: str | None = None,
        now_ms: int | None = None,
    ) -> dict[str, Any]:
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        clean_text = str(text).strip()[:200]
        if not clean_text:
            raise ValueError("Commitment text cannot be empty.")

        due_ms = due if isinstance(due, int) else parse_due(due, now_ms=now)
        rep = parse_repeat(repeat) if repeat else None

        with self._locked():
            data = self._load_unlocked()
            items = data["commitments"]
            c: dict[str, Any] = {
                "id": self._new_id(items),
                "text": clean_text,
                "due": due_ms,
                "createdAt": now,
                "status": "open",
                "remindedAt": None,
                "kind": "reminder" if kind == "reminder" else "commitment",
            }
            if rep is not None and c["due"] is not None:
                spec, rule = rep
                c["repeat"] = spec
                c["repeatFrom"] = c["due"]
                on = rule.get("on")
                if on and _js_weekday(datetime.fromtimestamp(c["due"] / 1000.0)) not in on:
                    nxt = next_occurrence(rule, c["due"], c["due"])
                    if nxt is not None:
                        c["due"] = c["repeatFrom"] = nxt
            items.append(c)
            if len(items) > COMMITMENT_CAP:
                done = [x for x in items if x.get("status") != "open"]
                done.sort(key=lambda x: int(x.get("doneAt") or x.get("createdAt") or 0))
                drop_ids = {x["id"] for x in done[: len(items) - COMMITMENT_CAP]}
                data["commitments"] = [x for x in items if x.get("id") not in drop_ids]
            self._save_atomic(data)
            return dict(c)

    def get(self, cid: str) -> dict[str, Any] | None:
        with self._locked():
            data = self._load_unlocked()
            for c in data["commitments"]:
                if c.get("id") == cid:
                    return dict(c)
        return None

    def open_items(self) -> list[dict[str, Any]]:
        with self._locked():
            data = self._load_unlocked()
            return [dict(c) for c in data["commitments"] if c.get("status") == "open"]

    def list_items(self, now_ms: int | None = None) -> dict[str, list[dict[str, Any]]]:
        """Group open and finished-today items into ``today`` and ``later`` buckets."""
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        today = start_of_day_ms(now)
        tomorrow = start_of_day_ms(today + 36 * 3_600_000)

        with self._locked():
            data = self._load_unlocked()
            shown = [
                c
                for c in data["commitments"]
                if c.get("status") == "open" or (c.get("status") == "done" and int(c.get("doneAt") or 0) >= today)
            ]

        def _fmt(c: dict[str, Any]) -> dict[str, Any]:
            due = c.get("due")
            return {
                "id": c["id"],
                "text": c["text"],
                "due": due,
                "done": c.get("status") == "done",
                "overdue": c.get("status") == "open" and due is not None and int(due) < now,
                "kind": c.get("kind", "commitment"),
                "repeat": c.get("repeat"),
                "repeat_label": repeat_label(c.get("repeat")),
            }

        def _sort_key(c: dict[str, Any]) -> tuple[int, float, int]:
            return (
                1 if c.get("status") == "done" else 0,
                float(c["due"]) if c.get("due") is not None else float("inf"),
                int(c.get("createdAt") or 0),
            )

        def _is_today(c: dict[str, Any]) -> bool:
            due = c.get("due")
            if c.get("status") == "done":
                return due is None or int(due) < tomorrow
            return due is not None and int(due) < tomorrow

        return {
            "today": [_fmt(c) for c in sorted((x for x in shown if _is_today(x)), key=_sort_key)],
            "later": [_fmt(c) for c in sorted((x for x in shown if not _is_today(x)), key=_sort_key)],
        }

    def update(
        self,
        cid: str,
        *,
        status: str | None = None,
        due_ms: int | None = None,
        clear_due: bool = False,
        repeat: str | None = None,
        update_repeat: bool = False,
        keep_series: bool = False,
        now_ms: int | None = None,
    ) -> dict[str, Any] | None:
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        with self._locked():
            data = self._load_unlocked()
            target = next((x for x in data["commitments"] if x.get("id") == cid), None)
            if target is None:
                return None

            if clear_due:
                target["due"] = None
                target["remindedAt"] = None
            elif due_ms is not None:
                target["due"] = due_ms
                target["remindedAt"] = None
                if target.get("repeat") and not keep_series:
                    target["repeatFrom"] = due_ms

            if update_repeat:
                rep = parse_repeat(repeat) if repeat else None
                if rep is not None and target.get("due") is not None:
                    target["repeat"] = rep[0]
                    target["repeatFrom"] = target["due"]
                else:
                    target.pop("repeat", None)
                    target.pop("repeatFrom", None)

            if target.get("repeat") and target.get("due") is None:
                target.pop("repeat", None)
                target.pop("repeatFrom", None)

            advanced = False
            if status == "done" and target.get("repeat") and target.get("status") == "open":
                advanced = self._advance(target, now)
            if advanced:
                target["lastDoneAt"] = now
                target["timesDone"] = int(target.get("timesDone") or 0) + 1
            elif status is not None:
                target["status"] = status
                if status != "open":
                    target["doneAt"] = now
                else:
                    target.pop("doneAt", None)

            self._save_atomic(data)
            out = dict(target)
            out["advanced"] = advanced
            return out

    def delete(self, cid: str) -> bool:
        with self._locked():
            data = self._load_unlocked()
            before = len(data["commitments"])
            data["commitments"] = [x for x in data["commitments"] if x.get("id") != cid]
            if len(data["commitments"]) == before:
                return False
            self._save_atomic(data)
            return True

    def snooze(
        self,
        until: Any,
        cid: str | None = None,
        *,
        now_ms: int | None = None,
    ) -> dict[str, Any]:
        """Snooze a reminder by id or the most recently fired reminder within 30 minutes."""
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        with self._locked():
            data = self._load_unlocked()
            target_id = snooze_target(cid, data.get("fired", []), now_ms=now)
            if not target_id:
                raise ValueError("No recently fired reminder to snooze; specify an id.")
            target = next((x for x in data["commitments"] if x.get("id") == target_id), None)
            if target is None:
                raise KeyError(f"Commitment '{target_id}' not found.")
            new_due = snooze_until(until, due_ms=target.get("due"), now_ms=now)
            target["due"] = new_due
            target["status"] = "open"
            target["remindedAt"] = None
            target.pop("doneAt", None)
            self._save_atomic(data)
            return dict(target)

    def take_due_reminders(self, now_ms: int | None = None) -> list[dict[str, Any]]:
        """Return and advance/mark all open commitments whose due time has arrived."""
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        with self._locked():
            data = self._load_unlocked()
            missed: set[str] = set()
            for c in data["commitments"]:
                if c.get("status") != "open":
                    continue
                t = self._missed_at(c)
                if t is None or t > now:
                    continue
                parsed = parse_repeat(c.get("repeat"))
                if parsed is None:
                    continue
                _, rule = parsed
                start_ms = int(c.get("repeatFrom") or c["due"])
                for _ in range(10_000):
                    n = next_occurrence(rule, start_ms, t)
                    if n is None or n > now:
                        break
                    t = n
                c["due"] = t
                c["remindedAt"] = None
                missed.add(c["id"])

            due = [
                c
                for c in data["commitments"]
                if c.get("status") == "open" and c.get("due") is not None and int(c["due"]) <= now and not c.get("remindedAt")
            ]
            if not due:
                if missed:
                    self._save_atomic(data)
                return []

            fired_out: list[dict[str, Any]] = []
            fired_log = [f for f in data.get("fired", []) if now - int(f.get("at", 0)) <= SNOOZE_WINDOW_MS]
            for c in due:
                snapshot = dict(c)
                c["remindedAt"] = now
                if c.get("kind") == "reminder" and c.get("repeat") and self._advance(c, now):
                    pass
                elif c.get("kind") == "reminder":
                    c["status"] = "done"
                    c["doneAt"] = now
                fired_log.append({"id": c["id"], "at": now})
                snapshot["missed"] = c["id"] in missed
                snapshot["next"] = (
                    c["due"]
                    if c.get("repeat") and c.get("status") == "open" and c.get("due") != snapshot.get("due")
                    else None
                )
                fired_out.append(snapshot)

            data["fired"] = fired_log[-50:]
            self._save_atomic(data)
            return fired_out

    def clear_finished(self, now_ms: int | None = None) -> int:
        """Delete finished (done/dropped) commitments from before today."""
        now = int(time.time() * 1000) if now_ms is None else int(now_ms)
        today = start_of_day_ms(now)
        with self._locked():
            data = self._load_unlocked()
            before = len(data["commitments"])
            data["commitments"] = [
                c
                for c in data["commitments"]
                if c.get("status") == "open" or int(c.get("doneAt") or c.get("createdAt") or 0) >= today
            ]
            removed = before - len(data["commitments"])
            if removed:
                self._save_atomic(data)
            return removed

    def briefing_summary(self, now_ms: int | None = None) -> list[str]:
        """Return concise lines of overdue and due-today items for the morning briefing."""
        buckets = self.list_items(now_ms=now_ms)
        today_open = [x for x in buckets["today"] if not x["done"]]
        lines: list[str] = []
        for item in today_open:
            when = datetime.fromtimestamp(item["due"] / 1000.0).strftime("%I:%M %p").lstrip("0") if item["due"] else ""
            prefix = "OVERDUE" if item["overdue"] else (when or "today")
            rep = f" ({item['repeat_label']})" if item.get("repeat_label") else ""
            lines.append(f"[{prefix}] {item['text']}{rep}")
        return lines
