"""
Memory subsystem for J.A.R.V.I.S.
Manages short-term conversation context and persistent long-term memory
with cross-process ``fcntl.flock`` locking, reload-before-write atomicity,
and provenance trust tiers (``trusted``, ``auto``, ``untrusted``).
"""

from __future__ import annotations

import json
import os
import sys
import tempfile
import threading
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path
from typing import Any, Iterator

from ..security.injection import scan_prompt_injection

if sys.platform != "win32":
    import fcntl

TRUST_TRUSTED = "trusted"
TRUST_AUTO = "auto"
TRUST_UNTRUSTED = "untrusted"
RECALLABLE_TRUST_TIERS = frozenset({"", TRUST_TRUSTED, TRUST_AUTO})


@contextmanager
def _cross_process_lock(lock_path: Path) -> Iterator[None]:
    """Hold an exclusive blocking OS lock on *lock_path*."""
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


class ConversationMemory:
    """Rolling buffer of conversation turns kept in context."""

    def __init__(self, max_turns: int = 20):
        self.max_turns = max_turns
        self._history: list[dict[str, str]] = []

    def add(self, role: str, content: str):
        self._history.append({"role": role, "content": content})
        while len(self._history) > self.max_turns:
            if self._history[0]["role"] == "system":
                if len(self._history) > self.max_turns + 1:
                    self._history.pop(1)
                else:
                    break
            else:
                self._history.pop(0)

    def get_messages(self) -> list[dict[str, str]]:
        return list(self._history)

    def clear(self):
        system = [m for m in self._history if m["role"] == "system"]
        self._history = system

    @property
    def turn_count(self) -> int:
        return len([m for m in self._history if m["role"] != "system"])


class LongTermMemory:
    """Persistent atomic store for notes, provenance-aware facts, and sessions."""

    def __init__(self, memory_dir: Path):
        self._dir = Path(memory_dir)
        self._dir.mkdir(parents=True, exist_ok=True)
        self._lock_file = self._dir / ".memory.lock"
        self._thread_lock = threading.RLock()
        self._notes_file = self._dir / "notes.json"
        self._facts_file = self._dir / "facts.json"
        self._facts_meta_file = self._dir / "facts_meta.json"
        self._history_dir = self._dir / "sessions"
        self._history_dir.mkdir(exist_ok=True)

        with self._locked():
            self._notes: list[dict[str, Any]] = self._load_notes_unlocked()
            self._facts: dict[str, str]
            self._facts_meta: dict[str, dict[str, Any]]
            self._facts, self._facts_meta = self._load_facts_unlocked()

    @contextmanager
    def _locked(self) -> Iterator[None]:
        with self._thread_lock:
            with _cross_process_lock(self._lock_file):
                yield

    # --- Notes ---

    def add_note(self, content: str, tags: list[str] | None = None) -> dict:
        with self._locked():
            self._notes = self._load_notes_unlocked()
            next_id = max((int(n.get("id", 0)) for n in self._notes), default=0) + 1
            note = {
                "id": next_id,
                "content": content,
                "tags": tags or [],
                "created": datetime.now().isoformat(),
            }
            self._notes.append(note)
            self._save_atomic(self._notes_file, self._notes)
            return dict(note)

    def search_notes(self, query: str) -> list[dict]:
        query_lower = query.lower()
        with self._locked():
            self._notes = self._load_notes_unlocked()
            return [
                dict(n)
                for n in self._notes
                if query_lower in str(n.get("content", "")).lower()
                or any(query_lower in str(t).lower() for t in n.get("tags", []))
            ]

    def list_notes(self) -> list[dict]:
        with self._locked():
            self._notes = self._load_notes_unlocked()
            return [dict(n) for n in self._notes]

    def delete_note(self, note_id: int) -> bool:
        with self._locked():
            self._notes = self._load_notes_unlocked()
            for i, n in enumerate(self._notes):
                if n.get("id") == note_id:
                    self._notes.pop(i)
                    self._save_atomic(self._notes_file, self._notes)
                    return True
            return False

    # --- Facts (user preferences, key info, provenance) ---

    def set_fact(self, key: str, value: str, *, trust: str = TRUST_TRUSTED) -> str:
        """Persist a fact with provenance trust (``trusted``, ``auto``, ``untrusted``).

        Automatically quarantines ``auto`` facts if prompt-injection patterns are detected.
        Returns the effective trust tier stored.
        """
        norm_trust = (trust or TRUST_TRUSTED).strip().lower()
        if norm_trust not in (TRUST_TRUSTED, TRUST_AUTO, TRUST_UNTRUSTED):
            norm_trust = TRUST_UNTRUSTED
        if norm_trust == TRUST_AUTO and scan_prompt_injection(str(value)):
            norm_trust = TRUST_UNTRUSTED

        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            self._facts[key] = value
            self._facts_meta[key] = {
                "trust": norm_trust,
                "updated": datetime.now().isoformat(),
            }
            self._save_atomic(self._facts_file, self._facts)
            self._save_atomic(self._facts_meta_file, self._facts_meta)
        return norm_trust

    def _is_recallable(self, key: str) -> bool:
        meta = self._facts_meta.get(key) or {}
        tier = str(meta.get("trust", "")).strip().lower()
        return tier in RECALLABLE_TRUST_TIERS

    def get_fact(self, key: str, *, include_untrusted: bool = False) -> str | None:
        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            if key not in self._facts:
                return None
            if not include_untrusted and not self._is_recallable(key):
                return None
            return self._facts.get(key)

    def all_facts(self, *, include_untrusted: bool = False) -> dict[str, str]:
        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            if include_untrusted:
                return dict(self._facts)
            return {
                k: v
                for k, v in self._facts.items()
                if self._is_recallable(k)
            }

    def pick_facts(self, context: str = "", limit: int = 40) -> dict[str, str]:
        """Select the most relevant recallable facts for a prompt (adapted from Roamies ``store.mjs``).

        Keeps the newest 8 facts unconditionally, then fills remaining slots by
        keyword overlap with *context* broken by recency.
        """
        stop = {
            "the", "and", "or", "but", "for", "with", "are", "was", "were",
            "this", "that", "your", "his", "her", "its", "our", "their",
            "what", "how", "when", "where", "why", "can", "does", "just",
            "like", "about", "from", "have", "has", "had", "will", "would",
            "should", "could", "not", "yes", "then", "than",
        }

        def _words(text: str) -> set[str]:
            import re
            return {w for w in re.findall(r"[a-z0-9]{3,}", text.lower()) if w not in stop}

        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            eligible = {k: v for k, v in self._facts.items() if self._is_recallable(k)}
            if len(eligible) <= limit:
                return eligible

            def _updated_ts(k: str) -> str:
                return str((self._facts_meta.get(k) or {}).get("updated", ""))

            newest = sorted(eligible.keys(), key=_updated_ts, reverse=True)
            chosen: set[str] = set(newest[:8])
            ctx_words = _words(context)
            remaining = [k for k in eligible if k not in chosen]
            scored = sorted(
                remaining,
                key=lambda k: (
                    len(_words(f"{k} {eligible[k]}") & ctx_words),
                    _updated_ts(k),
                ),
                reverse=True,
            )
            for k in scored:
                if len(chosen) >= limit:
                    break
                chosen.add(k)
            return {k: eligible[k] for k in eligible if k in chosen}

    def quarantined_facts(self) -> dict[str, str]:
        """Explicitly inspect quarantined (``untrusted``) facts."""
        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            return {
                k: v
                for k, v in self._facts.items()
                if not self._is_recallable(k)
            }

    def list_facts_with_trust(self) -> list[dict[str, Any]]:
        """Inspect all facts along with their provenance trust tier."""
        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            out: list[dict[str, Any]] = []
            for k, v in self._facts.items():
                meta = self._facts_meta.get(k) or {}
                out.append(
                    {
                        "key": k,
                        "value": v,
                        "trust": meta.get("trust") or TRUST_TRUSTED,
                        "quarantined": not self._is_recallable(k),
                        "updated": meta.get("updated", ""),
                    }
                )
            return out

    def set_fact_trust(self, key: str, trust: str) -> bool:
        """Update the provenance trust tier of an existing fact."""
        norm_trust = (trust or "").strip().lower()
        if norm_trust not in (TRUST_TRUSTED, TRUST_AUTO, TRUST_UNTRUSTED):
            raise ValueError(f"Invalid trust tier: {trust!r}")
        with self._locked():
            self._facts, self._facts_meta = self._load_facts_unlocked()
            if key not in self._facts:
                return False
            self._facts_meta[key] = {
                "trust": norm_trust,
                "updated": datetime.now().isoformat(),
            }
            self._save_atomic(self._facts_meta_file, self._facts_meta)
            return True

    # --- Session history ---

    def save_session(self, messages: list[dict[str, str]]):
        """Archive a conversation session to disk atomically."""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        path = self._history_dir / f"session_{timestamp}.json"
        self._save_atomic(path, messages)

    # --- internals ---

    def _load_notes_unlocked(self) -> list[dict[str, Any]]:
        data = self._load(self._notes_file, default=[])
        return data if isinstance(data, list) else []

    def _load_facts_unlocked(self) -> tuple[dict[str, str], dict[str, dict[str, Any]]]:
        raw_facts = self._load(self._facts_file, default={})
        raw_meta = self._load(self._facts_meta_file, default={})
        facts: dict[str, str] = {}
        meta: dict[str, dict[str, Any]] = raw_meta if isinstance(raw_meta, dict) else {}

        if isinstance(raw_facts, dict):
            for k, v in raw_facts.items():
                if isinstance(v, dict) and "value" in v:
                    facts[str(k)] = str(v["value"])
                    if str(k) not in meta and "trust" in v:
                        meta[str(k)] = {"trust": str(v["trust"])}
                else:
                    facts[str(k)] = str(v)
        return facts, meta

    @staticmethod
    def _load(path: Path, default: Any = None) -> Any:
        if path.exists():
            try:
                with open(path, "r", encoding="utf-8") as f:
                    return json.load(f)
            except (json.JSONDecodeError, OSError):
                return [] if default is None else default
        return [] if default is None else default

    @staticmethod
    def _save_atomic(path: Path, data: Any) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(
            prefix=f".{path.name}.",
            suffix=".tmp",
            dir=str(path.parent),
        )
        tmp_path = Path(tmp_name)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(data, f, indent=2, default=str)
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp_path, path)
        except Exception:
            try:
                os.close(fd)
            except OSError:
                pass
            tmp_path.unlink(missing_ok=True)
            raise


__all__ = [
    "ConversationMemory",
    "LongTermMemory",
    "RECALLABLE_TRUST_TIERS",
    "TRUST_AUTO",
    "TRUST_TRUSTED",
    "TRUST_UNTRUSTED",
]
