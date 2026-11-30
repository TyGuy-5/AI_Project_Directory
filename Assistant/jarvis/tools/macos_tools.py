"""
macOS Desktop, Workspace & System Automation Tools for J.A.R.V.I.S.
Inspired by ethanplusai/jarvis and nixfred/MacOS_Mark-XXXV.
Provides clipboard reading/writing, application launching, system volume control,
and asynchronous desktop timers with native macOS notifications and vocal alerts.
"""

import os
import re
import subprocess
import threading
from typing import Optional

from .base import Tool, ToolResult


class ClipboardTool(Tool):
    """Read from or write to the macOS system clipboard."""

    name = "clip"
    description = "Read or write to the macOS clipboard (e.g., /clip or /clip text to copy)"
    usage = "/clip [text to copy]"

    def execute(self, args: str) -> ToolResult:
        text = args.strip()
        if text:
            # Write to clipboard via pbcopy
            try:
                proc = subprocess.Popen(["pbcopy"], stdin=subprocess.PIPE)
                proc.communicate(text.encode("utf-8"))
                return ToolResult(True, f"Clipboard updated ({len(text)} characters copied), Tyler.")
            except Exception as e:
                return ToolResult(False, "", f"Failed to write to clipboard: {e}")
        else:
            # Read from clipboard via pbpaste
            try:
                res = subprocess.run(["pbpaste"], capture_output=True, text=True, timeout=2)
                content = res.stdout
                if not content.strip():
                    return ToolResult(True, "Clipboard is currently empty.")
                preview = content[:2000]
                truncated = f"\n... [truncated {len(content) - 2000} chars]" if len(content) > 2000 else ""
                return ToolResult(True, f"── macOS Clipboard Contents ──\n{preview}{truncated}")
            except Exception as e:
                return ToolResult(False, "", f"Failed to read clipboard: {e}")


class AppLauncherTool(Tool):
    """Launch or focus applications and open URLs on macOS."""

    name = "open"
    description = "Launch macOS apps or open URLs in browser (e.g., /open Visual Studio Code or /open https://github.com)"
    usage = "/open <application name or URL>"

    def execute(self, args: str) -> ToolResult:
        target = args.strip()
        if not target:
            return ToolResult(False, "", "Usage: /open <app name or URL>")

        try:
            if target.startswith(("http://", "https://")):
                subprocess.run(["open", target], check=True)
                return ToolResult(True, f"Navigating to {target} in default browser, Tyler.")
            else:
                res = subprocess.run(["open", "-a", target], capture_output=True, text=True)
                if res.returncode == 0:
                    return ToolResult(True, f"Application '{target}' launched successfully.")
                # Fallback: open without -a (might be a file or path)
                subprocess.run(["open", target], check=True)
                return ToolResult(True, f"Opened '{target}'.")
        except Exception as e:
            return ToolResult(False, "", f"Could not open '{target}': {e}")


class SystemVolumeTool(Tool):
    """Control macOS system output volume."""

    name = "volume"
    description = "Inspect or set master audio volume (e.g., /volume or /volume 75)"
    usage = "/volume [0-100]"

    def execute(self, args: str) -> ToolResult:
        subcmd = args.strip().lower()

        if not subcmd:
            # Get volume
            cmd = 'output volume of (get volume settings)'
            try:
                res = subprocess.run(["osascript", "-e", cmd], capture_output=True, text=True)
                vol = res.stdout.strip()
                return ToolResult(True, f"Master system volume is set to {vol}%.")
            except Exception as e:
                return ToolResult(False, "", f"Volume check error: {e}")

        # Set volume
        try:
            val = int(subcmd)
            val = max(0, min(100, val))
            cmd = f'set volume output volume {val}'
            subprocess.run(["osascript", "-e", cmd], check=True)
            return ToolResult(True, f"Master system volume calibrated to {val}%, Tyler.")
        except ValueError:
            return ToolResult(False, "", "Please specify volume as an integer from 0 to 100.")
        except Exception as e:
            return ToolResult(False, "", f"Volume adjustment error: {e}")


class TimerTool(Tool):
    """Set asynchronous background timers with audio chime, notification, and vocal alerts."""

    name = "timer"
    description = "Set a background timer with audio chime and vocal alert (e.g., /timer 10m Review PR or /timer 30s Tea)"
    usage = "/timer <duration (e.g., 5m, 30s, 1h)> [label]"

    def __init__(self, voice_getter=None, audio_getter=None):
        self.voice_getter = voice_getter
        self.audio_getter = audio_getter

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(None, 1)
        if not parts:
            return ToolResult(False, "", "Usage: /timer <duration (e.g., 10m, 45s)> [label]")

        duration_str = parts[0].lower()
        label = parts[1].strip() if len(parts) > 1 else "Scheduled Alert"

        seconds = self._parse_duration(duration_str)
        if seconds is None or seconds <= 0:
            return ToolResult(False, "", f"Invalid duration '{duration_str}'. Use formats like 30s, 5m, 1h.")

        # Launch background timer thread
        timer_thread = threading.Thread(
            target=self._run_timer,
            args=(seconds, label),
            daemon=True,
        )
        timer_thread.start()

        return ToolResult(
            True,
            f"Timer initialized: {duration_str.upper()} for '{label}'.\n"
            f"I shall alert you when the interval elapses, Tyler."
        )

    def _parse_duration(self, s: str) -> Optional[int]:
        m = re.match(r"^(\d+)([smh]?)$", s)
        if not m:
            return None
        val, unit = int(m.group(1)), m.group(2)
        if unit == "s" or not unit:
            return val
        elif unit == "m":
            return val * 60
        elif unit == "h":
            return val * 3600
        return None

    def _run_timer(self, seconds: int, label: str):
        import time
        time.sleep(seconds)

        # 1. Play HUD notification sound
        if self.audio_getter:
            audio = self.audio_getter()
            if audio:
                audio.play_effect("notify")

        # 2. Trigger native macOS desktop notification
        try:
            notify_script = f'display notification "{label}" with title "J.A.R.V.I.S. Timer Elapsed" sound name "Glass"'
            subprocess.run(["osascript", "-e", notify_script], check=True)
        except Exception:
            pass

        # 3. Vocal speech alert
        if self.voice_getter:
            voice = self.voice_getter()
            if voice:
                voice.speak(f"Tyler, your timer for {label} has elapsed.")
