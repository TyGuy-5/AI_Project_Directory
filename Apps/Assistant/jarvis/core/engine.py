"""
J.A.R.V.I.S. Core Engine
Orchestrates the conversation loop, multi-provider LLM routing, safety & confirmation
gating, tool dispatch, memory, traces, skills, workflows, scheduler, and voice.
"""

from __future__ import annotations

import logging
import re
import shutil
import time
from datetime import datetime
from typing import Any, Generator

from ..daemon.scheduler import SchedulerStore, TaskScheduler
from ..deflock import DeFlockStore
from ..memory.commitments import CommitmentStore
from ..memory.store import ConversationMemory, LongTermMemory
from ..security.safety import (
    ActionAuditLog,
    ConfirmationManager,
    is_hard_blocked_shell,
    needs_tool_confirmation,
)
from ..skills import SkillManager
from ..tools.base import ToolRegistry, ToolResult
from ..tools.briefing_tools import DailyBriefingTool
from ..tools.code_tools import CodeDebugTool, CodeSearchTool
from ..tools.deflock_tools import DeFlockTool
from ..tools.fetch_tools import WebFetchTool
from ..tools.file_tools import (
    ChmodTool,
    ListDirTool,
    MakeDirTool,
    MoveFileTool,
    ReadFileTool,
    WriteFileTool,
)
from ..tools.git_tools import GitTool
from ..tools.godseye_tools import GodsEyeTool
from ..tools.governance_tools import (
    AuditTool,
    CancelTool,
    ConfirmTool,
    ScheduleTool,
    SkillTool,
    TraceTool,
    WorkflowTool,
)
from ..tools.macos_tools import AppLauncherTool, ClipboardTool, SystemVolumeTool, TimerTool
from ..tools.music_tools import AppleMusicTool
from ..tools.note_tools import (
    AddNoteTool,
    DeleteNoteTool,
    ListNotesTool,
    RecallTool,
    RememberTool,
)
from ..tools.pilot_tools import PilotTool
from ..tools.roamies_tools import (
    CardTool,
    CommitmentsTool,
    DoneTool,
    FocusTool,
    LiteModeTool,
    RemindTool,
    SnoozeTool,
    UsageTool,
)
from ..tools.system_tools import (
    AudioTool,
    CalculatorTool,
    ContextTool,
    DateTimeTool,
    DiagnosticsTool,
    ShellTool,
    SystemInfoTool,
)
from ..tools.vision_tools import FaceIdTool, MotionTool, ObjectTool, ScreenTool
from ..tools.vorssaint_tools import ALL_VORSSAINT_TOOLS, KeepAwakeTool
from ..tools.web_tools import DuckDuckGoSearchTool
from ..traces.store import TraceStore
from ..vision.analyzer import VisionAnalyzer
from ..voice.audio_manager import AudioManager
from ..workflow import WorkflowRunner
from .briefing_tracker import BriefingTracker
from .config import Config
from .dispatcher import DirectiveDispatcher
from .focus import FocusManager
from .lite import LITE_MAX_AGENT_STEPS, LITE_MAX_TURNS, LITE_TOOLS, lite_system_prompt
from .loop_guard import LoopGuard, LoopGuardConfig
from .ollama_client import OllamaClient, OllamaError
from .paths import get_config_dir
from .providers import ProviderError, ProviderRouter
from .usage import UsageLog, estimate_tokens

logger = logging.getLogger(__name__)

_AGENT_TOOL_RE = re.compile(r"^\s*(?:TOOL:\s*)?/([a-zA-Z0-9_-]+)(?:\s+(.*))?$", re.S)


class JarvisEngine:
    """
    The central brain of J.A.R.V.I.S.
    Connects the LLM router, memory, tools, safety gates, traces, skills,
    workflows, scheduler, and (optionally) voice.
    """

    def __init__(self, config: Config | None = None):
        self.config = config or Config()
        self.voice = None
        self.audio = AudioManager()
        self.degraded_mode: bool = False
        self.startup_warning: str | None = None
        self.active_model_label: str = self.config.model_name
        self._agent_enabled_override: bool | None = None
        self.lite_mode: bool = self.config.lite_mode
        self._presence: dict[str, str] = {"look": "orb", "state": "idle"}

        self._setup_memory()
        self._setup_security_and_observability()
        self._setup_client()
        self._setup_tools()
        self.dispatcher = DirectiveDispatcher(self.tools)
        self._setup_system_prompt()

    # ── Initialization ──────────────────────────────────────

    def _setup_memory(self):
        self.conversation = ConversationMemory(
            max_turns=self.config.max_context_turns,
        )
        self.long_term = LongTermMemory(self.config.memory_dir)
        self.commitments = CommitmentStore(self.config.memory_dir / "commitments.json")
        self.usage_log = UsageLog()
        self.focus = FocusManager()
        self.briefing_tracker = BriefingTracker()

    def _setup_security_and_observability(self):
        sec = self.config.security_settings
        self.audit_log_enabled = bool(sec.get("audit_log_enabled", True))
        self.audit_log = ActionAuditLog()
        ttl = int(sec.get("confirmation_ttl_seconds", 120))
        self.confirmations = ConfirmationManager(ttl_seconds=ttl)
        self.traces = TraceStore()
        self.deflock = DeFlockStore()
        self.skills = SkillManager()
        self.skills.discover(self.config.skills_directories)
        self.workflow_runner = WorkflowRunner(engine=self)
        self.scheduler_store = SchedulerStore()
        self.scheduler = TaskScheduler(
            self.scheduler_store,
            engine=self,
            poll_interval=self.config.scheduler_poll_interval,
        )
        self.loop_guard = LoopGuard(LoopGuardConfig(enabled=True))

    def _setup_tools(self):
        self.tools = ToolRegistry()

        # Register 33 core tools based on config
        if self.config.get("tools.system_commands", True):
            self.tools.register(ShellTool())
            self.tools.register(SystemInfoTool())
            self.tools.register(DateTimeTool())
            self.tools.register(ContextTool(lambda: self))
            self.tools.register(DiagnosticsTool(lambda: self.config))
            self.tools.register(AudioTool(lambda: self.audio))
            self.tools.register(DailyBriefingTool(lambda: self))
            self.tools.register(ClipboardTool())
            self.tools.register(AppLauncherTool())
            self.tools.register(SystemVolumeTool())
            self.tools.register(TimerTool(lambda: self.voice, lambda: self.audio))
            self.tools.register(GitTool())
            self.tools.register(WebFetchTool())

        if self.config.get("tools.calculator", True):
            self.tools.register(CalculatorTool())

        if self.config.get("tools.notes", True):
            self.tools.register(AddNoteTool(self.long_term))
            self.tools.register(ListNotesTool(self.long_term))
            self.tools.register(DeleteNoteTool(self.long_term))
            self.tools.register(RememberTool(self.long_term))
            self.tools.register(RecallTool(self.long_term))

        if self.config.get("tools.file_operations", True):
            self.tools.register(ReadFileTool())
            self.tools.register(ListDirTool())
            self.tools.register(WriteFileTool())
            self.tools.register(MoveFileTool())
            self.tools.register(ChmodTool())
            self.tools.register(MakeDirTool())

        if self.config.get("tools.code_assistant", True):
            self.tools.register(CodeDebugTool())
            self.tools.register(CodeSearchTool())

        if self.config.get("tools.vision", True):
            analyzer = VisionAnalyzer(config=self.config)
            self.tools.register(ScreenTool(analyzer=analyzer))
            self.tools.register(MotionTool())
            self.tools.register(FaceIdTool())
            self.tools.register(ObjectTool(analyzer=analyzer))

        if self.config.get("tools.web_search", True):
            self.tools.register(DuckDuckGoSearchTool())

        if self.config.get("tools.apple_music", True):
            self.tools.register(AppleMusicTool())

        # Register all 19 Vorssaint tools
        for tool_cls in ALL_VORSSAINT_TOOLS:
            self.tools.register(tool_cls())

        # Register governance, automation, and pilot tools
        self.tools.register(ScheduleTool(lambda: self))
        self.tools.register(SkillTool(lambda: self))
        self.tools.register(TraceTool(lambda: self))
        self.tools.register(WorkflowTool(lambda: self))
        self.tools.register(AuditTool(lambda: self))
        self.tools.register(ConfirmTool(lambda: self))
        self.tools.register(CancelTool(lambda: self))
        self.tools.register(PilotTool())
        self.tools.register(GodsEyeTool())
        self.tools.register(DeFlockTool(lambda: self))

        # Register Roamies-inspired tools (reminders, commitments, usage, focus, lite, cards)
        self.tools.register(RemindTool(lambda: self))
        self.tools.register(CommitmentsTool(lambda: self))
        self.tools.register(DoneTool(lambda: self))
        self.tools.register(SnoozeTool(lambda: self))
        self.tools.register(UsageTool(lambda: self))
        self.tools.register(FocusTool(lambda: self))
        self.tools.register(LiteModeTool(lambda: self))
        self.tools.register(CardTool())

    def _setup_client(self):
        self.client = OllamaClient(
            host=self.config.ollama_host,
            model=self.config.model_name,
            fallback_model=self.config.model_fallback,
            temperature=self.config.temperature,
            top_p=self.config.top_p,
            max_tokens=self.config.max_tokens,
            context_window=self.config.context_window,
        )
        self.router = ProviderRouter(self.config, ollama_client=self.client)

    def load_running_context(self) -> str:
        """Load global running context file (`get_config_dir()/context.md` or bundled fallback)."""
        user_ctx = get_config_dir() / "context.md"
        context_file = user_ctx if user_ctx.exists() else self.config.context_file
        if context_file.exists():
            try:
                return context_file.read_text(encoding="utf-8", errors="replace").strip()
            except Exception:
                return ""
        return ""

    def reload_context(self):
        """Re-read running context from disk and refresh system prompt."""
        self._setup_system_prompt()

    def _setup_system_prompt(self):
        """Build the full system prompt (or compact prompt when Lite Mode is active)."""
        now = datetime.now().strftime("%A, %B %d, %Y — %I:%M %p")
        if self.lite_mode:
            prompt = lite_system_prompt(self.config.persona_name, self.config.user_title, now)
            facts = self.long_term.pick_facts("", limit=16)
            if facts:
                prompt += "\n\nKnown facts:\n" + "\n".join(f"  - {k}: {v}" for k, v in facts.items())
            today_items = self.commitments.briefing_summary()
            if today_items:
                prompt += "\n\nDue today / overdue:\n" + "\n".join(f"  - {line}" for line in today_items[:6])
            self.conversation.max_turns = LITE_MAX_TURNS
        else:
            prompt = self.config.system_prompt.format(
                user_title=self.config.user_title,
                current_time=now,
            )

            running_context = self.load_running_context()
            if running_context:
                prompt += f"\n\n### GLOBAL RUNNING CONTEXT & USER DOSSIER:\n{running_context}\n"

            tool_desc = self.tools.tool_descriptions_for_prompt()
            if tool_desc:
                prompt += "\n" + tool_desc

            if self.skills.skill_names():
                prompt += "\n\n" + self.skills.get_catalog_xml()

            facts = self.long_term.pick_facts(running_context, limit=40)
            if facts:
                prompt += "\n\nThings you know about the user:\n"
                for k, v in facts.items():
                    prompt += f"  - {k}: {v}\n"

            today_items = self.commitments.briefing_summary()
            if today_items:
                prompt += "\n\nOpen reminders / commitments due today or overdue:\n"
                for line in today_items[:10]:
                    prompt += f"  - {line}\n"
            self.conversation.max_turns = self.config.max_context_turns

        history = self.conversation._history
        if history and history[0]["role"] == "system":
            history[0]["content"] = prompt
        else:
            self.conversation._history.insert(0, {"role": "system", "content": prompt})

    def set_lite_mode(self, enabled: bool) -> bool:
        """Enable or disable Lite Mode for small/local models and rebuild prompt."""
        self.lite_mode = bool(enabled)
        self._setup_system_prompt()
        return self.lite_mode

    def enable_voice(self):
        """Optionally enable TTS output."""
        if self.config.voice_enabled:
            try:
                from ..voice.tts import VoiceOutput

                self.voice = VoiceOutput(
                    engine_name=self.config.tts_engine,
                    voice=self.config.tts_voice,
                    rate=self.config.tts_rate,
                    voicebox_url=self.config.voicebox_url,
                    voicebox_voice=self.config.voicebox_voice,
                    voicebox_model=self.config.voicebox_model,
                    voicebox_speed=self.config.voicebox_speed,
                    voicebox_instructions=self.config.voicebox_instructions,
                )
            except Exception:
                self.voice = None

    # ── Startup & Greeting ──────────────────────────────────

    def startup(self, strict: bool = False) -> str:
        """
        Verify active LLM provider / Ollama connection and return active model label.
        In non-strict mode (`strict=False`), falls back cleanly to offline-fallback
        degraded mode when Ollama is unreachable and no cloud provider key is active.
        """
        self.degraded_mode = False
        self.startup_warning = None
        active_provider = self.router.active_provider

        if active_provider != "ollama" and self.router.has_key(active_provider):
            self.active_model_label = f"{active_provider}:{self.router.active_model}"
        else:
            try:
                self.active_model_label = self.client.ensure_model()
            except OllamaError as exc:
                if strict:
                    raise
                self.degraded_mode = True
                self.startup_warning = str(exc)
                self.active_model_label = f"{self.config.model_name} (offline-fallback)"
                logger.warning("Starting Jarvis in offline-fallback degraded mode: %s", exc)

        try:
            if self.audio.has_clip("startup"):
                self.audio.play_clip("startup")
            else:
                self.audio.play_effect("boot")
        except Exception:
            pass

        return self.active_model_label

    def greeting(self) -> str:
        """Generate a brief startup greeting via the active LLM router."""
        now = datetime.now().strftime("%I:%M %p")
        if self.degraded_mode and self.router.active_provider == "ollama":
            hour = datetime.now().hour
            period = "morning" if hour < 12 else "afternoon" if hour < 17 else "evening"
            return (
                f"Good {period}, {self.config.user_title}. "
                f"Local subsystems and tools are online in offline-fallback mode."
            )

        messages = self.conversation.get_messages() + [
            {
                "role": "user",
                "content": (
                    f"Greet me briefly. It is {now}. "
                    f"This is our initial activation for this session. "
                    f"Reference the time of day naturally. "
                    f"Keep it to 1-2 sentences, strictly in character as J.A.R.V.I.S."
                ),
            }
        ]
        try:
            response = self.router.chat(messages)
            return response.strip()
        except (OllamaError, ProviderError):
            hour = datetime.now().hour
            period = "morning" if hour < 12 else "afternoon" if hour < 17 else "evening"
            return f"Good {period}, {self.config.user_title}. All systems are online."

    # ── Tool Execution & Safety Gate ────────────────────────

    def _audit(self, channel: str, tool: str, args: Any, result: str) -> None:
        if self.audit_log_enabled:
            self.audit_log.log(channel, tool, args, result)

    def execute_tool(
        self,
        tool_name: str,
        args: str,
        *,
        channel: str = "cli",
        unattended: bool = False,
        via_web: bool = False,
        bypass_confirmation: bool = False,
    ) -> ToolResult:
        """Execute a registered tool with hard-block, confirmation gate, and audit log."""
        name = (tool_name or "").strip().lower()
        tool = self.tools.get(name)
        if tool is None:
            return ToolResult(False, "", f"Unknown tool: {tool_name}")

        if self.lite_mode and name not in LITE_TOOLS:
            return ToolResult(
                False,
                "",
                f"Tool '/{name}' is disabled while Lite Mode is on. Run `/lite off` to restore full tools.",
            )

        if name == "shell":
            hard_block = is_hard_blocked_shell(args)
            if hard_block:
                msg = f"Blocked dangerous command: {hard_block}"
                self._audit(channel, name, args, msg)
                return ToolResult(False, "", msg)

        sec = self.config.security_settings
        require_confirm = bool(sec.get("require_confirmation", True))
        confirm_mem = bool(sec.get("confirm_destructive_memory", False))

        if require_confirm and not bypass_confirmation:
            needs_confirm, summary = needs_tool_confirmation(
                name,
                args,
                confirm_destructive_memory=confirm_mem,
                via_web=via_web,
            )
            if needs_confirm:
                if unattended:
                    msg = f"Blocked: confirmation required in unattended mode ({summary})"
                    self._audit(channel, name, args, msg)
                    return ToolResult(False, "", msg)

                def _deferred() -> ToolResult:
                    return self.execute_tool(
                        name,
                        args,
                        channel=channel,
                        unattended=False,
                        via_web=via_web,
                        bypass_confirmation=True,
                    )

                pending = self.confirmations.create(
                    action_type="tool",
                    summary=summary,
                    tool_name=name,
                    args=args,
                    callback=_deferred,
                    channel=channel,
                )
                self._audit(channel, name, args, f"confirmation_pending:{pending.token_id}")
                return ToolResult(
                    True,
                    f"Confirmation required [{pending.token_id}]: {pending.summary}\n"
                    f"Reply 'yes' or '/confirm {pending.token_id}' to proceed, "
                    f"or 'no' / '/cancel {pending.token_id}' to abort.",
                )

        result = tool.execute(args)
        status_text = result.output if result.success else (result.error or result.output or "failed")
        self._audit(channel, name, args, status_text)
        return result

    def _execute_pending(self, pending) -> dict[str, Any]:
        if pending.callback is not None:
            res = pending.callback()
        else:
            res = self.execute_tool(
                pending.tool_name,
                pending.args,
                channel=pending.channel,
                bypass_confirmation=True,
            )
        if isinstance(res, ToolResult):
            return {
                "resolved": True,
                "approved": True,
                "token_id": pending.token_id,
                "success": res.success,
                "output": res.output if res.success else f"⚠ {res.error or 'Execution failed.'}",
                "error": res.error,
            }
        return {
            "resolved": True,
            "approved": True,
            "token_id": pending.token_id,
            "success": True,
            "output": str(res or "Action executed."),
            "error": None,
        }

    def _check_confirmation_interception(
        self,
        stripped: str,
        *,
        unattended: bool,
        channel: str,
    ) -> tuple[bool, str | None]:
        """Intercept `/confirm`, `/cancel`, or natural yes/no when confirmations are pending."""
        if not stripped:
            return False, None

        lower = stripped.lower()
        if lower == "/confirm" or lower.startswith("/confirm "):
            token_id = stripped.split(None, 1)[1].strip() if " " in stripped else None
            outcome = self.resolve_confirmation("yes", token_id=token_id)
            if not outcome["resolved"]:
                return True, f"⚠ {outcome['message']}"
            return True, outcome["output"]

        if lower == "/cancel" or lower.startswith("/cancel "):
            token_id = stripped.split(None, 1)[1].strip() if " " in stripped else None
            outcome = self.resolve_confirmation("no", token_id=token_id)
            if not outcome["resolved"]:
                return True, f"⚠ {outcome['message']}"
            return True, outcome["output"]

        if not unattended and self.confirmations.has_pending():
            if ConfirmationManager.is_affirmative(stripped):
                outcome = self.resolve_confirmation(stripped)
                if outcome["resolved"]:
                    self._record_trace(stripped, outcome["output"], agent=channel, outcome="ok")
                    return True, outcome["output"]
            elif ConfirmationManager.is_negative(stripped):
                outcome = self.resolve_confirmation(stripped)
                if outcome["resolved"]:
                    self._record_trace(stripped, outcome["output"], agent=channel, outcome="cancelled")
                    return True, outcome["output"]

        return False, None

    # ── Message Processing ──────────────────────────────────

    def _is_agent_mode(self, agent_mode: bool | None) -> bool:
        if agent_mode is not None:
            return agent_mode
        if self._agent_enabled_override is not None:
            return self._agent_enabled_override
        return self.config.agent_enabled

    def _record_trace(
        self,
        query: str,
        result: str,
        *,
        agent: str = "jarvis",
        outcome: str = "ok",
        started_at: float | None = None,
        steps: list[dict[str, Any]] | None = None,
    ) -> None:
        try:
            self.traces.record_trace(
                query=query,
                result=result,
                agent=agent,
                model=self.router.active_model,
                engine=self.router.active_provider,
                outcome=outcome,
                started_at=started_at,
                ended_at=time.time(),
                steps=steps,
            )
        except Exception:
            pass

    def process_input(
        self,
        user_input: str,
        *,
        unattended: bool = False,
        channel: str = "cli",
        via_web: bool = False,
        agent_mode: bool | None = None,
    ) -> str | None:
        """
        Process user input. Intercepts pending confirmations before dispatching,
        handles slash commands, runs autonomous dispatcher / optional agent loop,
        routes via `ProviderRouter`, and logs traces.
        """
        t0 = time.time()
        stripped = user_input.strip()

        intercepted, intercept_output = self._check_confirmation_interception(
            stripped, unattended=unattended, channel=channel
        )
        if intercepted:
            return intercept_output

        if stripped.startswith("/"):
            result = self._handle_command(
                stripped,
                unattended=unattended,
                channel=channel,
                via_web=via_web,
            )
            if result != "__EXIT__":
                self._record_trace(
                    stripped,
                    result or "",
                    agent=channel,
                    outcome="error" if (result or "").startswith("⚠") else "ok",
                    started_at=t0,
                )
            return result

        # Autonomous tool directive dispatch (if enabled)
        dispatched = []
        if self.config.get("tools.autonomous_dispatch", True):
            dispatched = self.dispatcher.analyze_and_dispatch(
                stripped,
                executor=lambda tn, ta: self.execute_tool(
                    tn, ta, channel=channel, unattended=unattended, via_web=via_web
                ),
            )
        telemetry_injection = self.dispatcher.format_telemetry_injection(dispatched)

        prompt_content = f"{stripped}\n\n{telemetry_injection}" if telemetry_injection else stripped
        self.conversation.add("user", prompt_content)
        messages = self.conversation.get_messages()
        steps = [
            {"step_type": "tool", "input": {"tool": tn, "args": ta}, "output": {"success": r.success}}
            for tn, ta, r in dispatched
        ]

        if self._is_agent_mode(agent_mode):
            response, agent_steps = self._run_agent_loop(
                messages,
                unattended=unattended,
                channel=channel,
                via_web=via_web,
                dispatched=dispatched,
            )
            steps.extend(agent_steps)
        else:
            response = self._chat_with_fallback(messages, dispatched)

        self.conversation.add("assistant", response)
        self._record_trace(stripped, response, agent=channel, started_at=t0, steps=steps)

        if self.voice and not unattended:
            self.voice.speak(response)

        return response

    def process_input_stream(
        self,
        user_input: str,
        *,
        unattended: bool = False,
        channel: str = "cli",
        via_web: bool = False,
        agent_mode: bool | None = None,
    ) -> Generator[str, None, None]:
        """Process user input with streaming output."""
        t0 = time.time()
        stripped = user_input.strip()

        intercepted, intercept_output = self._check_confirmation_interception(
            stripped, unattended=unattended, channel=channel
        )
        if intercepted:
            if intercept_output:
                yield intercept_output
            return

        if stripped.startswith("/"):
            result = self._handle_command(
                stripped,
                unattended=unattended,
                channel=channel,
                via_web=via_web,
            )
            if result and result != "__EXIT__":
                self._record_trace(
                    stripped,
                    result,
                    agent=channel,
                    outcome="error" if result.startswith("⚠") else "ok",
                    started_at=t0,
                )
            if result:
                yield result
            return

        dispatched = []
        if self.config.get("tools.autonomous_dispatch", True):
            dispatched = self.dispatcher.analyze_and_dispatch(
                stripped,
                executor=lambda tn, ta: self.execute_tool(
                    tn, ta, channel=channel, unattended=unattended, via_web=via_web
                ),
            )
        telemetry_injection = self.dispatcher.format_telemetry_injection(dispatched)
        prompt_content = f"{stripped}\n\n{telemetry_injection}" if telemetry_injection else stripped

        self.conversation.add("user", prompt_content)
        messages = self.conversation.get_messages()
        steps = [
            {"step_type": "tool", "input": {"tool": tn, "args": ta}, "output": {"success": r.success}}
            for tn, ta, r in dispatched
        ]

        if self._is_agent_mode(agent_mode):
            response_text, agent_steps = self._run_agent_loop(
                messages,
                unattended=unattended,
                channel=channel,
                via_web=via_web,
                dispatched=dispatched,
            )
            steps.extend(agent_steps)
            self.conversation.add("assistant", response_text)
            self._record_trace(stripped, response_text, agent=channel, started_at=t0, steps=steps)
            yield response_text
            if self.voice and not unattended:
                self.voice.speak(response_text)
            return

        full_response: list[str] = []
        if self.degraded_mode and self.router.active_provider == "ollama":
            fallback_msg = self._offline_response(dispatched, stream_style=True)
            full_response.append(fallback_msg)
            yield fallback_msg
        else:
            t_stream = time.time()
            try:
                for token in self.router.chat_stream(messages):
                    full_response.append(token)
                    yield token
                self._record_usage(messages, "".join(full_response), t_stream)
            except (OllamaError, ProviderError):
                fallback_msg = self._offline_response(dispatched, stream_style=True)
                full_response.append(fallback_msg)
                yield fallback_msg

        response_text = "".join(full_response)
        self.conversation.add("assistant", response_text)
        self._record_trace(stripped, response_text, agent=channel, started_at=t0, steps=steps)

        if self.voice and not unattended:
            self.voice.speak(response_text)

    def _record_usage(self, messages: list[dict[str, str]], response: str, started_at: float) -> None:
        try:
            in_chars = sum(len(str(m.get("content") or "")) for m in messages)
            self.usage_log.record(
                tokens_in=max(1, round(in_chars / 3.8)) if in_chars else 0,
                tokens_out=estimate_tokens(response),
                provider=self.router.active_provider,
                model=self.router.active_model,
                latency_ms=int((time.time() - started_at) * 1000),
            )
        except Exception:
            pass

    def _chat_with_fallback(
        self,
        messages: list[dict[str, str]],
        dispatched: list[tuple[str, str, ToolResult]],
    ) -> str:
        t0 = time.time()
        try:
            reply = self.router.chat(messages)
            self._record_usage(messages, reply, t0)
            return reply
        except (OllamaError, ProviderError):
            return self._offline_response(dispatched, stream_style=False)

    def _offline_response(
        self,
        dispatched: list[tuple[str, str, ToolResult]],
        *,
        stream_style: bool = False,
    ) -> str:
        if dispatched:
            summaries = [
                f"Subsystem {t.upper()} executed successfully."
                for t, _, r in dispatched
                if r.success
            ]
            tool_outputs = "\n\n".join(
                (r.output if r.success else (r.error or r.output or "Subsystem unavailable."))
                for _, _, r in dispatched
            )
            if stream_style:
                return f"Telemetric directives completed, {self.config.user_title}.\n\n{tool_outputs}"
            return (
                f"Telemetric directives completed, {self.config.user_title}.\n"
                f"{' '.join(summaries)}\n\n{tool_outputs}"
            )
        return (
            f"I apologize, {self.config.user_title}. The neural engine is currently unreachable; "
            "all local subsystems and slash commands remain operational."
        )

    def _run_agent_loop(
        self,
        messages: list[dict[str, str]],
        *,
        unattended: bool,
        channel: str,
        via_web: bool,
        dispatched: list[tuple[str, str, ToolResult]],
    ) -> tuple[str, list[dict[str, Any]]]:
        max_steps = min(
            LITE_MAX_AGENT_STEPS if self.lite_mode else 8,
            max(1, self.config.agent_max_steps),
        )
        self.loop_guard.reset()
        loop_messages = list(messages)
        steps: list[dict[str, Any]] = []

        for _step_idx in range(max_steps):
            loop_messages = self.loop_guard.compress_context(loop_messages)
            reply = self._chat_with_fallback(loop_messages, dispatched)
            m = _AGENT_TOOL_RE.match(reply.strip())
            if m and self.tools.get(m.group(1).lower()) is not None:
                tool_name = m.group(1).lower()
                tool_args = (m.group(2) or "").strip()
                verdict = self.loop_guard.check_call(tool_name, tool_args)
                if verdict.blocked:
                    return f"⚠ Agent loop halted: {verdict.reason}", steps
                res = self.execute_tool(
                    tool_name,
                    tool_args,
                    channel=channel,
                    unattended=unattended,
                    via_web=via_web,
                )
                steps.append(
                    {
                        "step_type": "agent_tool",
                        "input": {"tool": tool_name, "args": tool_args},
                        "output": {"success": res.success, "output": res.output[:300]},
                    }
                )
                tool_out = res.output if res.success else f"ERROR: {res.error}"
                if verdict.warned:
                    tool_out += f"\n[LoopGuard Notice: {verdict.reason}]"
                loop_messages.append({"role": "assistant", "content": reply})
                loop_messages.append({"role": "user", "content": f"[TOOL RESULT /{tool_name}]\n{tool_out}"})
                continue
            return reply, steps

        return f"Agent step limit ({max_steps}) reached, {self.config.user_title}.", steps

    # ── Commands ────────────────────────────────────────────

    def _handle_command(
        self,
        raw: str,
        *,
        unattended: bool = False,
        channel: str = "cli",
        via_web: bool = False,
    ) -> str | None:
        """Parse and execute a /command."""
        parts = raw.lstrip("/").split(None, 1)
        cmd_name = parts[0].lower()
        cmd_args = parts[1] if len(parts) > 1 else ""

        if cmd_name == "help":
            return self.tools.help_text()
        if cmd_name == "clear":
            self.conversation.clear()
            return f"Conversation history cleared, {self.config.user_title}. My long-term memory remains intact."
        if cmd_name in ("exit", "quit", "shutdown"):
            return "__EXIT__"
        if cmd_name == "model":
            return (
                f"Active provider: {self.router.active_provider} | "
                f"Model: {self.active_model_label}"
            )
        if cmd_name == "provider":
            return self._handle_provider_command(cmd_args)
        if cmd_name == "agent":
            sub = cmd_args.strip().lower()
            if sub == "on":
                self._agent_enabled_override = True
                return f"Multi-step agent loop enabled (max {self.config.agent_max_steps} steps)."
            if sub == "off":
                self._agent_enabled_override = False
                return "Multi-step agent loop disabled (single-turn mode)."
            state = "enabled" if self._is_agent_mode(None) else "disabled"
            return f"Agent loop is currently {state}. Use `/agent on` or `/agent off`."
        if cmd_name == "voice":
            return self._toggle_voice(cmd_args)
        if cmd_name in ("diag", "diagnostics"):
            res = self.execute_tool("diagnostics", cmd_args, channel=channel, unattended=unattended, via_web=via_web)
            return res.output if res.success else f"⚠ {res.error}"
        if cmd_name in ("search", "ddg"):
            res = self.execute_tool("web", cmd_args, channel=channel, unattended=unattended, via_web=via_web)
            return res.output if res.success else f"⚠ {res.error}"
        if cmd_name in ("cam", "camera"):
            res = self.execute_tool("screen", cmd_args, channel=channel, unattended=unattended, via_web=via_web)
            return res.output if res.success else f"⚠ {res.error}"

        if self.tools.get(cmd_name) is None:
            return (
                f"I'm afraid I don't recognise that command, {self.config.user_title}: "
                f"/{cmd_name}. Type /help for available commands."
            )

        result = self.execute_tool(
            cmd_name,
            cmd_args,
            channel=channel,
            unattended=unattended,
            via_web=via_web,
        )
        if result.success:
            return result.output
        return f"⚠ {result.error or f'I encountered a difficulty executing that, {self.config.user_title}.'}"

    def _handle_provider_command(self, args: str) -> str:
        tokens = args.strip().split()
        if not tokens or tokens[0].lower() == "list":
            lines = ["── Configured LLM Providers ──"]
            for p in self.list_providers():
                marker = "★" if p["active"] else " "
                status = "ready" if p["configured"] else "missing key"
                lines.append(f"  {marker} {p['name']:<12} model={p['model']} ({status})")
            return "\n".join(lines)
        sub = tokens[0].lower()
        target = tokens[1] if sub == "set" and len(tokens) > 1 else tokens[0]
        model = tokens[2] if sub == "set" and len(tokens) > 2 else (tokens[1] if sub != "set" and len(tokens) > 1 else None)
        try:
            info = self.set_provider(target, model=model)
            return f"Switched active provider to {info['provider']} (model: {info['model']})."
        except ValueError as exc:
            return f"⚠ {exc}"

    def _toggle_voice(self, args: str) -> str:
        subcmd = args.strip().lower()
        if subcmd == "on":
            self.config._data.setdefault("voice", {})["enabled"] = True
            self.enable_voice()
            if self.voice:
                self.audio.play_effect("notify")
                return f"Voice systems online, {self.config.user_title}."
            return f"I'm afraid voice synthesis is unavailable on this platform, {self.config.user_title}."
        if subcmd == "off":
            if self.voice:
                self.voice.stop()
            self.voice = None
            return f"Voice systems offline, {self.config.user_title}. I shall communicate solely via text."
        if subcmd == "test":
            if not self.voice:
                self.enable_voice()
            if self.voice:
                self.voice.speak(
                    f"Audio diagnostic test nominal, {self.config.user_title}. Vocal synthesis is fully operational."
                )
                return f"Transmitting vocal test, {self.config.user_title}."
            return f"Voice synthesis is unavailable on this system, {self.config.user_title}."
        status = "online" if self.voice else "offline"
        return (
            f"Voice systems are currently {status}, {self.config.user_title}. "
            "You may toggle them with /voice on, /voice off, or /voice test."
        )

    # ── Web / Companion Helper APIs (Milestone 3) ───────────

    def get_status_payload(self) -> dict[str, Any]:
        return {
            "status": "online",
            "model": self.active_model_label,
            "provider": self.router.active_provider,
            "degraded_mode": self.degraded_mode,
            "persona": self.config.persona_name,
            "user_title": self.config.user_title,
            "ollama_connected": self.client.is_server_running(),
            "memory_turns": self.conversation.turn_count,
            "facts_count": len(self.long_term.all_facts()),
            "has_context": (get_config_dir() / "context.md").exists() or self.config.context_file.exists(),
            "scheduler_active": self.scheduler.is_running,
            "pending_confirmations": len(self.confirmations.list_pending()),
            "presence": self.get_presence(),
            "lite_mode": self.lite_mode,
            "commitments_today": len([x for x in self.commitments.list_items()["today"] if not x["done"]]),
            "usage_today": self.usage_log.today(),
            "focus": self.focus.status(),
        }

    def list_providers(self) -> list[dict[str, Any]]:
        return self.router.list_providers()

    def set_provider(self, provider: str, model: str | None = None) -> dict[str, Any]:
        prov, active_model = self.router.set_provider(provider, model=model)
        if prov == "ollama":
            self.client._active_model = active_model
            self.active_model_label = active_model
        else:
            self.active_model_label = f"{prov}:{active_model}"
        return {"provider": prov, "model": active_model, "active_model": self.active_model_label}

    def list_skills(self) -> list[dict[str, Any]]:
        return [
            {
                "name": s.name,
                "version": s.version,
                "description": s.description,
                "tags": list(s.tags),
                "depends": list(s.depends),
            }
            for s in self.skills.list_skills()
        ]

    def list_scheduled_tasks(self, status: str | None = None) -> list[dict[str, Any]]:
        return [t.to_dict() for t in self.scheduler.list_tasks(status=status)]

    def create_scheduled_task(
        self,
        prompt: str,
        schedule_type: str,
        schedule_value: str,
        **kwargs: Any,
    ) -> dict[str, Any]:
        return self.scheduler.create_task(prompt, schedule_type, schedule_value, **kwargs).to_dict()

    def delete_scheduled_task(self, task_id: str) -> bool:
        return self.scheduler.delete_task(task_id)

    def query_traces(self, query: str = "", limit: int = 20) -> list[dict[str, Any]]:
        if query and query.strip():
            return self.traces.search(query.strip(), limit=limit)
        return self.traces.recent(limit=limit)

    def get_audit_entries(self, limit: int = 100) -> list[dict[str, Any]]:
        return self.audit_log.recent(limit=limit)

    def list_pending_confirmations(self) -> list[dict[str, Any]]:
        return [
            {
                "token_id": item.token_id,
                "action_type": item.action_type,
                "summary": item.summary,
                "tool_name": item.tool_name,
                "args": item.args,
                "expires_at": item.expires_at,
                "channel": item.channel,
            }
            for item in self.confirmations.list_pending()
        ]

    def resolve_confirmation(self, decision: str, token_id: str | None = None) -> dict[str, Any]:
        target = self.confirmations.peek(token_id=token_id)
        if target is None:
            return {"resolved": False, "approved": False, "message": "No matching pending confirmation."}

        dec = (decision or "").strip()
        if ConfirmationManager.is_affirmative(dec):
            approved_item = self.confirmations.resolve("yes", token_id=target.token_id)
            if approved_item is None:
                return {"resolved": False, "approved": False, "message": "Confirmation expired or not found."}
            return self._execute_pending(approved_item)

        if ConfirmationManager.is_negative(dec):
            self.confirmations.cancel(token_id=target.token_id)
            self._audit(target.channel, target.tool_name, target.args, f"cancelled:{target.token_id}")
            return {
                "resolved": True,
                "approved": False,
                "token_id": target.token_id,
                "success": True,
                "output": f"Action cancelled [{target.token_id}], {self.config.user_title}.",
                "error": None,
            }

        return {"resolved": False, "approved": False, "message": f"Invalid decision '{decision}'. Use yes or no."}

    def get_presence(self) -> dict[str, str]:
        return dict(self._presence)

    def set_presence(self, look: str | None = None, state: str | None = None) -> dict[str, str]:
        if look is not None:
            norm_look = look.strip().lower()
            if norm_look not in ("orb", "humanoid"):
                raise ValueError("Presence look must be 'orb' or 'humanoid'")
            self._presence["look"] = norm_look
        if state is not None:
            norm_state = state.strip().lower()
            if norm_state not in ("idle", "listening", "thinking", "speaking", "paused"):
                raise ValueError(f"Invalid presence state: {state!r}")
            self._presence["state"] = norm_state
        return dict(self._presence)

    def list_notes(self) -> list[dict[str, Any]]:
        return self.long_term.list_notes()

    def add_note(self, content: str, tags: list[str] | None = None) -> dict[str, Any]:
        return self.long_term.add_note(content, tags=tags)

    def list_facts(self, include_untrusted: bool = False) -> dict[str, str]:
        return self.long_term.all_facts(include_untrusted=include_untrusted)

    def set_fact(self, key: str, value: str, trust: str = "trusted") -> dict[str, Any]:
        stored_trust = self.long_term.set_fact(key, value, trust=trust)
        self.reload_context()
        return {"key": key, "value": value, "trust": stored_trust}

    def get_context(self) -> str:
        return self.load_running_context()

    def update_context(self, entry: str, *, replace: bool = False) -> str:
        user_ctx = get_config_dir() / "context.md"
        user_ctx.parent.mkdir(parents=True, exist_ok=True)
        if replace:
            user_ctx.write_text(entry.strip() + "\n", encoding="utf-8")
        else:
            if not user_ctx.exists() and self.config.bundled_context_file.exists():
                shutil.copy2(self.config.bundled_context_file, user_ctx)
            existing = user_ctx.read_text(encoding="utf-8", errors="replace") if user_ctx.exists() else ""
            sep = "" if (not existing or existing.endswith("\n")) else "\n"
            user_ctx.write_text(f"{existing}{sep}- {entry.strip()}\n", encoding="utf-8")
        self.reload_context()
        return self.load_running_context()

    # ── Cleanup ─────────────────────────────────────────────

    def shutdown(self):
        """Save session and clean up all subsystems."""
        try:
            messages = self.conversation.get_messages()
            if len(messages) > 1:
                self.long_term.save_session(messages)
        except Exception:
            pass
        try:
            if self.voice:
                self.voice.stop()
        except Exception:
            pass
        try:
            if self.audio.has_clip("shutdown"):
                self.audio.play_clip("shutdown", async_play=False)
            self.audio.stop_all()
        except Exception:
            pass
        try:
            KeepAwakeTool.cleanup()
        except Exception:
            pass
        try:
            self.scheduler.stop()
        except Exception:
            pass
        try:
            self.scheduler_store.close()
        except Exception:
            pass
        try:
            self.traces.close()
        except Exception:
            pass
        try:
            self.deflock.close()
        except Exception:
            pass
        try:
            self.audit_log.close()
        except Exception:
            pass
