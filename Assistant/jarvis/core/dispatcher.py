"""
Autonomous Directive Dispatcher for J.A.R.V.I.S.
Detects user intent from natural language, automatically invokes relevant tools,
and injects real-time telemetry into the conversational reasoning loop.
"""

import re
from typing import Dict, Any, List, Optional, Tuple
from ..tools.base import ToolRegistry, ToolResult


class DirectiveDispatcher:
    """
    Evaluates conversational inputs for automatic tool triggering.
    Allows Tyler to speak naturally without typing explicit /commands.
    """

    def __init__(self, registry: ToolRegistry):
        self.registry = registry

    def analyze_and_dispatch(self, text: str) -> List[Tuple[str, str, ToolResult]]:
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
            tool = self.registry.get("web")
            if tool:
                res = tool.execute(query)
                executed.append(("web", query, res))

        # 2. System Telemetry / Data Intent
        sys_keywords = ("system data", "system info", "system status", "system telemetry", "hardware data", "battery status", "system metrics")
        if any(kw in lower for kw in sys_keywords):
            tool = self.registry.get("sysinfo")
            if tool:
                res = tool.execute("")
                executed.append(("sysinfo", "", res))

        # 3. Apple Music Intent
        if any(w in lower for w in ("play music", "put on some music", "start music", "play song")):
            tool = self.registry.get("music")
            if tool:
                res = tool.execute("play")
                executed.append(("music", "play", res))
        elif any(w in lower for w in ("pause music", "stop music", "pause song")):
            tool = self.registry.get("music")
            if tool:
                res = tool.execute("pause")
                executed.append(("music", "pause", res))
        elif any(w in lower for w in ("what's playing", "what is playing", "current song", "what song is this")):
            tool = self.registry.get("music")
            if tool:
                res = tool.execute("current")
                executed.append(("music", "current", res))

        # 4. Screen / Vision Intent
        if any(w in lower for w in ("look at my screen", "what's on my screen", "check my screen", "take a screenshot", "analyze screen")):
            tool = self.registry.get("screen")
            if tool:
                res = tool.execute(text)
                executed.append(("screen", text, res))

        # 5. Motion Tracking Intent
        if any(w in lower for w in ("motion tracking", "check motion", "motion scan", "detect motion")):
            tool = self.registry.get("motion")
            if tool:
                res = tool.execute("")
                executed.append(("motion", "", res))

        # 6. Facial Recognition Intent
        if any(w in lower for w in ("facial recognition", "verify my face", "biometric scan", "who am i looking at", "scan face")):
            tool = self.registry.get("face")
            if tool:
                res = tool.execute("verify")
                executed.append(("face", "verify", res))

        # 7. Object Recognition Intent
        if any(w in lower for w in ("object recognition", "detect objects", "what objects do you see", "scan sector")):
            tool = self.registry.get("objects")
            if tool:
                res = tool.execute("")
                executed.append(("objects", "", res))

        # 8. Diagnostics Intent
        if any(w in lower for w in ("run diagnostic", "run diagnostics", "diagnostics scan", "check subsystems")):
            tool = self.registry.get("diagnostics")
            if tool:
                res = tool.execute("")
                executed.append(("diagnostics", "", res))

        # 9. Time Intent
        if any(w in lower for w in ("what time is it", "current time", "what's the time")):
            tool = self.registry.get("time")
            if tool:
                res = tool.execute("")
                executed.append(("time", "", res))

        # 10. File Management Directives
        m_move = re.search(r"(?:move|rename)\s+(?:file\s+)?([^\s]+)\s+(?:to\s+)?([^\s]+)", lower)
        if m_move:
            tool = self.registry.get("mv")
            if tool:
                src, dst = m_move.group(1), m_move.group(2)
                res = tool.execute(f"{src} {dst}")
                executed.append(("mv", f"{src} {dst}", res))

        m_chmod = re.search(r"(?:chmod|change\s+permissions?\s+(?:on\s+)?(?:to\s+)?)\s*([+\-\w\d]+)\s+([^\s]+)", lower)
        if m_chmod:
            tool = self.registry.get("chmod")
            if tool:
                mode, target = m_chmod.group(1), m_chmod.group(2)
                res = tool.execute(f"{mode} {target}")
                executed.append(("chmod", f"{mode} {target}", res))

        m_make = re.search(r"(?:make|create|write)\s+(?:a\s+)?(?:new\s+)?file\s+([^\s]+)(?:\s+with\s+(.+))?", lower)
        if m_make:
            tool = self.registry.get("write")
            if tool:
                filepath = m_make.group(1)
                content = m_make.group(2) or ""
                res = tool.execute(f"{filepath} {content}")
                executed.append(("write", filepath, res))

        # 11. Code Debugging Intent
        m_debug = re.search(r"(?:debug|analyze|inspect|check)\s+(?:code|file|script)\s+([^\s]+\.(?:py|js|sh|ts))", lower)
        if m_debug:
            tool = self.registry.get("debug")
            if tool:
                target_file = m_debug.group(1)
                res = tool.execute(target_file)
                executed.append(("debug", target_file, res))

        # 12. Daily Briefing / Morning Protocol Intent
        if any(w in lower for w in ("daily briefing", "morning briefing", "morning protocol", "brief me", "give me a briefing", "daily report")):
            tool = self.registry.get("briefing")
            if tool:
                res = tool.execute("")
                executed.append(("briefing", "", res))

        # 13. Clipboard Copilot Intent
        if any(w in lower for w in ("what's on my clipboard", "read clipboard", "check clipboard", "clipboard content")):
            tool = self.registry.get("clip")
            if tool:
                res = tool.execute("")
                executed.append(("clip", "", res))
        elif "copy to clipboard" in lower or "put on clipboard" in lower:
            m_clip = re.search(r"(?:copy\s+to\s+clipboard|put\s+on\s+clipboard)\s+(.+)", lower)
            if m_clip:
                tool = self.registry.get("clip")
                if tool:
                    res = tool.execute(m_clip.group(1))
                    executed.append(("clip", m_clip.group(1), res))

        # 14. Volume Control Intent
        m_vol = re.search(r"(?:set\s+)?(?:system\s+)?volume\s+(?:to\s+)?(\d{1,3})", lower)
        if m_vol:
            tool = self.registry.get("volume")
            if tool:
                val = m_vol.group(1)
                res = tool.execute(val)
                executed.append(("volume", val, res))
        elif any(w in lower for w in ("check volume", "what is the volume", "system volume")):
            tool = self.registry.get("volume")
            if tool:
                res = tool.execute("")
                executed.append(("volume", "", res))

        # 15. App Launcher Intent
        m_open = re.search(r"(?:open|launch)\s+(?:app|application|website|site)?\s*([a-zA-Z0-9_\-\.\:\/]+(?:\s+[a-zA-Z0-9_\-\.]+)*)", lower)
        if m_open and not any(w in lower for w in ("file", "code", "script", "folder")):
            target_app = m_open.group(1).strip()
            if target_app not in ("the", "a", "an", "this", "that"):
                tool = self.registry.get("open")
                if tool:
                    res = tool.execute(target_app)
                    executed.append(("open", target_app, res))

        # 16. Timer & Notification Intent
        m_timer = re.search(r"(?:set\s+(?:a\s+)?)?timer\s+(?:for\s+)?(\d+[smh]?)(?:\s+(?:for|to|called)?\s+(.+))?", lower)
        if m_timer:
            tool = self.registry.get("timer")
            if tool:
                dur = m_timer.group(1)
                lbl = m_timer.group(2) or "Alert"
                res = tool.execute(f"{dur} {lbl}")
                executed.append(("timer", f"{dur} {lbl}", res))

        # 17. Git Workspace Intent
        if "git diff" in lower:
            tool = self.registry.get("git")
            if tool:
                res = tool.execute("diff")
                executed.append(("git", "diff", res))
        elif any(w in lower for w in ("git status", "check git", "repo status", "uncommitted")):
            tool = self.registry.get("git")
            if tool:
                res = tool.execute("status")
                executed.append(("git", "status", res))

        # 18. Vorssaint Utility Suite Intents
        if any(w in lower for w in ("mute mic", "mute my mic", "mute microphone")):
            if tool := self.registry.get("mic"):
                executed.append(("mic", "mute", tool.execute("mute")))
        elif any(w in lower for w in ("unmute mic", "unmute microphone")):
            if tool := self.registry.get("mic"):
                executed.append(("mic", "unmute", tool.execute("unmute")))

        if any(w in lower for w in ("keep mac awake", "keep awake", "prevent sleep")):
            if tool := self.registry.get("awake"):
                executed.append(("awake", "on", tool.execute("on")))
        elif any(w in lower for w in ("allow sleep", "stop keeping awake")):
            if tool := self.registry.get("awake"):
                executed.append(("awake", "off", tool.execute("off")))

        if any(w in lower for w in ("listening ports", "open ports", "check ports")):
            if tool := self.registry.get("ports"):
                executed.append(("ports", "list", tool.execute("list")))

        if any(w in lower for w in ("system alerts", "energy hogs", "check alerts")):
            if tool := self.registry.get("alerts"):
                executed.append(("alerts", "", tool.execute("")))

        if any(w in lower for w in ("clipboard history", "recent clips")):
            if tool := self.registry.get("cliphist"):
                executed.append(("cliphist", "list", tool.execute("list")))

        if any(w in lower for w in ("ai agents", "claude sessions", "codex sessions", "cursor agents")):
            if tool := self.registry.get("agents"):
                executed.append(("agents", "", tool.execute("")))

        if any(w in lower for w in ("toggle dark mode", "dark mode")):
            if tool := self.registry.get("toggle"):
                executed.append(("toggle", "darkmode", tool.execute("darkmode")))

        return executed

    def format_telemetry_injection(self, results: List[Tuple[str, str, ToolResult]]) -> str:
        """
        Format autonomous tool execution results as an internal system telemetry note.
        """
        if not results:
            return ""

        sections = ["[AUTONOMOUS DIRECTIVE EXECUTION TELEMETRY]"]
        for tool_name, args, res in results:
            status = "SUCCESS" if res.success else "FAULT"
            sections.append(f"▶ SUBSYSTEM: {tool_name.upper()} (status: {status})")
            sections.append(res.output.strip())
        sections.append("[END TELEMETRY — Synthesize findings naturally in J.A.R.V.I.S. persona addressing Tyler Celotta]")
        return "\n".join(sections)
