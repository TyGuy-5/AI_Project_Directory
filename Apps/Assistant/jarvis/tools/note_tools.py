"""
Note-taking tools for J.A.R.V.I.S. long-term memory.
"""

from ..memory.store import LongTermMemory
from .base import Tool, ToolResult


class AddNoteTool(Tool):
    """Save a note to long-term memory."""

    name = "note"
    description = "Save a note (e.g., /note Buy milk #shopping)"
    usage = "/note <text> [#tag1 #tag2 ...]"

    def __init__(self, memory: LongTermMemory):
        self._memory = memory

    def execute(self, args: str) -> ToolResult:
        if not args.strip():
            return ToolResult(False, "", "No note content provided.")

        # Extract hashtags
        words = args.split()
        tags = [w.lstrip("#") for w in words if w.startswith("#")]
        content = " ".join(w for w in words if not w.startswith("#"))

        note = self._memory.add_note(content, tags)
        return ToolResult(
            True,
            f"Note #{note['id']} saved: {content}"
            + (f" [tags: {', '.join(tags)}]" if tags else ""),
        )


class ListNotesTool(Tool):
    """List all saved notes."""

    name = "notes"
    description = "List all saved notes, or search with /notes <query>"
    usage = "/notes [search query]"

    def __init__(self, memory: LongTermMemory):
        self._memory = memory

    def execute(self, args: str) -> ToolResult:
        if args.strip():
            notes = self._memory.search_notes(args.strip())
            label = f'Notes matching "{args.strip()}"'
        else:
            notes = self._memory.list_notes()
            label = "All notes"

        if not notes:
            return ToolResult(True, f"{label}: (none)")

        lines = [f"{label}:"]
        for n in notes:
            tags = f" [{', '.join(n['tags'])}]" if n.get("tags") else ""
            lines.append(f"  #{n['id']:3d}  {n['content']}{tags}")
        return ToolResult(True, "\n".join(lines))


class DeleteNoteTool(Tool):
    """Delete a note by ID."""

    name = "delnote"
    description = "Delete a note by ID (e.g., /delnote 3)"
    usage = "/delnote <id>"

    def __init__(self, memory: LongTermMemory):
        self._memory = memory

    def execute(self, args: str) -> ToolResult:
        try:
            note_id = int(args.strip())
        except (ValueError, TypeError):
            return ToolResult(False, "", "Provide a numeric note ID.")

        if self._memory.delete_note(note_id):
            return ToolResult(True, f"Note #{note_id} deleted.")
        return ToolResult(False, "", f"Note #{note_id} not found.")


class RememberTool(Tool):
    """Store a fact/preference in long-term memory."""

    name = "remember"
    description = "Remember a fact (e.g., /remember name = Tyler)"
    usage = "/remember <key> = <value>"

    def __init__(self, memory: LongTermMemory):
        self._memory = memory

    def execute(self, args: str) -> ToolResult:
        if "=" not in args:
            return ToolResult(False, "", "Use format: /remember key = value")
        key, _, value = args.partition("=")
        key = key.strip().lower()
        value = value.strip()
        if not key or not value:
            return ToolResult(False, "", "Both key and value are required.")
        self._memory.set_fact(key, value)
        return ToolResult(True, f"Remembered: {key} = {value}")


class RecallTool(Tool):
    """Recall a stored fact."""

    name = "recall"
    description = "Recall a stored fact (e.g., /recall name)"
    usage = "/recall <key>  or  /recall  (list all)"

    def __init__(self, memory: LongTermMemory):
        self._memory = memory

    def execute(self, args: str) -> ToolResult:
        if args.strip():
            val = self._memory.get_fact(args.strip().lower())
            if val:
                return ToolResult(True, f"{args.strip()}: {val}")
            return ToolResult(True, f"No fact stored for '{args.strip()}'.")

        facts = self._memory.all_facts()
        if not facts:
            return ToolResult(True, "No facts stored yet.")
        lines = ["Stored facts:"]
        for k, v in sorted(facts.items()):
            lines.append(f"  {k}: {v}")
        return ToolResult(True, "\n".join(lines))
