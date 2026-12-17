"""
Text-to-Speech module for J.A.R.V.I.S.
Supports macOS 'say' command (default) and pyttsx3 (cross-platform).
"""

import subprocess
import sys
import platform
from typing import Protocol


class TTSEngine(Protocol):
    """Interface for TTS engines."""
    def speak(self, text: str) -> None: ...
    def is_available(self) -> bool: ...


class MacSayEngine:
    """
    macOS built-in 'say' command.
    Runs asynchronously so it doesn't block the main loop.
    """

    def __init__(self, voice: str = "Daniel", rate: int = 0):
        self.voice = voice
        self.rate = rate
        self._process: subprocess.Popen | None = None

    def speak(self, text: str) -> None:
        # Kill any ongoing speech
        self.stop()
        cmd = ["say", "-v", self.voice]
        if self.rate > 0:
            cmd.extend(["-r", str(self.rate)])
        cmd.append(text)
        try:
            self._process = subprocess.Popen(
                cmd,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except FileNotFoundError:
            pass  # 'say' not available

    def stop(self):
        if self._process and self._process.poll() is None:
            self._process.terminate()
            self._process = None

    def is_available(self) -> bool:
        return platform.system() == "Darwin"


class Pyttsx3Engine:
    """Cross-platform TTS using pyttsx3 (if installed)."""

    def __init__(self, rate: int = 180):
        self.rate = rate
        self._engine = None

    def _init_engine(self):
        if self._engine is None:
            try:
                import pyttsx3
                self._engine = pyttsx3.init()
                self._engine.setProperty("rate", self.rate)
            except ImportError:
                pass

    def speak(self, text: str) -> None:
        self._init_engine()
        if self._engine:
            self._engine.say(text)
            self._engine.runAndWait()

    def is_available(self) -> bool:
        try:
            import pyttsx3
            return True
        except ImportError:
            return False


class VoiceOutput:
    """
    High-level voice interface for J.A.R.V.I.S.
    Selects the appropriate TTS engine based on platform and config.
    """

    def __init__(self, engine_name: str = "say", voice: str = "Daniel", rate: int = 0):
        self.enabled = False
        self._engine: TTSEngine | None = None

        if engine_name == "say":
            eng = MacSayEngine(voice=voice, rate=rate)
            if eng.is_available():
                self._engine = eng
                self.enabled = True
        elif engine_name == "pyttsx3":
            eng = Pyttsx3Engine(rate=rate or 180)
            if eng.is_available():
                self._engine = eng
                self.enabled = True

    def speak(self, text: str):
        """Speak the text aloud if voice is enabled and available."""
        if self.enabled and self._engine:
            # Strip markdown-ish formatting for cleaner speech
            clean = text.replace("**", "").replace("__", "").replace("`", "")
            self._engine.speak(clean)

    def stop(self):
        if hasattr(self._engine, "stop"):
            self._engine.stop()
