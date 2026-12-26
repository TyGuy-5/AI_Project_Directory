"""
Built-in system tools for J.A.R.V.I.S.
"""

from __future__ import annotations

import os
import platform
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

from ..core.paths import get_config_dir
from ..security.safety import is_hard_blocked_shell
from .base import Tool, ToolResult


class ShellTool(Tool):
    """Execute a shell command and return the output."""

    name = "shell"
    description = "Run a shell command (use with caution)"
    usage = "/shell <command>"

    def execute(self, args: str) -> ToolResult:
        cmd = args.strip()
        if not cmd:
            return ToolResult(False, "", "No command provided.")

        blocked_reason = is_hard_blocked_shell(cmd)
        if blocked_reason:
            return ToolResult(False, "", f"Blocked dangerous command: {blocked_reason}")

        home_dir = os.path.expanduser("~")
        cwd = home_dir if os.path.isdir(home_dir) else str(Path.cwd())

        try:
            result = subprocess.run(
                cmd,
                shell=True,
                capture_output=True,
                text=True,
                timeout=30,
                cwd=cwd,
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
            f"JarvisDir: {get_config_dir()}",
            f"Time:      {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}",
        ]
        return ToolResult(True, "\n".join(info_lines))


class CalculatorTool(Tool):
    """Evaluate a mathematical expression."""

    name = "calc"
    description = "Evaluate a math expression (e.g., /calc 2**10 + 3.14)"
    usage = "/calc <expression>"

    _SAFE_NAMES = {
        "abs": abs, "round": round, "min": min, "max": max,
        "pow": pow, "sum": sum, "len": len,
        "int": int, "float": float,
    }

    def execute(self, args: str) -> ToolResult:
        if not args.strip():
            return ToolResult(False, "", "No expression provided.")
        try:
            import math
            safe_ns = {k: getattr(math, k) for k in dir(math) if not k.startswith("_")}
            safe_ns.update(self._SAFE_NAMES)
            safe_ns["__builtins__"] = {}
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
        return ToolResult(True, now.strftime("%A, %B %d, %Y — %I:%M %p"))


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
        user_context = get_config_dir() / "context.md"
        bundled_context = engine.config.bundled_context_file
        active_file = user_context if user_context.exists() else engine.config.context_file

        if not subcmd:
            if not active_file.exists():
                return ToolResult(True, f"Running context file does not exist yet at: {active_file}")
            content = active_file.read_text(encoding="utf-8", errors="replace").strip()
            return ToolResult(True, f"── Running Context Dossier ({active_file.name}) ──\n{content}")

        if subcmd.lower() == "reload":
            engine.reload_context()
            return ToolResult(True, f"Running context successfully reloaded from {active_file.name}. Active prompt updated.")

        if subcmd.lower().startswith("add "):
            new_entry = subcmd[4:].strip()
            if not new_entry:
                return ToolResult(False, "", "Please provide information to append.")

            user_context.parent.mkdir(parents=True, exist_ok=True)
            if not user_context.exists() and bundled_context.exists():
                shutil.copy2(bundled_context, user_context)

            existing = user_context.read_text(encoding="utf-8", errors="replace") if user_context.exists() else ""
            sep = "" if (not existing or existing.endswith("\n")) else "\n"
            user_context.write_text(f"{existing}{sep}- {new_entry}\n", encoding="utf-8")
            engine.reload_context()
            return ToolResult(
                True,
                f"Appended to {user_context} and refreshed active systems:\n- {new_entry}",
            )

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
        from ..voice.audio_manager import AudioManager

        audio = self._audio_ref() if callable(self._audio_ref) else self._audio_ref
        if not audio:
            audio = AudioManager()

        subcmd = args.strip()
        if not subcmd or subcmd == "list":
            catalog = audio.list_audio()
            lines = [f"── J.A.R.V.I.S. Audio Repository: {audio.audio_root} ──"]
            lines.append("\n📁 Custom Voice Clips (clips/):")
            if catalog["clips"]:
                for c in catalog["clips"]:
                    lines.append(f"   • {c}")
            else:
                lines.append("   (Empty. Drop .wav or .mp3 voice lines here)")

            lines.append("\n🔊 System Sound Effects (effects/):")
            for e in catalog["effects"]:
                lines.append(f"   • {e}")

            lines.append("\n🎙️ Voice Cloning References (reference/):")
            if catalog["reference"]:
                for r in catalog["reference"]:
                    lines.append(f"   • {r}")
            else:
                lines.append("   (Empty. Drop reference voice .wav samples here)")

            lines.append("\n💡 Audition any sound with: /audio play <name>")
            lines.append("💡 Reveal audio folder with: /audio dir")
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
                f"  Runtime Base: {audio.audio_root}\n"
                f"  User Clips:   {audio.user_clips_dir}\n"
                f"  Bundled Clips:{audio.bundled_clips_dir}\n\n"
                f"Drop any .wav or .mp3 voice clips into the user clips directory.",
            )

        return ToolResult(False, "", f"Unrecognised option '{subcmd}'. Usage: /audio, /audio play <name>, /audio dir")
