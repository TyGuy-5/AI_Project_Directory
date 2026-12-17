"""
Memory subsystem for J.A.R.V.I.S.
Manages short-term conversation context and persistent long-term memory.
"""

import json
import os
from datetime import datetime
from pathlib import Path
from typing import Any


class ConversationMemory:
    """Rolling buffer of conversation turns kept in context."""

    def __init__(self, max_turns: int = 20):
        self.max_turns = max_turns
        self._history: list[dict[str, str]] = []

    def add(self, role: str, content: str):
        self._history.append({"role": role, "content": content})
        # Trim oldest turns (but always keep system prompt if present)
        while len(self._history) > self.max_turns:
            # Don't trim the system message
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
        # Preserve system message if present
        system = [m for m in self._history if m["role"] == "system"]
        self._history = system

    @property
    def turn_count(self) -> int:
        return len([m for m in self._history if m["role"] != "system"])


class LongTermMemory:
    """Persistent key-value store for notes, facts, and user preferences."""

    def __init__(self, memory_dir: Path):
        self._dir = memory_dir
        self._dir.mkdir(parents=True, exist_ok=True)
        self._notes_file = self._dir / "notes.json"
        self._facts_file = self._dir / "facts.json"
        self._history_dir = self._dir / "sessions"
        self._history_dir.mkdir(exist_ok=True)
        self._notes: list[dict[str, Any]] = self._load(self._notes_file)
        self._facts: dict[str, str] = self._load(self._facts_file) if self._facts_file.exists() else {}

    # --- Notes ---

    def add_note(self, content: str, tags: list[str] | None = None) -> dict:
        note = {
            "id": len(self._notes) + 1,
            "content": content,
            "tags": tags or [],
            "created": datetime.now().isoformat(),
        }
        self._notes.append(note)
        self._save(self._notes_file, self._notes)
        return note

    def search_notes(self, query: str) -> list[dict]:
        query_lower = query.lower()
        return [
            n for n in self._notes
            if query_lower in n["content"].lower()
            or any(query_lower in t.lower() for t in n.get("tags", []))
        ]

    def list_notes(self) -> list[dict]:
        return list(self._notes)

    def delete_note(self, note_id: int) -> bool:
        for i, n in enumerate(self._notes):
            if n["id"] == note_id:
                self._notes.pop(i)
                self._save(self._notes_file, self._notes)
                return True
        return False

    # --- Facts (user preferences, key info) ---

    def set_fact(self, key: str, value: str):
        self._facts[key] = value
        self._save(self._facts_file, self._facts)

    def get_fact(self, key: str) -> str | None:
        return self._facts.get(key)

    def all_facts(self) -> dict[str, str]:
        return dict(self._facts)

    # --- Session history ---

    def save_session(self, messages: list[dict[str, str]]):
        """Archive a conversation session to disk."""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        path = self._history_dir / f"session_{timestamp}.json"
        self._save(path, messages)

    # --- internals ---

    @staticmethod
    def _load(path: Path) -> Any:
        if path.exists():
            with open(path, "r") as f:
                return json.load(f)
        return []

    @staticmethod
    def _save(path: Path, data: Any):
        with open(path, "w") as f:
            json.dump(data, f, indent=2, default=str)
