"""
J.A.R.V.I.S. Audio & Voice Manager
Coordinates audio playback (via macOS afplay), sound effects,
pre-recorded voice clips, and audio file cataloguing.
"""

import math
import os
import platform
import shutil
import struct
import subprocess
import wave
from pathlib import Path
from typing import Any

AUDIO_ROOT = Path(__file__).resolve().parent / "audio"
CLIPS_DIR = AUDIO_ROOT / "clips"
EFFECTS_DIR = AUDIO_ROOT / "effects"
REFERENCE_DIR = AUDIO_ROOT / "reference"
GENERATED_DIR = AUDIO_ROOT / "generated"


class AudioManager:
    """Manages audio playback, custom sound clips, and synthetic HUD effects."""

    def __init__(self):
        self._ensure_directories()
        self._generate_default_effects()
        self._active_processes: list[subprocess.Popen] = []

    def _ensure_directories(self):
        """Create necessary audio storage folders."""
        for d in (AUDIO_ROOT, CLIPS_DIR, EFFECTS_DIR, REFERENCE_DIR, GENERATED_DIR):
            d.mkdir(parents=True, exist_ok=True)

    # ── Playback ─────────────────────────────────────────────

    def play(self, file_path: str | Path, async_play: bool = True) -> bool:
        """
        Play an audio file using macOS native afplay.
        Returns True if playback was initiated, False otherwise.
        """
        path = Path(file_path)
        if not path.is_file():
            return False

        if platform.system() != "Darwin" or not shutil.which("afplay"):
            return False

        try:
            self._cleanup_processes()
            proc = subprocess.Popen(
                ["afplay", str(path)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            if async_play:
                self._active_processes.append(proc)
            else:
                proc.wait()
            return True
        except Exception:
            return False

    def play_effect(self, effect_name: str, async_play: bool = True) -> bool:
        """
        Play a named sound effect from effects/ (e.g. 'boot', 'notify', 'pulse').
        """
        name = effect_name.lower()
        if not name.endswith(".wav"):
            name += ".wav"

        effect_path = EFFECTS_DIR / name
        if effect_path.exists():
            return self.play(effect_path, async_play=async_play)
        return False

    def play_clip(self, clip_name: str, async_play: bool = True) -> bool:
        """
        Play a custom voice clip from clips/.
        Matches filename with or without extension.
        """
        # Exact match
        target = CLIPS_DIR / clip_name
        if target.is_file():
            return self.play(target, async_play=async_play)

        # Match stem with common audio extensions
        for ext in (".wav", ".mp3", ".m4a", ".aiff", ".aac"):
            candidate = CLIPS_DIR / f"{clip_name}{ext}"
            if candidate.is_file():
                return self.play(candidate, async_play=async_play)

        return False

    def has_clip(self, clip_name: str) -> bool:
        """Check if a named clip exists in clips/."""
        for ext in ("", ".wav", ".mp3", ".m4a", ".aiff", ".aac"):
            candidate = CLIPS_DIR / f"{clip_name}{ext}"
            if candidate.is_file():
                return True
        return False

    def stop_all(self):
        """Terminate all active audio playback."""
        for p in self._active_processes:
            if p.poll() is None:
                p.terminate()
        self._active_processes.clear()

    def _cleanup_processes(self):
        """Remove finished processes from active list."""
        self._active_processes = [p for p in self._active_processes if p.poll() is None]

    # ── TTS Audio Export ─────────────────────────────────────

    def export_tts_audio(self, text: str, output_name: str, voice: str = "Daniel") -> Path | None:
        """
        Synthesize text directly to an audio file (.aiff or .wav) in generated/.
        """
        clean_text = text.replace("**", "").replace("__", "").replace("`", "")
        if not output_name.endswith((".aiff", ".wav")):
            output_name += ".aiff"

        output_path = GENERATED_DIR / output_name
        if platform.system() == "Darwin" and shutil.which("say"):
            try:
                subprocess.run(
                    ["say", "-v", voice, "-o", str(output_path), clean_text],
                    check=True,
                    capture_output=True,
                )
                return output_path
            except Exception:
                return None
        return None

    # ── Cataloguing ──────────────────────────────────────────

    def list_audio(self) -> dict[str, list[str]]:
        """List all available audio files by category."""
        return {
            "clips": sorted([f.name for f in CLIPS_DIR.iterdir() if f.is_file() and not f.name.startswith(".")]),
            "effects": sorted([f.name for f in EFFECTS_DIR.iterdir() if f.is_file() and not f.name.startswith(".")]),
            "reference": sorted([f.name for f in REFERENCE_DIR.iterdir() if f.is_file() and not f.name.startswith(".")]),
            "generated": sorted([f.name for f in GENERATED_DIR.iterdir() if f.is_file() and not f.name.startswith(".")]),
        }

    # ── Default Synthesized HUD Sound Effects ────────────────

    def _generate_default_effects(self):
        """
        Generate lightweight, futuristic HUD audio cues if they don't exist.
        Uses pure Python sine wave synthesis (no external audio libraries required).
        """
        boot_path = EFFECTS_DIR / "boot.wav"
        if not boot_path.exists():
            # Futuristic dual-tone boot chime (520Hz rising to 780Hz)
            self._generate_sine_wav(
                boot_path,
                frequencies=[523.25, 659.25, 783.99],  # C5, E5, G5 triad
                durations=[0.12, 0.12, 0.28],
                sample_rate=44100,
                volume=0.35,
            )

        notify_path = EFFECTS_DIR / "notify.wav"
        if not notify_path.exists():
            # Subtle high-frequency acknowledge beep (880Hz to 1046Hz)
            self._generate_sine_wav(
                notify_path,
                frequencies=[880.0, 1046.5],
                durations=[0.08, 0.16],
                sample_rate=44100,
                volume=0.25,
            )

        pulse_path = EFFECTS_DIR / "pulse.wav"
        if not pulse_path.exists():
            # Soft telemetry pulse (440Hz)
            self._generate_sine_wav(
                pulse_path,
                frequencies=[440.0],
                durations=[0.12],
                sample_rate=44100,
                volume=0.20,
            )

    @staticmethod
    def _generate_sine_wav(
        output_path: Path,
        frequencies: list[float],
        durations: list[float],
        sample_rate: int = 44100,
        volume: float = 0.3,
    ):
        """Generate a harmonic WAV file with smooth exponential fade-out."""
        try:
            samples = []
            for freq, dur in zip(frequencies, durations):
                num_samples = int(sample_rate * dur)
                for i in range(num_samples):
                    t = float(i) / sample_rate
                    # Exponential envelope to avoid clicks
                    envelope = math.exp(-3.5 * (float(i) / num_samples))
                    val = math.sin(2.0 * math.pi * freq * t) * envelope * volume
                    sample_int = int(val * 32767.0)
                    samples.append(sample_int)

            with wave.open(str(output_path), "wb") as wf:
                wf.setnchannels(1)  # Mono
                wf.setsampwidth(2)  # 16-bit
                wf.setframerate(sample_rate)
                packed = struct.pack(f"<{len(samples)}h", *samples)
                wf.writeframes(packed)
        except Exception:
            pass
