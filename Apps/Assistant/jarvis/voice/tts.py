"""
Text-to-Speech module for J.A.R.V.I.S.
Supports Voicebox (OpenAI-compatible local server), macOS 'say' command, and pyttsx3.
"""

import json
import os
import platform
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request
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

    def __init__(self, voice: str = "Daniel", rate: int = 195):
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


class VoiceboxEngine:
    """
    Zero-dependency client for Voicebox (https://github.com/jamiepine/voicebox).
    Uses the OpenAI-compatible POST /v1/audio/speech endpoint on http://127.0.0.1:17493
    and plays audio asynchronously via afplay on macOS.
    """

    def __init__(
        self,
        base_url: str = "http://127.0.0.1:17493",
        voice: str = "kokoro:bm_george",
        model: str = "tts-1",
        speed: float = 1.08,
        instructions: str = "",
        api_key: str = "voicebox",
        fallback: TTSEngine | None = None,
    ):
        self.base_url = base_url.strip().rstrip("/")
        if self.base_url and not self.base_url.startswith(("http://", "https://")):
            self.base_url = f"http://{self.base_url}"
        self.voice = voice.strip() or "kokoro:bm_george"
        self.model = model.strip() or "tts-1"
        self.speed = max(0.25, min(4.0, float(speed)))
        self.instructions = instructions.strip()
        self.api_key = api_key
        self.fallback = fallback
        self._process: subprocess.Popen | None = None
        self._temp_file: str | None = None
        self._generation = 0
        self._lock = threading.Lock()
        self._offline_until = 0.0

    def is_available(self) -> bool:
        return bool(self.base_url)

    def _health_ok(self) -> bool:
        if time.monotonic() < self._offline_until:
            return False
        try:
            req = urllib.request.Request(f"{self.base_url}/health", method="GET")
            with urllib.request.urlopen(req, timeout=0.6) as resp:
                return 200 <= resp.status < 300
        except Exception:
            self._offline_until = time.monotonic() + 15.0
            return False

    def synthesize_wav(self, text: str, timeout: float = 15.0) -> bytes:
        payload: dict = {
            "model": self.model,
            "voice": self.voice,
            "input": text,
            "response_format": "wav",
            "speed": self.speed,
        }
        if self.instructions:
            payload["instructions"] = self.instructions
        body = json.dumps(payload).encode("utf-8")
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["Authorization"] = f"Bearer {self.api_key}"
        req = urllib.request.Request(
            f"{self.base_url}/v1/audio/speech",
            data=body,
            headers=headers,
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if not (200 <= resp.status < 300):
                raise RuntimeError(f"Voicebox HTTP {resp.status}")
            return resp.read()

    def _cleanup_temp(self):
        if self._temp_file and os.path.exists(self._temp_file):
            try:
                os.unlink(self._temp_file)
            except OSError:
                pass
        self._temp_file = None

    def speak(self, text: str) -> None:
        self.stop()
        with self._lock:
            self._generation += 1
            gen = self._generation

        def _worker():
            if not self._health_ok():
                if self.fallback:
                    with self._lock:
                        if gen == self._generation:
                            self.fallback.speak(text)
                return

            try:
                wav_bytes = self.synthesize_wav(text)
            except Exception:
                self._offline_until = time.monotonic() + 15.0
                if self.fallback:
                    with self._lock:
                        if gen == self._generation:
                            self.fallback.speak(text)
                return

            with self._lock:
                if gen != self._generation:
                    return
                tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False)
                try:
                    tmp.write(wav_bytes)
                    tmp_path = tmp.name
                finally:
                    tmp.close()
                self._temp_file = tmp_path

            try:
                if platform.system() == "Darwin":
                    proc = subprocess.Popen(
                        ["afplay", tmp_path],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                    with self._lock:
                        if gen != self._generation:
                            proc.terminate()
                            self._cleanup_temp()
                            return
                        self._process = proc
                    proc.wait()
                elif self.fallback:
                    self.fallback.speak(text)
            finally:
                with self._lock:
                    if self._temp_file == tmp_path:
                        self._cleanup_temp()
                        self._process = None

        threading.Thread(target=_worker, daemon=True).start()

    def stop(self):
        with self._lock:
            self._generation += 1
            if self._process and self._process.poll() is None:
                self._process.terminate()
                self._process = None
            self._cleanup_temp()
        if self.fallback and hasattr(self.fallback, "stop"):
            self.fallback.stop()


class Pyttsx3Engine:
    """Cross-platform TTS using pyttsx3 (if installed)."""

    def __init__(self, rate: int = 195):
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
    Selects Voicebox (with automatic local fallback), macOS 'say', or pyttsx3.
    """

    def __init__(
        self,
        engine_name: str = "voicebox",
        voice: str = "Daniel",
        rate: int = 195,
        voicebox_url: str = "http://127.0.0.1:17493",
        voicebox_voice: str = "kokoro:bm_george",
        voicebox_model: str = "tts-1",
        voicebox_speed: float = 1.08,
        voicebox_instructions: str = "",
    ):
        self.enabled = False
        self._engine: TTSEngine | None = None

        fallback: TTSEngine | None = None
        say_eng = MacSayEngine(voice=voice, rate=rate)
        if say_eng.is_available():
            fallback = say_eng
        else:
            py_eng = Pyttsx3Engine(rate=rate or 195)
            if py_eng.is_available():
                fallback = py_eng

        choice = (engine_name or "voicebox").lower()
        if choice in ("voicebox", "auto"):
            vb = VoiceboxEngine(
                base_url=voicebox_url,
                voice=voicebox_voice,
                model=voicebox_model,
                speed=voicebox_speed,
                instructions=voicebox_instructions,
                fallback=fallback,
            )
            if vb.is_available():
                self._engine = vb
                self.enabled = True
            elif fallback is not None:
                self._engine = fallback
                self.enabled = True
        elif choice == "say":
            if say_eng.is_available():
                self._engine = say_eng
                self.enabled = True
        elif choice == "pyttsx3":
            eng = Pyttsx3Engine(rate=rate or 195)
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
