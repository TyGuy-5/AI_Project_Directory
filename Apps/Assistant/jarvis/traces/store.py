"""SQLite FTS5 trace storage for J.A.R.V.I.S."""

from __future__ import annotations

import json
import re
import sqlite3
import threading
import time
import uuid
from functools import wraps
from pathlib import Path
from typing import Any, Optional

from ..core.paths import get_data_dir
from ..security.file_utils import secure_create
from ..security.safety import redact

_CREATE_TRACES = """\
CREATE TABLE IF NOT EXISTS traces (
    id                    INTEGER PRIMARY KEY AUTOINCREMENT,
    trace_id              TEXT    NOT NULL UNIQUE,
    query                 TEXT    NOT NULL DEFAULT '',
    agent                 TEXT    NOT NULL DEFAULT '',
    model                 TEXT    NOT NULL DEFAULT '',
    engine                TEXT    NOT NULL DEFAULT '',
    result                TEXT    NOT NULL DEFAULT '',
    outcome               TEXT,
    feedback              REAL,
    started_at            REAL    NOT NULL DEFAULT 0.0,
    ended_at              REAL    NOT NULL DEFAULT 0.0,
    total_tokens          INTEGER NOT NULL DEFAULT 0,
    total_latency_seconds REAL    NOT NULL DEFAULT 0.0,
    metadata              TEXT    NOT NULL DEFAULT '{}',
    messages              TEXT    NOT NULL DEFAULT '[]'
);
"""

_CREATE_STEPS = """\
CREATE TABLE IF NOT EXISTS trace_steps (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    trace_id         TEXT    NOT NULL,
    step_index       INTEGER NOT NULL,
    step_type        TEXT    NOT NULL,
    timestamp        REAL    NOT NULL DEFAULT 0.0,
    duration_seconds REAL    NOT NULL DEFAULT 0.0,
    input            TEXT    NOT NULL DEFAULT '{}',
    output           TEXT    NOT NULL DEFAULT '{}',
    metadata         TEXT    NOT NULL DEFAULT '{}',
    FOREIGN KEY (trace_id) REFERENCES traces(trace_id)
);
"""

_CREATE_FTS = """\
CREATE VIRTUAL TABLE IF NOT EXISTS traces_fts USING fts5(
    trace_id, query, result, agent,
    content='traces',
    content_rowid='rowid',
    tokenize='unicode61'
);
"""

_FTS_SYNC_INSERT = """\
CREATE TRIGGER IF NOT EXISTS traces_fts_ai AFTER INSERT ON traces BEGIN
    INSERT INTO traces_fts(rowid, trace_id, query, result, agent)
    VALUES (new.rowid, new.trace_id, new.query, new.result, new.agent);
END;
"""

_FTS_SYNC_DELETE = """\
CREATE TRIGGER IF NOT EXISTS traces_fts_ad AFTER DELETE ON traces BEGIN
    INSERT INTO traces_fts(traces_fts, rowid, trace_id, query, result, agent)
    VALUES ('delete', old.rowid, old.trace_id, old.query, old.result, old.agent);
END;
"""

_FTS_SYNC_UPDATE = """\
CREATE TRIGGER IF NOT EXISTS traces_fts_au AFTER UPDATE ON traces BEGIN
    INSERT INTO traces_fts(traces_fts, rowid, trace_id, query, result, agent)
    VALUES ('delete', old.rowid, old.trace_id, old.query, old.result, old.agent);
    INSERT INTO traces_fts(rowid, trace_id, query, result, agent)
    VALUES (new.rowid, new.trace_id, new.query, new.result, new.agent);
END;
"""

_INSERT_TRACE = """\
INSERT INTO traces (
    trace_id, query, agent, model, engine, result,
    outcome, feedback, started_at, ended_at,
    total_tokens, total_latency_seconds, metadata, messages
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
"""

_INSERT_STEP = """\
INSERT INTO trace_steps (
    trace_id, step_index, step_type, timestamp,
    duration_seconds, input, output, metadata
) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
"""


def _db_locked(func):
    @wraps(func)
    def wrapped(self, *args, **kwargs):
        with self._db_lock:
            return func(self, *args, **kwargs)

    return wrapped


class TraceStore:
    """Thread-safe SQLite FTS5 store for interaction traces and tool steps."""

    def __init__(self, db_path: str | Path | None = None) -> None:
        if db_path is None:
            resolved = get_data_dir() / "traces.db"
            self._db_path = str(resolved)
        elif str(db_path) == ":memory:":
            self._db_path = ":memory:"
            resolved = None
        else:
            resolved = Path(db_path).expanduser()
            self._db_path = str(resolved)

        if resolved is not None:
            secure_create(resolved, mode=0o600)

        self._db_lock = threading.RLock()
        self._conn = sqlite3.connect(self._db_path, timeout=10, check_same_thread=False)
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute(_CREATE_TRACES)
        self._conn.execute(_CREATE_STEPS)
        self._conn.execute(_CREATE_FTS)
        self._conn.execute(_FTS_SYNC_INSERT)
        needs_rebuild = (
            self._conn.execute(
                "SELECT 1 FROM sqlite_master WHERE type='trigger' AND name='traces_fts_ad'"
            ).fetchone()
            is None
        )
        self._conn.execute(_FTS_SYNC_DELETE)
        self._conn.execute(_FTS_SYNC_UPDATE)
        if needs_rebuild:
            self._conn.execute("INSERT INTO traces_fts(traces_fts) VALUES('rebuild')")
        self._conn.commit()

    @_db_locked
    def record_trace(
        self,
        query: str,
        result: str,
        *,
        agent: str = "jarvis",
        model: str = "",
        engine: str = "jarvis",
        outcome: str = "ok",
        feedback: Optional[float] = None,
        started_at: Optional[float] = None,
        ended_at: Optional[float] = None,
        total_tokens: int = 0,
        total_latency_seconds: Optional[float] = None,
        steps: Optional[list[dict[str, Any]]] = None,
        metadata: Optional[dict[str, Any]] = None,
        messages: Optional[list[dict[str, Any]]] = None,
        trace_id: Optional[str] = None,
    ) -> str:
        """Persist a redacted trace and optional execution steps; returns ``trace_id``."""
        now = time.time()
        tid = trace_id or f"tr_{uuid.uuid4().hex[:12]}"
        t_start = now if started_at is None else float(started_at)
        t_end = now if ended_at is None else float(ended_at)
        latency = (
            max(0.0, t_end - t_start)
            if total_latency_seconds is None
            else float(total_latency_seconds)
        )
        clean_query = redact(str(query or ""))
        clean_result = redact(str(result or ""))
        with self._conn:
            self._conn.execute(
                _INSERT_TRACE,
                (
                    tid,
                    clean_query,
                    str(agent or "jarvis"),
                    str(model or ""),
                    str(engine or "jarvis"),
                    clean_result,
                    outcome,
                    feedback,
                    t_start,
                    t_end,
                    int(total_tokens),
                    latency,
                    json.dumps(metadata or {}, default=str),
                    json.dumps(messages or [], default=str),
                ),
            )
            for idx, step in enumerate(steps or []):
                self._conn.execute(
                    _INSERT_STEP,
                    (
                        tid,
                        idx,
                        str(step.get("step_type", "tool")),
                        float(step.get("timestamp", t_start)),
                        float(step.get("duration_seconds", 0.0)),
                        redact(json.dumps(step.get("input", {}), default=str)),
                        redact(json.dumps(step.get("output", {}), default=str)),
                        json.dumps(step.get("metadata", {}), default=str),
                    ),
                )
        return tid

    @_db_locked
    def search(
        self,
        query: str,
        *,
        agent: Optional[str] = None,
        limit: int = 20,
    ) -> list[dict[str, Any]]:
        """Safe FTS5 search quoting all tokens so punctuation never raises OperationalError."""
        terms = re.findall(r"\w+", query or "")
        if not terms:
            return []
        fts_query = " OR ".join(f'"{term}"' for term in terms)
        sql = (
            "SELECT t.trace_id, t.query, t.result, t.agent, t.model, t.outcome, "
            "t.feedback, t.started_at, t.total_latency_seconds "
            "FROM traces_fts f JOIN traces t ON f.rowid = t.rowid "
            "WHERE traces_fts MATCH ?"
        )
        params: list[Any] = [fts_query]
        if agent:
            sql += " AND t.agent = ?"
            params.append(agent)
        sql += " ORDER BY rank LIMIT ?"
        params.append(max(1, min(int(limit), 200)))
        rows = self._conn.execute(sql, params).fetchall()
        return [
            {
                "trace_id": r[0],
                "query": r[1],
                "result": r[2],
                "agent": r[3],
                "model": r[4],
                "outcome": r[5],
                "feedback": r[6],
                "started_at": r[7],
                "total_latency_seconds": r[8],
            }
            for r in rows
        ]

    @_db_locked
    def recent(
        self,
        limit: int = 20,
        *,
        agent: Optional[str] = None,
    ) -> list[dict[str, Any]]:
        """Return the most recent traces (newest first)."""
        bounded = max(1, min(int(limit), 200))
        if agent:
            rows = self._conn.execute(
                "SELECT trace_id, query, result, agent, model, outcome, feedback, started_at, total_latency_seconds "
                "FROM traces WHERE agent = ? ORDER BY id DESC LIMIT ?",
                (agent, bounded),
            ).fetchall()
        else:
            rows = self._conn.execute(
                "SELECT trace_id, query, result, agent, model, outcome, feedback, started_at, total_latency_seconds "
                "FROM traces ORDER BY id DESC LIMIT ?",
                (bounded,),
            ).fetchall()
        return [
            {
                "trace_id": r[0],
                "query": r[1],
                "result": r[2],
                "agent": r[3],
                "model": r[4],
                "outcome": r[5],
                "feedback": r[6],
                "started_at": r[7],
                "total_latency_seconds": r[8],
            }
            for r in rows
        ]

    @_db_locked
    def get(self, trace_id: str) -> Optional[dict[str, Any]]:
        """Return full trace record including steps by *trace_id*."""
        row = self._conn.execute(
            "SELECT trace_id, query, agent, model, engine, result, outcome, feedback, "
            "started_at, ended_at, total_tokens, total_latency_seconds, metadata, messages "
            "FROM traces WHERE trace_id = ?",
            (trace_id,),
        ).fetchone()
        if row is None:
            return None
        step_rows = self._conn.execute(
            "SELECT step_index, step_type, timestamp, duration_seconds, input, output, metadata "
            "FROM trace_steps WHERE trace_id = ? ORDER BY step_index",
            (trace_id,),
        ).fetchall()
        return {
            "trace_id": row[0],
            "query": row[1],
            "agent": row[2],
            "model": row[3],
            "engine": row[4],
            "result": row[5],
            "outcome": row[6],
            "feedback": row[7],
            "started_at": row[8],
            "ended_at": row[9],
            "total_tokens": row[10],
            "total_latency_seconds": row[11],
            "metadata": json.loads(row[12] or "{}"),
            "messages": json.loads(row[13] or "[]"),
            "steps": [
                {
                    "step_index": sr[0],
                    "step_type": sr[1],
                    "timestamp": sr[2],
                    "duration_seconds": sr[3],
                    "input": json.loads(sr[4] or "{}"),
                    "output": json.loads(sr[5] or "{}"),
                    "metadata": json.loads(sr[6] or "{}"),
                }
                for sr in step_rows
            ],
        }

    @_db_locked
    def set_feedback(self, trace_id: str, score: float) -> bool:
        """Set feedback score for *trace_id*. Returns True if updated."""
        with self._conn:
            cur = self._conn.execute(
                "UPDATE traces SET feedback = ? WHERE trace_id = ?",
                (float(score), trace_id),
            )
        return cur.rowcount > 0

    @_db_locked
    def count(self) -> int:
        row = self._conn.execute("SELECT COUNT(*) FROM traces").fetchone()
        return int(row[0]) if row else 0

    @_db_locked
    def close(self) -> None:
        self._conn.close()


__all__ = ["TraceStore"]
