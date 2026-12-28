"""SQLite-backed TaskScheduler & pure-Python 5-field cron matcher for J.A.R.V.I.S."""

from __future__ import annotations

import inspect
import json
import logging
import sqlite3
import threading
import uuid
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional
from zoneinfo import ZoneInfo

from ..core.paths import get_data_dir
from ..security.file_utils import secure_create

logger = logging.getLogger(__name__)

_CRON_ALIASES = {
    "@yearly": "0 0 1 1 *",
    "@annually": "0 0 1 1 *",
    "@monthly": "0 0 1 * *",
    "@weekly": "0 0 * * 0",
    "@daily": "0 0 * * *",
    "@midnight": "0 0 * * *",
    "@hourly": "0 * * * *",
}

_MONTH_NAMES = {
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
    "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
}

_DOW_NAMES = {
    "sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6,
}


def _parse_cron_value(token: str, min_val: int, max_val: int, names: dict[str, int] | None) -> int:
    low = token.strip().lower()
    if names and low in names:
        return names[low]
    val = int(low)
    if max_val == 7 and val == 7:
        return 0
    if val < min_val or val > max_val:
        raise ValueError(f"Cron value {val} out of range [{min_val}, {max_val}]")
    return val


def parse_cron_field(
    field_expr: str,
    min_val: int,
    max_val: int,
    *,
    names: dict[str, int] | None = None,
    wrap_sunday: bool = False,
) -> set[int]:
    """Parse a single cron field into a set of matching integers."""
    result: set[int] = set()
    for part in field_expr.split(","):
        part = part.strip()
        if not part:
            raise ValueError(f"Empty cron segment in '{field_expr}'")

        step = 1
        if "/" in part:
            base, step_str = part.split("/", 1)
            step = int(step_str)
            if step <= 0:
                raise ValueError(f"Cron step must be positive: '{part}'")
        else:
            base = part

        if base == "*":
            start, end = min_val, (6 if wrap_sunday else max_val)
            result.update(range(start, end + 1, step))
        elif "-" in base:
            start_s, end_s = base.split("-", 1)
            start = _parse_cron_value(start_s, min_val, max_val, names)
            end = _parse_cron_value(end_s, min_val, max_val, names)
            if wrap_sunday and end == 0 and start > 0:
                end = 7
            if start > end:
                raise ValueError(f"Invalid cron range '{base}'")
            for v in range(start, end + 1, step):
                result.add(0 if (wrap_sunday and v == 7) else v)
        else:
            val = _parse_cron_value(base, min_val, max_val, names)
            if "/" in part:
                limit = 6 if wrap_sunday else max_val
                result.update(range(val, limit + 1, step))
            else:
                result.add(val)

    if not result:
        raise ValueError(f"Cron field '{field_expr}' produced no valid values")
    return result


def parse_cron_expression(expr: str) -> tuple[set[int], set[int], set[int], set[int], set[int], bool, bool]:
    """Parse a 5-field cron expression into `(minutes, hours, doms, months, dows, dom_star, dow_star)`."""
    raw = (expr or "").strip()
    if raw.lower() in _CRON_ALIASES:
        raw = _CRON_ALIASES[raw.lower()]
    parts = raw.split()
    if len(parts) != 5:
        raise ValueError(
            f"Invalid cron expression '{expr}': expected 5 fields (min hour dom mon dow)"
        )
    f_min, f_hour, f_dom, f_mon, f_dow = parts
    minutes = parse_cron_field(f_min, 0, 59)
    hours = parse_cron_field(f_hour, 0, 23)
    doms = parse_cron_field(f_dom, 1, 31)
    months = parse_cron_field(f_mon, 1, 12, names=_MONTH_NAMES)
    dows = parse_cron_field(f_dow, 0, 7, names=_DOW_NAMES, wrap_sunday=True)
    return minutes, hours, doms, months, dows, f_dom == "*", f_dow == "*"


def _dt_matches_parsed(dt: datetime, parsed: tuple[set[int], set[int], set[int], set[int], set[int], bool, bool]) -> bool:
    minutes, hours, doms, months, dows, dom_star, dow_star = parsed
    if dt.month not in months or dt.hour not in hours or dt.minute not in minutes:
        return False
    # Python weekday(): Monday=0..Sunday=6 -> Cron: Sunday=0..Saturday=6
    cron_dow = (dt.weekday() + 1) % 7
    dom_match = dt.day in doms
    dow_match = cron_dow in dows
    if not dom_star and not dow_star:
        return dom_match or dow_match
    return dom_match and dow_match


def cron_matches(expr: str, dt: datetime) -> bool:
    """Return True if *dt* matches the 5-field cron expression *expr*."""
    parsed = parse_cron_expression(expr)
    return _dt_matches_parsed(dt, parsed)


def next_cron_run(
    expr: str,
    after: datetime | None = None,
    timezone_name: str | None = None,
) -> datetime:
    """Compute the next matching UTC datetime strictly after *after*."""
    parsed = parse_cron_expression(expr)
    minutes, hours, doms, months, dows, dom_star, dow_star = parsed

    base = after or datetime.now(timezone.utc)
    if base.tzinfo is None:
        base = base.replace(tzinfo=timezone.utc)
    local = base.astimezone(ZoneInfo(timezone_name)) if timezone_name else base
    candidate = local.replace(second=0, microsecond=0) + timedelta(minutes=1)

    max_iterations = 366 * 24 * 60
    steps = 0
    end_limit = candidate + timedelta(days=366 * 4)

    while candidate <= end_limit and steps < max_iterations:
        steps += 1
        if candidate.month not in months:
            # Jump to start of next month
            if candidate.month == 12:
                candidate = candidate.replace(year=candidate.year + 1, month=1, day=1, hour=0, minute=0)
            else:
                candidate = candidate.replace(month=candidate.month + 1, day=1, hour=0, minute=0)
            continue

        cron_dow = (candidate.weekday() + 1) % 7
        dom_match = candidate.day in doms
        dow_match = cron_dow in dows
        day_ok = (dom_match or dow_match) if (not dom_star and not dow_star) else (dom_match and dow_match)
        if not day_ok:
            candidate = (candidate + timedelta(days=1)).replace(hour=0, minute=0)
            continue

        if candidate.hour not in hours:
            candidate = (candidate + timedelta(hours=1)).replace(minute=0)
            continue

        if candidate.minute not in minutes:
            candidate = candidate + timedelta(minutes=1)
            continue

        return candidate.astimezone(timezone.utc)

    raise ValueError(f"Could not find next cron run within 4 years for '{expr}'")


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


@dataclass(slots=True)
class ScheduledTask:
    """A task scheduled for future or recurring execution."""

    id: str
    prompt: str
    schedule_type: str  # "cron" | "interval" | "once"
    schedule_value: str
    context_mode: str = "isolated"
    status: str = "active"
    next_run: Optional[str] = None
    last_run: Optional[str] = None
    agent: str = "jarvis"
    tools: str = ""
    metadata: Dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "id": self.id,
            "prompt": self.prompt,
            "schedule_type": self.schedule_type,
            "schedule_value": self.schedule_value,
            "context_mode": self.context_mode,
            "status": self.status,
            "next_run": self.next_run,
            "last_run": self.last_run,
            "agent": self.agent,
            "tools": self.tools,
            "metadata": self.metadata,
        }

    @classmethod
    def from_dict(cls, d: Dict[str, Any]) -> ScheduledTask:
        return cls(
            id=d["id"],
            prompt=d["prompt"],
            schedule_type=d["schedule_type"],
            schedule_value=d["schedule_value"],
            context_mode=d.get("context_mode", "isolated"),
            status=d.get("status", "active"),
            next_run=d.get("next_run"),
            last_run=d.get("last_run"),
            agent=d.get("agent", "jarvis"),
            tools=d.get("tools", ""),
            metadata=d.get("metadata", {}) or {},
        )


_CREATE_TASKS_TABLE = """\
CREATE TABLE IF NOT EXISTS scheduled_tasks (
    id              TEXT PRIMARY KEY,
    prompt          TEXT    NOT NULL,
    schedule_type   TEXT    NOT NULL,
    schedule_value  TEXT    NOT NULL,
    context_mode    TEXT    NOT NULL DEFAULT 'isolated',
    status          TEXT    NOT NULL DEFAULT 'active',
    next_run        TEXT,
    last_run        TEXT,
    agent           TEXT    NOT NULL DEFAULT 'jarvis',
    tools           TEXT    NOT NULL DEFAULT '',
    metadata        TEXT    NOT NULL DEFAULT '{}'
);
"""

_CREATE_LOGS_TABLE = """\
CREATE TABLE IF NOT EXISTS task_run_logs (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id     TEXT    NOT NULL,
    started_at  TEXT    NOT NULL,
    finished_at TEXT,
    success     INTEGER NOT NULL DEFAULT 0,
    result      TEXT    NOT NULL DEFAULT '',
    error       TEXT    NOT NULL DEFAULT ''
);
"""

_INSERT_TASK = """\
INSERT OR REPLACE INTO scheduled_tasks
    (id, prompt, schedule_type, schedule_value, context_mode,
     status, next_run, last_run, agent, tools, metadata)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
"""

_INSERT_LOG = """\
INSERT INTO task_run_logs
    (task_id, started_at, finished_at, success, result, error)
VALUES (?, ?, ?, ?, ?, ?)
"""


class SchedulerStore:
    """Thread-safe SQLite CRUD store for scheduled tasks and their run logs."""

    def __init__(self, db_path: str | Path | None = None) -> None:
        if db_path is None:
            resolved = get_data_dir() / "scheduler.db"
            self._db_path = str(resolved)
        elif str(db_path) == ":memory:":
            resolved = None
            self._db_path = ":memory:"
        else:
            resolved = Path(db_path).expanduser()
            self._db_path = str(resolved)

        if resolved is not None:
            secure_create(resolved, mode=0o600)

        self._lock = threading.RLock()
        self._conn = sqlite3.connect(self._db_path, timeout=10, check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute(_CREATE_TASKS_TABLE)
        self._conn.execute(_CREATE_LOGS_TABLE)
        self._conn.commit()

    def save_task(self, task: Dict[str, Any]) -> None:
        with self._lock:
            with self._conn:
                self._conn.execute(
                    _INSERT_TASK,
                    (
                        task["id"],
                        task["prompt"],
                        task["schedule_type"],
                        task["schedule_value"],
                        task.get("context_mode", "isolated"),
                        task.get("status", "active"),
                        task.get("next_run"),
                        task.get("last_run"),
                        task.get("agent", "jarvis"),
                        task.get("tools", ""),
                        json.dumps(task.get("metadata", {})),
                    ),
                )

    def get_task(self, task_id: str) -> Optional[Dict[str, Any]]:
        with self._lock:
            row = self._conn.execute(
                "SELECT * FROM scheduled_tasks WHERE id = ?", (task_id,)
            ).fetchone()
            return self._row_to_dict(row) if row is not None else None

    def list_tasks(self, status: Optional[str] = None) -> List[Dict[str, Any]]:
        with self._lock:
            if status is not None:
                rows = self._conn.execute(
                    "SELECT * FROM scheduled_tasks WHERE status = ? ORDER BY rowid", (status,)
                ).fetchall()
            else:
                rows = self._conn.execute("SELECT * FROM scheduled_tasks ORDER BY rowid").fetchall()
            return [self._row_to_dict(r) for r in rows]

    def get_due_tasks(self, now_iso: str) -> List[Dict[str, Any]]:
        with self._lock:
            now_dt = _parse_iso(now_iso)
            rows = self._conn.execute(
                "SELECT * FROM scheduled_tasks WHERE status = 'active' AND next_run IS NOT NULL"
            ).fetchall()
            due: List[Dict[str, Any]] = []
            for r in rows:
                d = self._row_to_dict(r)
                nr = d.get("next_run")
                if not nr:
                    continue
                try:
                    if _parse_iso(nr) <= now_dt:
                        due.append(d)
                except ValueError:
                    if nr <= now_iso:
                        due.append(d)
            return due

    def update_task(self, task: Dict[str, Any]) -> None:
        self.save_task(task)

    def delete_task(self, task_id: str) -> bool:
        with self._lock:
            with self._conn:
                cur = self._conn.execute("DELETE FROM scheduled_tasks WHERE id = ?", (task_id,))
                self._conn.execute("DELETE FROM task_run_logs WHERE task_id = ?", (task_id,))
                return cur.rowcount > 0

    def log_run(
        self,
        task_id: str,
        started_at: str,
        finished_at: str,
        success: bool,
        result: str = "",
        error: str = "",
    ) -> None:
        with self._lock:
            with self._conn:
                self._conn.execute(
                    _INSERT_LOG,
                    (task_id, started_at, finished_at, int(success), result, error),
                )

    def get_run_logs(self, task_id: str, limit: int = 10) -> List[Dict[str, Any]]:
        with self._lock:
            rows = self._conn.execute(
                "SELECT * FROM task_run_logs WHERE task_id = ? ORDER BY id DESC LIMIT ?",
                (task_id, max(1, int(limit))),
            ).fetchall()
            return [dict(r) for r in rows]

    def close(self) -> None:
        with self._lock:
            self._conn.close()

    @staticmethod
    def _row_to_dict(row: sqlite3.Row) -> Dict[str, Any]:
        d = dict(row)
        if "metadata" in d and isinstance(d["metadata"], str):
            try:
                d["metadata"] = json.loads(d["metadata"])
            except (json.JSONDecodeError, TypeError):
                d["metadata"] = {}
        return d


def _parse_iso(value: str) -> datetime:
    raw = value.strip()
    if raw.endswith("Z"):
        raw = raw[:-1] + "+00:00"
    dt = datetime.fromisoformat(raw)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


class TaskScheduler:
    """Scheduler polling SQLite tasks and executing them with `unattended=True`."""

    def __init__(
        self,
        store: SchedulerStore | None = None,
        engine: Any = None,
        *,
        poll_interval: int = 30,
    ) -> None:
        self._store = store if store is not None else SchedulerStore()
        self._engine = engine
        self._poll_interval = max(1, int(poll_interval))
        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._lock = threading.RLock()

    @property
    def store(self) -> SchedulerStore:
        return self._store

    @property
    def is_running(self) -> bool:
        return self._thread is not None and self._thread.is_alive()

    def start(self) -> None:
        if self.is_running:
            return
        self._stop_event.clear()
        self._thread = threading.Thread(
            target=self._poll_loop, daemon=True, name="jarvis-scheduler"
        )
        self._thread.start()
        logger.info("Scheduler started (poll_interval=%ds)", self._poll_interval)

    def stop(self) -> None:
        self._stop_event.set()
        if self._thread is not None:
            self._thread.join(timeout=min(5, self._poll_interval + 1))
            self._thread = None
        logger.info("Scheduler stopped")

    def create_task(
        self,
        prompt: str,
        schedule_type: str,
        schedule_value: str,
        **kwargs: Any,
    ) -> ScheduledTask:
        stype = (schedule_type or "").strip().lower()
        sval = (schedule_value or "").strip()
        if stype not in ("cron", "interval", "once"):
            raise ValueError(f"Unsupported schedule_type '{schedule_type}'. Use: cron, interval, once.")
        if not prompt or not prompt.strip():
            raise ValueError("Task prompt cannot be empty.")

        task = ScheduledTask(
            id=kwargs.get("id") or uuid.uuid4().hex[:12],
            prompt=prompt.strip(),
            schedule_type=stype,
            schedule_value=sval,
            agent=kwargs.get("agent", "jarvis"),
            tools=kwargs.get("tools", ""),
            context_mode=kwargs.get("context_mode", "isolated"),
            metadata=dict(kwargs.get("metadata") or {}),
        )
        task.next_run = self._compute_next_run(task)
        with self._lock:
            self._store.save_task(task.to_dict())
        return task

    def get_task(self, task_id: str) -> Optional[ScheduledTask]:
        with self._lock:
            d = self._store.get_task(task_id)
        return ScheduledTask.from_dict(d) if d is not None else None

    def list_tasks(self, *, status: Optional[str] = None) -> List[ScheduledTask]:
        with self._lock:
            rows = self._store.list_tasks(status=status)
        return [ScheduledTask.from_dict(r) for r in rows]

    def pause_task(self, task_id: str) -> None:
        with self._lock:
            d = self._store.get_task(task_id)
            if d is None:
                raise KeyError(f"Task not found: {task_id}")
            d["status"] = "paused"
            self._store.update_task(d)

    def resume_task(self, task_id: str) -> None:
        with self._lock:
            d = self._store.get_task(task_id)
            if d is None:
                raise KeyError(f"Task not found: {task_id}")
            d["status"] = "active"
            task = ScheduledTask.from_dict(d)
            task.next_run = self._compute_next_run(task)
            self._store.update_task(task.to_dict())

    def cancel_task(self, task_id: str) -> None:
        with self._lock:
            d = self._store.get_task(task_id)
            if d is None:
                raise KeyError(f"Task not found: {task_id}")
            d["status"] = "cancelled"
            d["next_run"] = None
            self._store.update_task(d)

    def delete_task(self, task_id: str) -> bool:
        with self._lock:
            return self._store.delete_task(task_id)

    def get_run_logs(self, task_id: str, limit: int = 10) -> List[Dict[str, Any]]:
        return self._store.get_run_logs(task_id, limit=limit)

    def run_due_once(self, now: datetime | None = None) -> list[dict[str, Any]]:
        """Execute all currently due active tasks synchronously and return run summaries."""
        now_dt = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
        now_iso = now_dt.isoformat()
        with self._lock:
            due = self._store.get_due_tasks(now_iso)
        results: list[dict[str, Any]] = []
        for task_dict in due:
            task = ScheduledTask.from_dict(task_dict)
            results.append(self._execute_task(task))

        # Also fire any due commitments/reminders attached to the engine
        if self._engine is not None and hasattr(self._engine, "commitments"):
            try:
                fired = self._engine.commitments.take_due_reminders(now_ms=int(now_dt.timestamp() * 1000))
                for item in fired:
                    msg = f"Reminder due: {item['text']}"
                    if hasattr(self._engine, "_audit"):
                        self._engine._audit("daemon", "remind", item["id"], msg)
                    results.append({
                        "task_id": item["id"],
                        "prompt": msg,
                        "success": True,
                        "result": msg,
                        "error": "",
                        "started_at": now_iso,
                        "finished_at": _now_iso(),
                    })
            except Exception:
                logger.exception("Due commitment poll error")
        return results

    def run_task_now(self, task_id: str) -> dict[str, Any]:
        with self._lock:
            d = self._store.get_task(task_id)
        if d is None:
            raise KeyError(f"Task not found: {task_id}")
        return self._execute_task(ScheduledTask.from_dict(d))

    def _poll_loop(self) -> None:
        while not self._stop_event.is_set():
            try:
                self.run_due_once()
            except Exception:
                logger.exception("Scheduler poll error")
            self._stop_event.wait(timeout=self._poll_interval)

    def _execute_task(self, task: ScheduledTask) -> dict[str, Any]:
        started_at = _now_iso()
        success = False
        result_text = ""
        error_text = ""

        try:
            if self._engine is not None:
                sig = inspect.signature(self._engine.process_input)
                kwargs: dict[str, Any] = {}
                if "unattended" in sig.parameters:
                    kwargs["unattended"] = True
                if "channel" in sig.parameters:
                    kwargs["channel"] = "daemon"
                out = self._engine.process_input(task.prompt, **kwargs)
                result_text = str(out or "")
                # If the engine returned a blocked unattended or hard-blocked command notice, mark failure
                if (
                    result_text.startswith("⚠ Blocked: confirmation required in unattended mode")
                    or result_text.startswith("⚠ Blocked dangerous command:")
                ):
                    success = False
                    error_text = result_text
                else:
                    success = True
            else:
                result_text = f"[dry-run] Would execute: {task.prompt}"
                success = True
        except Exception as exc:
            error_text = str(exc)
            logger.error("Scheduled task %s failed: %s", task.id, exc)

        finished_at = _now_iso()

        with self._lock:
            self._store.log_run(
                task_id=task.id,
                started_at=started_at,
                finished_at=finished_at,
                success=success,
                result=result_text,
                error=error_text,
            )
            d = self._store.get_task(task.id)
            if d is not None:
                d["last_run"] = finished_at
                updated = ScheduledTask.from_dict(d)
                next_run = self._compute_next_run(updated)
                d["next_run"] = next_run
                if next_run is None and d.get("status") == "active":
                    d["status"] = "completed"
                self._store.update_task(d)

        return {
            "task_id": task.id,
            "prompt": task.prompt,
            "success": success,
            "result": result_text,
            "error": error_text,
            "started_at": started_at,
            "finished_at": finished_at,
        }

    def _compute_next_run(self, task: ScheduledTask) -> Optional[str]:
        now = datetime.now(timezone.utc)
        if task.schedule_type == "once":
            if task.last_run is not None:
                return None
            dt = _parse_iso(task.schedule_value)
            return dt.isoformat()

        if task.schedule_type == "interval":
            seconds = float(task.schedule_value)
            if seconds <= 0:
                raise ValueError("Interval seconds must be greater than 0")
            return (now + timedelta(seconds=seconds)).isoformat()

        if task.schedule_type == "cron":
            tz_name = str((task.metadata or {}).get("timezone") or "") or None
            return next_cron_run(task.schedule_value, after=now, timezone_name=tz_name).isoformat()

        return None


__all__ = [
    "ScheduledTask",
    "SchedulerStore",
    "TaskScheduler",
    "cron_matches",
    "next_cron_run",
    "parse_cron_expression",
]
