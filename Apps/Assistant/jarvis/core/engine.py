"""
J.A.R.V.I.S. Core Engine
Orchestrates the conversation loop, tool dispatch, memory, and model interaction.
"""

import sys
from datetime import datetime
from typing import Generator

from .config import Config
from .ollama_client import OllamaClient, OllamaError
from ..memory.store import ConversationMemory, LongTermMemory
from ..tools.base import ToolRegistry, ToolResult
from ..tools.system_tools import (
    ShellTool,
    SystemInfoTool,
    CalculatorTool,
    DateTimeTool,
    ContextTool,
    DiagnosticsTool,
    AudioTool,
)
from ..voice.audio_manager import AudioManager
from ..tools.note_tools import (
    AddNoteTool,
    ListNotesTool,
    DeleteNoteTool,
    RememberTool,
    RecallTool,
)
from ..tools.file_tools import (
    ReadFileTool,
    ListDirTool,
    WriteFileTool,
    MoveFileTool,
    ChmodTool,
    MakeDirTool,
)
from ..tools.code_tools import CodeDebugTool, CodeSearchTool
from ..tools.vision_tools import ScreenTool, MotionTool, FaceIdTool, ObjectTool
from ..tools.web_tools import DuckDuckGoSearchTool
from ..tools.music_tools import AppleMusicTool
from ..tools.briefing_tools import DailyBriefingTool
from ..tools.macos_tools import ClipboardTool, AppLauncherTool, SystemVolumeTool, TimerTool
from ..tools.git_tools import GitTool
from ..tools.fetch_tools import WebFetchTool
from ..tools.vorssaint_tools import (
    ClipHistoryTool,
    SnippetTool,
    CleanURLTool,
    ShelfTool,
    ScratchpadTool,
    UnitConvertTool,
    ColorTool,
    MicControlTool,
    OutputAudioTool,
    PortManagerTool,
    HomebrewTool,
    CleanerTool,
    UninstallerTool,
    KeepAwakeTool,
    QuickTogglesTool,
    QuitAppsTool,
    SystemAlertsTool,
    MediaTools,
    AIAgentsTool,
)
from .dispatcher import DirectiveDispatcher


class JarvisEngine:
    """
    The central brain of J.A.R.V.I.S.
    Connects the LLM, memory, tools, and (optionally) voice.
    """

    def __init__(self, config: Config | None = None):
        self.config = config or Config()
        self.voice = None
        self.audio = AudioManager()
        self._setup_memory()
        self._setup_tools()
        self.dispatcher = DirectiveDispatcher(self.tools)
        self._setup_client()
        self._setup_system_prompt()

    # ── Initialization ──────────────────────────────────────

    def _setup_memory(self):
        self.conversation = ConversationMemory(
            max_turns=self.config.max_context_turns,
        )
        self.long_term = LongTermMemory(self.config.memory_dir)

    def _setup_tools(self):
        self.tools = ToolRegistry()

        # Register built-in tools based on config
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
            self.tools.register(ScreenTool())
            self.tools.register(MotionTool())
            self.tools.register(FaceIdTool())
            self.tools.register(ObjectTool())

        if self.config.get("tools.web_search", True):
            self.tools.register(DuckDuckGoSearchTool())

        if self.config.get("tools.apple_music", True):
            self.tools.register(AppleMusicTool())

        if self.config.get("tools.vorssaint", True):
            for vt in (
                ClipHistoryTool(),
                SnippetTool(),
                CleanURLTool(),
                ShelfTool(),
                ScratchpadTool(),
                UnitConvertTool(),
                ColorTool(),
                MicControlTool(),
                OutputAudioTool(),
                PortManagerTool(),
                HomebrewTool(),
                CleanerTool(),
                UninstallerTool(),
                KeepAwakeTool(),
                QuickTogglesTool(),
                QuitAppsTool(),
                SystemAlertsTool(),
                MediaTools(),
                AIAgentsTool(),
            ):
                self.tools.register(vt)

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

    def load_running_context(self) -> str:
        """Load global running context file if present on disk."""
        context_file = self.config.context_file
        if context_file.exists():
            try:
                return context_file.read_text(errors="replace").strip()
            except Exception:
                return ""
        return ""

    def reload_context(self):
        """Re-read running context from disk and refresh system prompt."""
        self._setup_system_prompt()

    def _setup_system_prompt(self):
        """Build the full system prompt with persona + tools + running context + facts."""
        now = datetime.now().strftime("%A, %B %d, %Y — %I:%M %p")
        prompt = self.config.system_prompt.format(
            user_title=self.config.user_title,
            current_time=now,
        )

        # Inject global running context dossier
        running_context = self.load_running_context()
        if running_context:
            prompt += f"\n\n### GLOBAL RUNNING CONTEXT & USER DOSSIER:\n{running_context}\n"

        # Inject tool descriptions
        tool_desc = self.tools.tool_descriptions_for_prompt()
        if tool_desc:
            prompt += "\n" + tool_desc

        # Inject known facts from long-term memory
        facts = self.long_term.all_facts()
        if facts:
            prompt += "\n\nThings you know about the user:\n"
            for k, v in facts.items():
                prompt += f"  - {k}: {v}\n"

        # Update in-place if already present, otherwise add
        history = self.conversation._history
        if history and history[0]["role"] == "system":
            history[0]["content"] = prompt
        else:
            self.conversation._history.insert(0, {"role": "system", "content": prompt})

    def enable_voice(self):
        """Optionally enable TTS output."""
        if self.config.voice_enabled:
            try:
                from ..voice.tts import VoiceOutput

                self.voice = VoiceOutput(
                    engine_name=self.config.tts_engine,
                    voice=self.config.tts_voice,
                )
            except Exception:
                self.voice = None

    # ── Startup ─────────────────────────────────────────────

    def startup(self) -> str:
        """
        Verify Ollama connection and return a startup status message.
        Raises OllamaError if the server or model is unavailable.
        """
        active_model = self.client.ensure_model()
        # Play custom voice clip if present, otherwise play HUD boot chime
        if self.audio.has_clip("startup"):
            self.audio.play_clip("startup")
        else:
            self.audio.play_effect("boot")
        return active_model

    def greeting(self) -> str:
        """Generate a brief startup greeting via the LLM."""
        now = datetime.now().strftime("%I:%M %p")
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
            response = self.client.chat(messages)
            # Don't add the greeting prompt/response to ongoing conversation
            return response.strip()
        except OllamaError:
            return f"Good {'morning' if datetime.now().hour < 12 else 'afternoon' if datetime.now().hour < 17 else 'evening'}, {self.config.user_title}. All systems are online."

    # ── Message Processing ──────────────────────────────────

    def process_input(self, user_input: str) -> str | None:
        """
        Process user input. Automatically detects and triggers relevant tools,
        or handles explicit slash commands.
        """
        stripped = user_input.strip()

        # Handle explicit slash commands
        if stripped.startswith("/"):
            return self._handle_command(stripped)

        # Autonomous tool directive dispatch
        dispatched = self.dispatcher.analyze_and_dispatch(stripped)
        telemetry_injection = self.dispatcher.format_telemetry_injection(dispatched)

        prompt_content = stripped
        if telemetry_injection:
            prompt_content = f"{stripped}\n\n{telemetry_injection}"

        self.conversation.add("user", prompt_content)
        messages = self.conversation.get_messages()

        try:
            response = self.client.chat(messages)
        except OllamaError:
            # If Ollama is cold or times out, formulate response directly from telemetry
            if dispatched:
                summaries = [f"Subsystem {t.upper()} executed successfully." for t, _, r in dispatched if r.success]
                tool_outputs = "\n\n".join(r.output for _, _, r in dispatched)
                response = (
                    f"Telemetric directives completed, {self.config.user_title}.\n"
                    f"{' '.join(summaries)}\n\n{tool_outputs}"
                )
            else:
                response = f"I apologize, {self.config.user_title}. The local neural engine is currently experiencing high computational load. All internal subsystems remain operational."

        self.conversation.add("assistant", response)

        if self.voice:
            self.voice.speak(response)

        return response

    def process_input_stream(self, user_input: str) -> Generator[str, None, None]:
        """
        Process user input with streaming output.
        Automatically dispatches autonomous tools and streams response tokens.
        """
        stripped = user_input.strip()

        # Handle slash commands (not streamed)
        if stripped.startswith("/"):
            result = self._handle_command(stripped)
            if result:
                yield result
            return

        # Autonomous tool directive dispatch
        dispatched = self.dispatcher.analyze_and_dispatch(stripped)
        telemetry_injection = self.dispatcher.format_telemetry_injection(dispatched)

        prompt_content = stripped
        if telemetry_injection:
            prompt_content = f"{stripped}\n\n{telemetry_injection}"

        self.conversation.add("user", prompt_content)
        messages = self.conversation.get_messages()

        full_response = []
        try:
            for token in self.client.chat_stream(messages):
                full_response.append(token)
                yield token
        except OllamaError:
            if dispatched:
                fallback_msg = (
                    f"Telemetric directives completed, {self.config.user_title}.\n\n"
                    + "\n\n".join(r.output for _, _, r in dispatched)
                )
                full_response.append(fallback_msg)
                yield fallback_msg
            else:
                fallback_msg = f"Neural engine latency threshold exceeded, {self.config.user_title}. Subsystems remain online."
                full_response.append(fallback_msg)
                yield fallback_msg

        response_text = "".join(full_response)
        self.conversation.add("assistant", response_text)

        if self.voice:
            self.voice.speak(response_text)

    # ── Commands ────────────────────────────────────────────

    def _handle_command(self, raw: str) -> str | None:
        """Parse and execute a /command."""
        parts = raw.lstrip("/").split(None, 1)
        cmd_name = parts[0].lower()
        cmd_args = parts[1] if len(parts) > 1 else ""

        # Built-in meta commands
        if cmd_name == "help":
            return self.tools.help_text()
        if cmd_name == "clear":
            self.conversation.clear()
            return f"Conversation history cleared, {self.config.user_title}. My long-term memory remains intact."
        if cmd_name in ("exit", "quit", "shutdown"):
            return "__EXIT__"
        if cmd_name == "model":
            return f"Active model telemetry: {self.client._active_model}"
        if cmd_name == "voice":
            return self._toggle_voice(cmd_args)
        if cmd_name in ("diag", "diagnostics"):
            diag_tool = self.tools.get("diagnostics")
            if diag_tool:
                return diag_tool.execute(cmd_args).output
        if cmd_name in ("search", "ddg"):
            web_tool = self.tools.get("web")
            if web_tool:
                return web_tool.execute(cmd_args).output
        if cmd_name in ("cam", "camera"):
            screen_tool = self.tools.get("screen")
            if screen_tool:
                return screen_tool.execute(cmd_args).output

        # Look up tool
        tool = self.tools.get(cmd_name)
        if tool is None:
            return f"I'm afraid I don't recognise that command, {self.config.user_title}: /{cmd_name}. Type /help for available commands."

        result: ToolResult = tool.execute(cmd_args)
        if result.success:
            return result.output
        else:
            return f"⚠ {result.error or f'I encountered a difficulty executing that, {self.config.user_title}.'}"

    def _toggle_voice(self, args: str) -> str:
        subcmd = args.strip().lower()
        if subcmd == "on":
            self.config._data.setdefault("voice", {})["enabled"] = True
            self.enable_voice()
            if self.voice:
                self.audio.play_effect("notify")
                return f"Voice systems online, {self.config.user_title}."
            return f"I'm afraid voice synthesis is unavailable on this platform, {self.config.user_title}."
        elif subcmd == "off":
            if self.voice:
                self.voice.stop()
            self.voice = None
            return f"Voice systems offline, {self.config.user_title}. I shall communicate solely via text."
        elif subcmd == "test":
            if not self.voice:
                self.enable_voice()
            if self.voice:
                self.voice.speak(f"Audio diagnostic test nominal, {self.config.user_title}. Vocal synthesis is fully operational.")
                return f"Transmitting vocal test, {self.config.user_title}."
            return f"Voice synthesis is unavailable on this system, {self.config.user_title}."
        else:
            status = "online" if self.voice else "offline"
            return f"Voice systems are currently {status}, {self.config.user_title}. You may toggle them with /voice on, /voice off, or /voice test."

    # ── Cleanup ─────────────────────────────────────────────

    def shutdown(self):
        """Save session and clean up."""
        messages = self.conversation.get_messages()
        if len(messages) > 1:  # More than just the system prompt
            self.long_term.save_session(messages)
        if self.voice:
            self.voice.stop()
        if self.audio.has_clip("shutdown"):
            self.audio.play_clip("shutdown", async_play=False)
        self.audio.stop_all()

