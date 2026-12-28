"""Privacy-preserving daily token and request usage ledger for J.A.R.V.I.S.

Inspired by Roamies' ``usage.mjs``:
Stores one JSON line per request in ``<config_dir>/usage.jsonl`` containing
token counts, provider/model names, and latency ONLY — never prompts or replies.
"""

from __future__ import annotations

import json
import os
import threading
import time
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

from .paths import get_config_dir


def day_key(ts_ms: float | None = None) -> str:
    dt = datetime.fromtimestamp((time.time() * 1000 if ts_ms is None else ts_ms) / 1000.0)
    return dt.strftime("%Y-%m-%d")


def _empty_bucket() -> dict[str, int]:
    return {
        "requests": 0,
        "tokens": 0,
        "input": 0,
        "cacheRead": 0,
        "cacheWrite": 0,
        "out": 0,
    }


def estimate_tokens(text: str) -> int:
    """Rough char-based token estimate when providers omit usage counts."""
    if not text:
        return 0
    return max(1, round(len(text) / 3.8))


class UsageLog:
    """Thread-safe JSONL token ledger with daily rollup and N-day history."""

    def __init__(self, path: Path | None = None):
        self._file = Path(path) if path is not None else (get_config_dir() / "usage.jsonl")
        self._lock = threading.RLock()
        self._by_day: dict[str, dict[str, int]] = {}
        self._load()

    def _add_to_memory(self, rec: dict[str, Any]) -> dict[str, int]:
        key = day_key(rec.get("t"))
        bucket = self._by_day.setdefault(key, _empty_bucket())
        bucket["requests"] += 1
        bucket["input"] += int(rec.get("in") or 0)
        bucket["cacheRead"] += int(rec.get("cacheRead") or 0)
        bucket["cacheWrite"] += int(rec.get("cacheWrite") or 0)
        bucket["out"] += int(rec.get("out") or 0)
        bucket["tokens"] = bucket["input"] + bucket["cacheWrite"] + bucket["out"]
        return dict(bucket)

    def _load(self) -> None:
        if not self._file.exists():
            return
        try:
            text = self._file.read_text(encoding="utf-8")
        except OSError:
            return
        for line in text.splitlines():
            if not line.strip():
                continue
            try:
                rec = json.loads(line)
                if isinstance(rec, dict):
                    self._add_to_memory(rec)
            except json.JSONDecodeError:
                continue  # Ignore torn trailing lines cleanly

    def record(
        self,
        *,
        tokens_in: int = 0,
        tokens_out: int = 0,
        cache_read: int = 0,
        cache_write: int = 0,
        provider: str = "",
        model: str = "",
        latency_ms: int = 0,
        ts_ms: int | None = None,
    ) -> dict[str, int]:
        rec = {
            "t": int(time.time() * 1000) if ts_ms is None else int(ts_ms),
            "in": max(0, int(tokens_in)),
            "out": max(0, int(tokens_out)),
            "cacheRead": max(0, int(cache_read)),
            "cacheWrite": max(0, int(cache_write)),
            "provider": str(provider or ""),
            "model": str(model or ""),
            "latencyMs": max(0, int(latency_ms)),
        }
        with self._lock:
            bucket = self._add_to_memory(rec)
            try:
                self._file.parent.mkdir(parents=True, exist_ok=True)
                with open(self._file, "a", encoding="utf-8") as f:
                    f.write(json.dumps(rec) + "\n")
                try:
                    os.chmod(self._file, 0o600)
                except OSError:
                    pass
            except OSError:
                pass
            return bucket

    def today(self, now_ms: float | None = None) -> dict[str, int]:
        with self._lock:
            return dict(self._by_day.get(day_key(now_ms), _empty_bucket()))

    def history(self, days: int = 14, now_ms: float | None = None) -> list[dict[str, Any]]:
        days = max(1, min(90, int(days)))
        base_dt = datetime.fromtimestamp((time.time() * 1000 if now_ms is None else now_ms) / 1000.0)
        base_dt = base_dt.replace(hour=0, minute=0, second=0, microsecond=0)
        start = base_dt - timedelta(days=days - 1)
        out: list[dict[str, Any]] = []
        with self._lock:
            for i in range(days):
                d = start + timedelta(days=i)
                k = d.strftime("%Y-%m-%d")
                bucket = self._by_day.get(k, _empty_bucket())
                out.append({"day": k, **bucket})
        return out

    def total(self, days: int = 14, now_ms: float | None = None) -> dict[str, int]:
        agg = _empty_bucket()
        for entry in self.history(days=days, now_ms=now_ms):
            for k in agg:
                agg[k] += int(entry.get(k, 0))
        return agg

    def summary_payload(self, days: int = 14) -> dict[str, Any]:
        return {
            "today": self.today(),
            "days": days,
            "total": self.total(days=days),
            "history": self.history(days=days),
        }
