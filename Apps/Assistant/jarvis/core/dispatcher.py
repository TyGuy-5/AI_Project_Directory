"""
Autonomous Directive Dispatcher for J.A.R.V.I.S.
Detects user intent from natural language, automatically invokes relevant tools,
and injects real-time telemetry into the conversational reasoning loop.
"""

from __future__ import annotations

import re
from typing import Callable, List, Optional, Tuple

from ..tools.base import ToolRegistry, ToolResult


class DirectiveDispatcher:
    """
    Evaluates conversational inputs for automatic tool triggering.
    Allows Tyler to speak naturally without typing explicit /commands.
    """

    def __init__(
        self,
        registry: ToolRegistry,
        tool_executor: Callable[[str, str], ToolResult] | None = None,
    ):
        self.registry = registry
        self._tool_executor = tool_executor

    def _run_tool(
        self,
        tool_name: str,
        args: str,
        executor: Callable[[str, str], ToolResult] | None = None,
    ) -> Optional[ToolResult]:
        fn = executor or self._tool_executor
        if fn is not None:
            return fn(tool_name, args)
        tool = self.registry.get(tool_name)
        if tool is None:
            return None
        return tool.execute(args)

    def analyze_and_dispatch(
        self,
        text: str,
        *,
        executor: Callable[[str, str], ToolResult] | None = None,
    ) -> List[Tuple[str, str, ToolResult]]:
        """
        Scan natural language for actionable intents.
        Returns list of tuples: (tool_name, arguments_used, ToolResult).
        """
        lower = text.lower().strip()
        executed: List[Tuple[str, str, ToolResult]] = []

        # 1. Web / News Search Intent
        news_patterns = [
            r"(?:check|search|find|get|look up)\s+(?:the\s+)?(?:local\s+)?(?:news|headlines)",
            r"duck\s*duck\s*go\s+(?:for\s+)?(.+)",
            r"(?:what(?:'s|\s+is)\s+the\s+latest\s+news|what is happening in the news)",
            r"(?:local\s+news|headlines\s+today)",
        ]
        if any(re.search(pat, lower) for pat in news_patterns):
            query = "local news headlines today"
            m = re.search(r"duck\s*duck\s*go\s+(?:for\s+)?([^\.,;]+)", lower)
            if m:
                query = m.group(1).strip()
            res = self._run_tool("web", query, executor)
            if res is not None:
                executed.append(("web", query, res))

        # 2. System Telemetry / Data Intent
        sys_keywords = (
            "system data",
            "system info",
            "system status",
            "system telemetry",
            "hardware data",
            "battery status",
            "system metrics",
        )
        if any(kw in lower for kw in sys_keywords):
            res = self._run_tool("sysinfo", "", executor)
            if res is not None:
                executed.append(("sysinfo", "", res))

        # 3. Apple Music Intent
        if any(w in lower for w in ("play music", "put on some music", "start music", "play song")):
            res = self._run_tool("music", "play", executor)
            if res is not None:
                executed.append(("music", "play", res))
        elif any(w in lower for w in ("pause music", "stop music", "pause song")):
            res = self._run_tool("music", "pause", executor)
            if res is not None:
                executed.append(("music", "pause", res))
        elif any(w in lower for w in ("what's playing", "what is playing", "current song", "what song is this")):
            res = self._run_tool("music", "current", executor)
            if res is not None:
                executed.append(("music", "current", res))

        # 4. Screen / Vision Intent
        if any(
            w in lower
            for w in (
                "look at my screen",
                "what's on my screen",
                "check my screen",
                "take a screenshot",
                "analyze screen",
            )
        ):
            res = self._run_tool("screen", text, executor)
            if res is not None:
                executed.append(("screen", text, res))

        # 5. Motion Tracking Intent
        if any(w in lower for w in ("motion tracking", "check motion", "motion scan", "detect motion")):
            res = self._run_tool("motion", "", executor)
            if res is not None:
                executed.append(("motion", "", res))

        # 6. Facial Recognition Intent
        if any(
            w in lower
            for w in (
                "facial recognition",
                "verify my face",
                "biometric scan",
                "who am i looking at",
                "scan face",
            )
        ):
            res = self._run_tool("face", "verify", executor)
            if res is not None:
                executed.append(("face", "verify", res))

        # 7. Object Recognition Intent
        if any(
            w in lower
            for w in ("object recognition", "detect objects", "what objects do you see", "scan sector")
        ):
            res = self._run_tool("objects", "", executor)
            if res is not None:
                executed.append(("objects", "", res))

        # 8. Diagnostics Intent
        if any(
            w in lower
            for w in ("run diagnostic", "run diagnostics", "diagnostics scan", "check subsystems")
        ):
            res = self._run_tool("diagnostics", "", executor)
            if res is not None:
                executed.append(("diagnostics", "", res))

        # 9. Time Intent
        if any(w in lower for w in ("what time is it", "current time", "what's the time")):
            res = self._run_tool("time", "", executor)
            if res is not None:
                executed.append(("time", "", res))

        # 10. File Management Directives
        m_move = re.search(r"(?:move|rename)\s+(?:file\s+)?([^\s]+)\s+(?:to\s+)?([^\s]+)", lower)
        if m_move:
            src, dst = m_move.group(1), m_move.group(2)
            res = self._run_tool("mv", f"{src} {dst}", executor)
            if res is not None:
                executed.append(("mv", f"{src} {dst}", res))

        m_chmod = re.search(
            r"(?:chmod|change\s+permissions?\s+(?:on\s+)?(?:to\s+)?)\s*([+\-\w\d]+)\s+([^\s]+)",
            lower,
        )
        if m_chmod:
            mode, target = m_chmod.group(1), m_chmod.group(2)
            res = self._run_tool("chmod", f"{mode} {target}", executor)
            if res is not None:
                executed.append(("chmod", f"{mode} {target}", res))

        m_make = re.search(
            r"(?:make|create|write)\s+(?:a\s+)?(?:new\s+)?file\s+([^\s]+)(?:\s+with\s+(.+))?",
            lower,
        )
        if m_make:
            filepath = m_make.group(1)
            content = m_make.group(2) or ""
            res = self._run_tool("write", f"{filepath} {content}".strip(), executor)
            if res is not None:
                executed.append(("write", filepath, res))

        # 11. Code Debugging Intent
        m_debug = re.search(
            r"(?:debug|analyze|inspect|check)\s+(?:code|file|script)\s+([^\s]+\.(?:py|js|sh|ts))",
            lower,
        )
        if m_debug:
            target_file = m_debug.group(1)
            res = self._run_tool("debug", target_file, executor)
            if res is not None:
                executed.append(("debug", target_file, res))

        # 12. Daily Briefing / Morning Protocol Intent
        if any(
            w in lower
            for w in (
                "daily briefing",
                "morning briefing",
                "morning protocol",
                "brief me",
                "give me a briefing",
                "daily report",
            )
        ):
            res = self._run_tool("briefing", "", executor)
            if res is not None:
                executed.append(("briefing", "", res))

        # 13. Clipboard Copilot Intent
        if any(
            w in lower
            for w in ("what's on my clipboard", "read clipboard", "check clipboard", "clipboard content")
        ):
            res = self._run_tool("clip", "", executor)
            if res is not None:
                executed.append(("clip", "", res))
        elif "copy to clipboard" in lower or "put on clipboard" in lower:
            m_clip = re.search(r"(?:copy\s+to\s+clipboard|put\s+on\s+clipboard)\s+(.+)", lower)
            if m_clip:
                res = self._run_tool("clip", m_clip.group(1), executor)
                if res is not None:
                    executed.append(("clip", m_clip.group(1), res))

        # 14. Volume Control Intent
        m_vol = re.search(r"(?:set\s+)?(?:system\s+)?volume\s+(?:to\s+)?(\d{1,3})", lower)
        if m_vol:
            val = m_vol.group(1)
            res = self._run_tool("volume", val, executor)
            if res is not None:
                executed.append(("volume", val, res))
        elif any(w in lower for w in ("check volume", "what is the volume", "system volume")):
            res = self._run_tool("volume", "", executor)
            if res is not None:
                executed.append(("volume", "", res))

        # 15. App Launcher Intent
        m_open = re.search(
            r"(?:open|launch)\s+(?:app|application|website|site)?\s*([a-zA-Z0-9_\-\.\:\/]+(?:\s+[a-zA-Z0-9_\-\.]+)*)",
            lower,
        )
        if m_open and not any(w in lower for w in ("file", "code", "script", "folder")):
            target_app = m_open.group(1).strip()
            if target_app not in ("the", "a", "an", "this", "that"):
                res = self._run_tool("open", target_app, executor)
                if res is not None:
                    executed.append(("open", target_app, res))

        # 16. Timer & Notification Intent
        m_timer = re.search(
            r"(?:set\s+(?:a\s+)?)?timer\s+(?:for\s+)?(\d+[smh]?)(?:\s+(?:for|to|called)?\s+(.+))?",
            lower,
        )
        if m_timer:
            dur = m_timer.group(1)
            lbl = m_timer.group(2) or "Alert"
            res = self._run_tool("timer", f"{dur} {lbl}", executor)
            if res is not None:
                executed.append(("timer", f"{dur} {lbl}", res))

        # 17. Git Workspace Intent
        if "git diff" in lower:
            res = self._run_tool("git", "diff", executor)
            if res is not None:
                executed.append(("git", "diff", res))
        elif any(w in lower for w in ("git status", "check git", "repo status", "uncommitted")):
            res = self._run_tool("git", "status", executor)
            if res is not None:
                executed.append(("git", "status", res))

        return executed

    def format_telemetry_injection(self, results: List[Tuple[str, str, ToolResult]]) -> str:
        """Format autonomous tool execution results as an internal system telemetry note."""
        if not results:
            return ""

        sections = ["[AUTONOMOUS DIRECTIVE EXECUTION TELEMETRY]"]
        for tool_name, args, res in results:
            status = "SUCCESS" if res.success else "FAULT"
            sections.append(f"▶ SUBSYSTEM: {tool_name.upper()} (status: {status})")
            sections.append((res.output or res.error or "").strip())
        sections.append(
            "[END TELEMETRY — Synthesize findings naturally in J.A.R.V.I.S. persona addressing Tyler Celotta]"
        )
        return "\n".join(sections)
