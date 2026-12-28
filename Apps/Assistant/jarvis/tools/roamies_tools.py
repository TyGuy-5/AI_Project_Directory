"""Roamies-inspired tools for J.A.R.V.I.S.

Provides:
- `RemindTool` (`/remind`)
- `CommitmentsTool` (`/commitments`)
- `DoneTool` (`/done`)
- `SnoozeTool` (`/snooze`)
- `UsageTool` (`/usage`)
- `FocusTool` (`/focus`)
- `LiteModeTool` (`/lite`)
- `CardTool` (`/card`)
"""

from __future__ import annotations

import json
import re
from datetime import datetime
from typing import Any

from ..core.cards import format_card_fence, validate_card
from .base import Tool, ToolResult


def _resolve(ref: Any) -> Any:
    return ref() if callable(ref) else ref


def _fmt_due(due_ms: int | None) -> str:
    if due_ms is None:
        return "unscheduled"
    dt = datetime.fromtimestamp(due_ms / 1000.0)
    today = datetime.now().date()
    t_str = dt.strftime("%I:%M %p").lstrip("0")
    if dt.date() == today:
        return f"today {t_str}"
    return f"{dt.strftime('%a %b %d')} {t_str}"


def _format_commitments_board(buckets: dict[str, list[dict[str, Any]]]) -> str:
    today = buckets.get("today", [])
    later = buckets.get("later", [])
    if not today and not later:
        return "No active commitments or reminders. Use `/remind in 15m | Stretch` to add one."

    lines = ["── Commitments & Reminders ──"]
    if today:
        lines.append("TODAY:")
        for item in today:
            mark = "✓" if item["done"] else ("!" if item["overdue"] else "○")
            when = _fmt_due(item["due"])
            rep = f" [{item['repeat_label']}]" if item.get("repeat_label") else ""
            overdue = " OVERDUE" if item["overdue"] else ""
            lines.append(f"  {mark} [{item['id']}] {item['text']} — {when}{overdue}{rep}")
    if later:
        lines.append("LATER:")
        for item in later:
            when = _fmt_due(item["due"])
            rep = f" [{item['repeat_label']}]" if item.get("repeat_label") else ""
            lines.append(f"  ○ [{item['id']}] {item['text']} — {when}{rep}")
    return "\n".join(lines)


class RemindTool(Tool):
    """Create a reminder or repeating reminder with natural due times."""

    name = "remind"
    description = "Set a reminder (/remind <when> [--repeat <rule>] | <text>)"
    usage = "/remind in 15m | Stretch  or  /remind tomorrow 9am --repeat weekdays | Standup"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        raw = args.strip()
        if not raw:
            return ToolResult(False, "", f"Usage: {self.usage}")

        repeat_spec: str | None = None
        rep_m = re.search(r"--repeat\s+([^|]+?)(?=\s*\||$)", raw, re.I)
        if rep_m:
            repeat_spec = rep_m.group(1).strip()
            raw = (raw[: rep_m.start()] + raw[rep_m.end() :]).strip()

        if "|" not in raw:
            return ToolResult(False, "", f"Separate due time and message with '|'. Usage: {self.usage}")

        when_part, _, text_part = raw.partition("|")
        when_str = when_part.strip()
        text = text_part.strip()
        if not text:
            return ToolResult(False, "", "Reminder text cannot be empty.")

        try:
            item = engine.commitments.add(text, when_str or None, kind="reminder", repeat=repeat_spec)
        except ValueError as exc:
            return ToolResult(False, "", str(exc))

        rep_note = f" (repeats: {item['repeat']})" if item.get("repeat") else ""
        return ToolResult(
            True,
            f"Reminder [{item['id']}] set: {item['text']} — {_fmt_due(item['due'])}{rep_note}",
        )


class CommitmentsTool(Tool):
    """List, add, complete, delete, or clear commitments & reminders."""

    name = "commitments"
    description = "Manage commitments (/commitments [list|add <when> | <text>|done <id>|del <id>|clear])"
    usage = "/commitments [list|add <when> | <text>|done <id>|del <id>|clear]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        raw = args.strip()
        if not raw or raw.lower() == "list":
            return ToolResult(True, _format_commitments_board(engine.commitments.list_items()))

        parts = raw.split(None, 1)
        sub = parts[0].lower()
        rest = parts[1].strip() if len(parts) > 1 else ""

        if sub == "add":
            if not rest:
                return ToolResult(False, "", "Usage: /commitments add [when |] <text>")
            repeat_spec: str | None = None
            rep_m = re.search(r"--repeat\s+([^|]+?)(?=\s*\||$)", rest, re.I)
            if rep_m:
                repeat_spec = rep_m.group(1).strip()
                rest = (rest[: rep_m.start()] + rest[rep_m.end() :]).strip()
            if "|" in rest:
                when_str, _, text = rest.partition("|")
            else:
                when_str, text = "", rest
            try:
                item = engine.commitments.add(
                    text.strip(), when_str.strip() or None, kind="commitment", repeat=repeat_spec
                )
            except ValueError as exc:
                return ToolResult(False, "", str(exc))
            rep_note = f" (repeats: {item['repeat']})" if item.get("repeat") else ""
            return ToolResult(
                True,
                f"Commitment [{item['id']}] logged: {item['text']} — {_fmt_due(item['due'])}{rep_note}",
            )

        if sub == "done" and rest:
            res = engine.commitments.update(rest, status="done")
            if res is None:
                return ToolResult(False, "", f"Commitment '{rest}' not found.")
            if res.get("advanced"):
                return ToolResult(True, f"Completed '{res['text']}' — next occurrence: {_fmt_due(res['due'])}.")
            return ToolResult(True, f"Marked [{res['id']}] done: {res['text']}.")

        if sub in ("del", "delete", "rm", "drop") and rest:
            if engine.commitments.delete(rest):
                return ToolResult(True, f"Removed commitment [{rest}].")
            return ToolResult(False, "", f"Commitment '{rest}' not found.")

        if sub == "clear":
            removed = engine.commitments.clear_finished()
            return ToolResult(True, f"Cleared {removed} finished commitment(s) from before today.")

        return ToolResult(False, "", f"Usage: {self.usage}")


class DoneTool(Tool):
    """Mark a commitment or reminder done (advancing repeating ones)."""

    name = "done"
    description = "Mark a commitment/reminder done (/done <id>)"
    usage = "/done <commitment_id>"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        cid = args.strip()
        if not cid:
            return ToolResult(False, "", f"Usage: {self.usage}")
        res = engine.commitments.update(cid, status="done")
        if res is None:
            return ToolResult(False, "", f"Commitment '{cid}' not found.")
        if res.get("advanced"):
            return ToolResult(True, f"Completed '{res['text']}' — next occurrence: {_fmt_due(res['due'])}.")
        return ToolResult(True, f"Marked [{res['id']}] done: {res['text']}.")


class SnoozeTool(Tool):
    """Snooze a reminder that recently fired or by id."""

    name = "snooze"
    description = "Snooze a reminder (/snooze [10m|tomorrow|tonight] [id])"
    usage = "/snooze [duration] [id]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        tokens = args.strip().split()
        duration = "10m"
        cid: str | None = None
        if len(tokens) == 1:
            if re.fullmatch(r"c[0-9a-f]{6}", tokens[0]):
                cid = tokens[0]
            else:
                duration = tokens[0]
        elif len(tokens) >= 2:
            if re.fullmatch(r"c[0-9a-f]{6}", tokens[-1]):
                cid = tokens[-1]
                duration = " ".join(tokens[:-1])
            else:
                duration = " ".join(tokens)

        try:
            item = engine.commitments.snooze(duration, cid=cid)
        except (ValueError, KeyError) as exc:
            return ToolResult(False, "", str(exc))
        return ToolResult(True, f"Snoozed [{item['id']}] '{item['text']}' until {_fmt_due(item['due'])}.")


class UsageTool(Tool):
    """Show daily and multi-day token usage totals (privacy-preserving ledger)."""

    name = "usage"
    description = "Show token & request usage ledger (/usage [days])"
    usage = "/usage [days]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        days = int(args.strip()) if args.strip().isdigit() else 14
        summary = engine.usage_log.summary_payload(days=days)
        t = summary["today"]
        tot = summary["total"]
        lines = [
            f"── Token Usage Ledger (Last {summary['days']} Days) ──",
            f"  Today:   {t['requests']} reqs | {t['tokens']:,} tokens (in={t['input']:,}, out={t['out']:,}, cacheR={t['cacheRead']:,})",
            f"  Total:   {tot['requests']} reqs | {tot['tokens']:,} tokens (in={tot['input']:,}, out={tot['out']:,})",
            "  (Counts and timings only — prompts/replies are never stored in usage.jsonl.)",
        ]
        return ToolResult(True, "\n".join(lines))


class FocusTool(Tool):
    """Start, stop, check, or configure Focus Mode work blocks."""

    name = "focus"
    description = "Manage Focus Mode blocks (/focus [start <min> [task]|stop|status|check|distractions <list>])"
    usage = "/focus [start <min> [task]|stop|status|check|distractions <comma-list>]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        raw = args.strip()
        if not raw or raw.lower() == "status":
            st = engine.focus.status()
            if not st["active"]:
                return ToolResult(True, f"Focus Mode inactive. Tracking {len(st['distractions'])} distraction rule(s).")
            mins, secs = divmod(st["remainingSeconds"], 60)
            task = f" — {st['task']}" if st.get("task") else ""
            return ToolResult(
                True,
                f"Focus Mode ACTIVE: {mins}m {secs}s remaining{task} | drifts={st['drifts']}",
            )

        parts = raw.split(None, 2)
        sub = parts[0].lower()

        if sub == "start":
            minutes = 25
            task = ""
            if len(parts) >= 2:
                try:
                    minutes = int(parts[1])
                    task = parts[2] if len(parts) >= 3 else ""
                except ValueError:
                    task = " ".join(parts[1:])
            st = engine.focus.start(minutes=minutes, task=task)
            task_note = f" for '{st['task']}'" if st.get("task") else ""
            return ToolResult(True, f"Focus block started: {st['minutes']} minutes{task_note}.")

        if sub == "stop":
            prev = engine.focus.stop()
            if not prev:
                return ToolResult(True, "Focus Mode was already inactive.")
            return ToolResult(True, f"Focus block ended (drifts recorded: {int(prev.get('drifts') or 0)}).")

        if sub == "check":
            res = engine.focus.check()
            if not res.get("status", {}).get("active"):
                return ToolResult(True, "Focus Mode is not active.")
            if res.get("end"):
                return ToolResult(True, "Focus block complete — well done!")
            if res.get("nudge"):
                return ToolResult(True, f"Focus nudge: drifted onto '{res['nudge']}'. Return to your task.")
            return ToolResult(True, "Focus check nominal — no distraction drift.")

        if sub == "distractions":
            rest = raw.split(None, 1)[1] if len(parts) >= 2 else ""
            if not rest:
                return ToolResult(True, "Distractions: " + ", ".join(engine.focus.get_distractions()))
            updated = engine.focus.set_distractions(rest)
            return ToolResult(True, f"Updated distraction list ({len(updated)} entries): {', '.join(updated[:12])}")

        return ToolResult(False, "", f"Usage: {self.usage}")


class LiteModeTool(Tool):
    """Toggle Lite Mode for small/local models."""

    name = "lite"
    description = "Toggle Lite Mode for small local models (/lite [on|off|status])"
    usage = "/lite [on|off|status]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        sub = args.strip().lower()
        if sub == "on":
            engine.set_lite_mode(True)
            return ToolResult(True, "Lite Mode ENABLED — compact prompt, essential tools, and shorter context.")
        if sub == "off":
            engine.set_lite_mode(False)
            return ToolResult(True, "Lite Mode DISABLED — full toolset and prompt restored.")
        state = "ON" if engine.lite_mode else "OFF"
        return ToolResult(True, f"Lite Mode is currently {state}. Use `/lite on` or `/lite off`.")


class CardTool(Tool):
    """Validate and emit a declarative visual card block for the Web HUD."""

    name = "card"
    description = "Emit a visual card (/card <json>  or  /card demo <bars|table|timeline|flow|quiz|list>)"
    usage = "/card demo <bars|table|timeline|flow|quiz|list>  or  /card <json>"

    _DEMOS: dict[str, dict[str, Any]] = {
        "bars": {
            "kind": "bars",
            "title": "Reading Time",
            "unit": "m",
            "bars": [
                {"label": "Mon", "value": 32, "tone": "accent"},
                {"label": "Tue", "value": 24, "tone": "sky"},
                {"label": "Wed", "value": 57, "tone": "lime"},
                {"label": "Thu", "value": 41, "tone": "teal"},
                {"label": "Fri", "value": 35, "tone": "amber"},
            ],
        },
        "table": {
            "kind": "table",
            "title": "Subsystem Matrix",
            "columns": ["Subsystem", "Mode", "Status"],
            "rows": [
                ["Commitments", "Atomic JSON", "Online"],
                ["Usage Ledger", "JSONL", "Online"],
                ["Focus Mode", "Streak Nudger", "Ready"],
            ],
        },
        "timeline": {
            "kind": "timeline",
            "title": "Mission Sequence",
            "events": [
                {"when": "08:00", "text": "Morning briefing & commitments check"},
                {"when": "09:30", "text": "Deep focus block (50m)"},
                {"when": "14:00", "text": "Review PRs and deploy"},
            ],
        },
        "flow": {
            "kind": "flow",
            "title": "Request Flow",
            "nodes": [
                {"id": "in", "text": "Prompt", "shape": "round", "tone": "accent"},
                {"id": "gate", "text": "Safety Gate", "shape": "diamond", "tone": "amber"},
                {"id": "run", "text": "Execute Tool", "shape": "box", "tone": "lime"},
            ],
            "links": [
                {"from": "in", "to": "gate"},
                {"from": "gate", "to": "run", "label": "ok"},
            ],
        },
        "quiz": {
            "kind": "quiz",
            "title": "Quick Check",
            "questions": [
                {
                    "text": "What hour does J.A.R.V.I.S.'s daily briefing day roll over?",
                    "options": ["Midnight (00:00)", "04:00 AM", "06:00 AM", "09:00 AM"],
                    "answer": "04:00 AM",
                    "explain": "Rolling over at 4 AM keeps late-night sessions in the same logical day.",
                },
                {
                    "text": "How many consecutive distraction checks trigger a Focus nudge?",
                    "options": ["1", "2", "4", "5"],
                    "answer": "2",
                    "explain": "A brief glance won't nag you; two consecutive checks trigger a nudge.",
                },
            ],
        },
        "list": {
            "kind": "list",
            "title": "Checklist",
            "items": ["Review open commitments", "Run focus block", "Check token usage"],
        },
    }

    def execute(self, args: str) -> ToolResult:
        raw = args.strip()
        if not raw:
            return ToolResult(False, "", f"Usage: {self.usage}")
        if raw.lower().startswith("demo"):
            parts = raw.split()
            kind = parts[1].lower() if len(parts) > 1 else "bars"
            demo = self._DEMOS.get(kind)
            if not demo:
                return ToolResult(False, "", f"Unknown demo '{kind}'. Options: {', '.join(self._DEMOS)}")
            return ToolResult(True, format_card_fence(demo))
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError as exc:
            return ToolResult(False, "", f"Invalid card JSON: {exc}")
        validated, errors = validate_card(parsed)
        if validated is None:
            return ToolResult(False, "", "; ".join(errors))
        return ToolResult(True, format_card_fence(validated))


__all__ = [
    "CardTool",
    "CommitmentsTool",
    "DoneTool",
    "FocusTool",
    "LiteModeTool",
    "RemindTool",
    "SnoozeTool",
    "UsageTool",
]
