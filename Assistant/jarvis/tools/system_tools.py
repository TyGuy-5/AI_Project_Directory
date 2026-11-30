"""
Built-in system tools for J.A.R.V.I.S.
"""

import os
import platform
import subprocess
import shlex
from datetime import datetime

from .base import Tool, ToolResult


class ShellTool(Tool):
    """Execute a shell command and return the output."""

    name = "shell"
    description = "Run a shell command (use with caution)"
    usage = "/shell <command>"

    # Commands that are never allowed
    _BLOCKED = {"rm -rf /", "mkfs", "dd if=", ":(){:|:&};:"}

    def execute(self, args: str) -> ToolResult:
        if not args.strip():
            return ToolResult(False, "", "No command provided.")

        # Basic safety check
        for blocked in self._BLOCKED:
            if blocked in args:
                return ToolResult(False, "", f"Blocked dangerous command: {blocked}")

        try:
            result = subprocess.run(
                args,
                shell=True,
                capture_output=True,
                text=True,
                timeout=30,
                cwd=os.path.expanduser("~"),
            )
            output = result.stdout.strip()
            if result.returncode != 0 and result.stderr:
                output += f"\n[stderr] {result.stderr.strip()}"
            return ToolResult(
                success=result.returncode == 0,
                output=output or "(no output)",
                error=result.stderr.strip() if result.returncode != 0 else None,
            )
        except subprocess.TimeoutExpired:
            return ToolResult(False, "", "Command timed out after 30 seconds.")
        except Exception as e:
            return ToolResult(False, "", str(e))


class SystemInfoTool(Tool):
    """Show system information."""

    name = "sysinfo"
    description = "Display system information"

    def execute(self, args: str) -> ToolResult:
        info_lines = [
            f"OS:        {platform.system()} {platform.release()}",
            f"Machine:   {platform.machine()}",
            f"Hostname:  {platform.node()}",
            f"Python:    {platform.python_version()}",
            f"User:      {os.getenv('USER', 'unknown')}",
            f"Home:      {os.path.expanduser('~')}",
            f"Time:      {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}",
        ]
        return ToolResult(True, "\n".join(info_lines))


class CalculatorTool(Tool):
    """Evaluate a mathematical expression."""

    name = "calc"
    description = "Evaluate a math expression (e.g., /calc 2**10 + 3.14)"
    usage = "/calc <expression>"

    # Whitelist of allowed names in eval
    _SAFE_NAMES = {
        "abs": abs, "round": round, "min": min, "max": max,
        "pow": pow, "sum": sum, "len": len,
        "int": int, "float": float,
    }

    def execute(self, args: str) -> ToolResult:
        if not args.strip():
            return ToolResult(False, "", "No expression provided.")
        try:
            # Import math functions into the safe namespace
            import math
            safe_ns = {k: getattr(math, k) for k in dir(math) if not k.startswith("_")}
            safe_ns.update(self._SAFE_NAMES)
            safe_ns["__builtins__"] = {}  # block builtins
            result = eval(args.strip(), safe_ns)
            return ToolResult(True, str(result))
        except Exception as e:
            return ToolResult(False, "", f"Calculation error: {e}")


class DateTimeTool(Tool):
    """Show the current date and time."""

    name = "time"
    description = "Show the current date and time"

    def execute(self, args: str) -> ToolResult:
        now = datetime.now()
        return ToolResult(True, now.strftime("%A, %B %d, %Y — %I:%M:%S %p"))


class ContextTool(Tool):
    """Inspect, reload, or append to the global running context dossier."""

    name = "context"
    description = "Inspect, reload, or append to global running context (/context [reload | add <entry>])"
    usage = "/context [reload | add <entry>]"

    def __init__(self, engine_ref):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        subcmd = args.strip()
        engine = self._engine_ref() if callable(self._engine_ref) else self._engine_ref
        context_file = engine.config.context_file

        if not subcmd:
            if not context_file.exists():
                return ToolResult(True, f"Running context file does not exist yet at: {context_file}")
            content = context_file.read_text(errors="replace").strip()
            return ToolResult(True, f"── Running Context Dossier ({context_file.name}) ──\n{content}")

        if subcmd.lower() == "reload":
            engine.reload_context()
            return ToolResult(True, f"Running context successfully reloaded from {context_file.name}. Active prompt updated.")

        if subcmd.lower().startswith("add "):
            new_entry = subcmd[4:].strip()
            if not new_entry:
                return ToolResult(False, "", "Please provide information to append.")

            context_file.parent.mkdir(parents=True, exist_ok=True)
            with open(context_file, "a") as f:
                f.write(f"\n- {new_entry}")
            engine.reload_context()
            return ToolResult(True, f"Appended to {context_file.name} and refreshed active systems:\n- {new_entry}")

        return ToolResult(False, "", f"Unrecognised option '{subcmd}'. Usage: /context, /context reload, or /context add <info>")


class DiagnosticsTool(Tool):
    """Execute comprehensive subsystem diagnostics across compute, Ollama, and storage."""

    name = "diagnostics"
    description = "Run full system diagnostics across host, Ollama, memory, and persona"
    usage = "/diagnostics"

    def __init__(self, config_ref=None):
        self._config_ref = config_ref

    def execute(self, args: str) -> ToolResult:
        from ..core.diagnostics import SystemDiagnostics
        config = self._config_ref() if callable(self._config_ref) else self._config_ref
        diag = SystemDiagnostics(config)
        report = diag.run_all()
        formatted = diag.format_terminal_report(report)
        return ToolResult(True, formatted)


class AudioTool(Tool):
    """Manage audio playback, sound clips, and voice directories."""

    name = "audio"
    description = "Manage sound clips, chimes, and voice files (/audio [list | play <clip> | dir])"
    usage = "/audio [list | play <clip> | dir]"

    def __init__(self, audio_manager_ref=None):
        self._audio_ref = audio_manager_ref

    def execute(self, args: str) -> ToolResult:
        from ..voice.audio_manager import AudioManager, AUDIO_ROOT, CLIPS_DIR
        audio = self._audio_ref() if callable(self._audio_ref) else self._audio_ref
        if not audio:
            audio = AudioManager()

        subcmd = args.strip()
        if not subcmd or subcmd == "list":
            catalog = audio.list_audio()
            lines = [f"── J.A.R.V.I.S. Audio Repository: {AUDIO_ROOT} ──"]
            lines.append("\n📁 Custom Voice Clips (audio/clips/):")
            if catalog["clips"]:
                for c in catalog["clips"]:
                    lines.append(f"   • {c}")
            else:
                lines.append("   (Empty. Drop .wav or .mp3 voice lines here)")

            lines.append("\n🔊 System Sound Effects (audio/effects/):")
            for e in catalog["effects"]:
                lines.append(f"   • {e}")

            lines.append("\n🎙️ Voice Cloning References (audio/reference/):")
            if catalog["reference"]:
                for r in catalog["reference"]:
                    lines.append(f"   • {r}")
            else:
                lines.append("   (Empty. Drop reference voice .wav samples here)")

            lines.append(f"\n💡 Audition any sound with: /audio play <name>")
            lines.append(f"💡 Reveal audio folder with: /audio dir")
            return ToolResult(True, "\n".join(lines))

        if subcmd.startswith("play "):
            clip_name = subcmd[5:].strip()
            if audio.play_effect(clip_name) or audio.play_clip(clip_name):
                return ToolResult(True, f"Auditioning sound: {clip_name}")
            return ToolResult(False, "", f"Audio file '{clip_name}' not found in clips/ or effects/.")

        if subcmd in ("dir", "open", "path"):
            return ToolResult(
                True,
                f"Audio repository location:\n"
                f"  Base:  {AUDIO_ROOT}\n"
                f"  Clips: {CLIPS_DIR}\n\n"
                f"Drop any .wav or .mp3 voice clips into the 'clips' directory."
            )

        return ToolResult(False, "", f"Unrecognised option '{subcmd}'. Usage: /audio, /audio play <name>, /audio dir")



