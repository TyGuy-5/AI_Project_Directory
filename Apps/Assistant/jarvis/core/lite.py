"""Lite mode configuration & tool allowlist for small/local models.

Inspired by Roamies' ``lite.mjs``:
When enabled, Jarvis trims the tool list to lightweight essentials, shrinks the
conversation context & system prompt, and caps multi-step agent turns to 6.
"""

from __future__ import annotations

LITE_TOOLS: frozenset[str] = frozenset({
    "remind",
    "commitments",
    "done",
    "snooze",
    "note",
    "notes",
    "delnote",
    "remember",
    "recall",
    "web",
    "time",
    "calc",
    "focus",
    "usage",
    "open",
    "lite",
})

LITE_MAX_TURNS = 6
LITE_MAX_AGENT_STEPS = 4


def lite_system_prompt(persona_name: str, user_title: str, current_time: str) -> str:
    """Compact system prompt tailored for small local models (3B–8B)."""
    return (
        f"You are {persona_name}, addressing your user as \"{user_title}\". "
        f"Lite mode is active for fast local inference.\n"
        f"Available lightweight capabilities: chat, reminders/commitments (/remind, /commitments, /done, /snooze), "
        f"notes & facts (/note, /remember, /recall), web search (/web), time (/time), calculator (/calc), "
        f"opening apps/URLs (/open), focus timer (/focus), and usage stats (/usage).\n"
        f"Keep responses concise (1–3 short sentences when answering directly). "
        f"Never pretend to perform disabled heavy tools (file edits, shell, vision, UI pilot); "
        f"mention `/lite off` if the user needs them.\n"
        f"Current date/time: {current_time}"
    )
