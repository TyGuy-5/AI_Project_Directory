"""Once-per-day morning briefing tracker with 4:00 AM local day rollover.

Inspired by Roamies' ``brief.mjs`` so late-night chats after midnight still
count as the previous day until 04:00 AM local time.
"""

from __future__ import annotations

import json
import threading
import time
from datetime import datetime, timedelta
from pathlib import Path

from .paths import get_config_dir

DAY_START_HOUR = 4


def brief_day(ts_ms: float | None = None) -> str:
    """Return the local briefing day ``YYYY-MM-DD``, rolling over at 04:00 AM."""
    now_s = time.time() if ts_ms is None else ts_ms / 1000.0
    dt = datetime.fromtimestamp(now_s) - timedelta(hours=DAY_START_HOUR)
    return dt.strftime("%Y-%m-%d")


class BriefingTracker:
    """Persists the last day a daily briefing was delivered."""

    def __init__(self, path: Path | None = None):
        self._file = Path(path) if path is not None else (get_config_dir() / "briefing_state.json")
        self._lock = threading.RLock()

    def last_day(self) -> str:
        with self._lock:
            if not self._file.exists():
                return ""
            try:
                data = json.loads(self._file.read_text(encoding="utf-8"))
                return str(data.get("last_day") or "") if isinstance(data, dict) else ""
            except (OSError, json.JSONDecodeError):
                return ""

    def should_brief_today(self, *, enabled: bool = True, ts_ms: float | None = None) -> bool:
        if not enabled:
            return False
        return self.last_day() != brief_day(ts_ms)

    def mark_briefed(self, ts_ms: float | None = None) -> str:
        day = brief_day(ts_ms)
        with self._lock:
            try:
                self._file.parent.mkdir(parents=True, exist_ok=True)
                self._file.write_text(
                    json.dumps({"last_day": day, "at": int(time.time() * 1000)}, indent=2),
                    encoding="utf-8",
                )
            except OSError:
                pass
        return day
