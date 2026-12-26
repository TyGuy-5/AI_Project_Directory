"""
J.A.R.V.I.S. Audio & Voice Manager
Coordinates audio playback (via macOS afplay), sound effects,
pre-recorded voice clips, and audio file cataloguing.

Runtime isolation:
- Bundled `clips/` inside the package are read-only.
- All mutable runtime audio (`effects/`, `generated/`, `reference/`, user `clips/`)
  is written solely under `get_data_dir() / "audio"`.
"""

from __future__ import annotations

import math
import platform
import shutil
import struct
import subprocess
import wave
from pathlib import Path

from ..core.paths import get_data_dir

BUNDLED_AUDIO_ROOT = Path(__file__).resolve().parent / "audio"
BUNDLED_CLIPS_DIR = BUNDLED_AUDIO_ROOT / "clips"


class AudioManager:
    """Manages audio playback, custom sound clips, and synthetic HUD effects."""

    def __init__(self, data_audio_root: Path | None = None):
        self.audio_root = Path(data_audio_root) if data_audio_root else (get_data_dir() / "audio")
        self.bundled_clips_dir = BUNDLED_CLIPS_DIR
        self.user_clips_dir = self.audio_root / "clips"
        self.effects_dir = self.audio_root / "effects"
        self.reference_dir = self.audio_root / "reference"
        self.generated_dir = self.audio_root / "generated"

        self._ensure_directories()
        self._generate_default_effects()
        self._active_processes: list[subprocess.Popen] = []

    def _ensure_directories(self):
        """Create mutable runtime audio storage folders under get_data_dir()."""
        for d in (
            self.audio_root,
            self.user_clips_dir,
            self.effects_dir,
            self.reference_dir,
            self.generated_dir,
        ):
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
        """Play a named sound effect from runtime effects/."""
        name = effect_name.lower()
        if not name.endswith(".wav"):
            name += ".wav"

        effect_path = self.effects_dir / name
        if effect_path.exists():
            return self.play(effect_path, async_play=async_play)
        return False

    def _find_clip(self, clip_name: str) -> Path | None:
        for base in (self.user_clips_dir, self.bundled_clips_dir):
            if not base.exists():
                continue
            target = base / clip_name
            if target.is_file():
                return target
            for ext in (".wav", ".mp3", ".m4a", ".aiff", ".aac"):
                candidate = base / f"{clip_name}{ext}"
                if candidate.is_file():
                    return candidate
        return None

    def play_clip(self, clip_name: str, async_play: bool = True) -> bool:
        """Play a custom voice clip from user clips/ or bundled clips/ (read-only)."""
        path = self._find_clip(clip_name)
        if path is not None:
            return self.play(path, async_play=async_play)
        return False

    def has_clip(self, clip_name: str) -> bool:
        """Check if a named clip exists in user clips/ or bundled clips/."""
        return self._find_clip(clip_name) is not None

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
        """Synthesize text directly to an audio file (.aiff or .wav) in runtime generated/."""
        clean_text = text.replace("**", "").replace("__", "").replace("`", "")
        if not output_name.endswith((".aiff", ".wav")):
            output_name += ".aiff"

        output_path = self.generated_dir / output_name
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
        clips: set[str] = set()
        for base in (self.bundled_clips_dir, self.user_clips_dir):
            if base.exists():
                for f in base.iterdir():
                    if f.is_file() and not f.name.startswith("."):
                        clips.add(f.name)
        return {
            "clips": sorted(clips),
            "effects": sorted([f.name for f in self.effects_dir.iterdir() if f.is_file() and not f.name.startswith(".")]),
            "reference": sorted([f.name for f in self.reference_dir.iterdir() if f.is_file() and not f.name.startswith(".")]),
            "generated": sorted([f.name for f in self.generated_dir.iterdir() if f.is_file() and not f.name.startswith(".")]),
        }

    # ── Default Synthesized HUD Sound Effects ────────────────

    def _generate_default_effects(self):
        """Generate lightweight, futuristic HUD audio cues in runtime effects/."""
        boot_path = self.effects_dir / "boot.wav"
        if not boot_path.exists():
            self._generate_sine_wav(
                boot_path,
                frequencies=[523.25, 659.25, 783.99],
                durations=[0.12, 0.12, 0.28],
                sample_rate=44100,
                volume=0.35,
            )

        notify_path = self.effects_dir / "notify.wav"
        if not notify_path.exists():
            self._generate_sine_wav(
                notify_path,
                frequencies=[880.0, 1046.5],
                durations=[0.08, 0.16],
                sample_rate=44100,
                volume=0.25,
            )

        pulse_path = self.effects_dir / "pulse.wav"
        if not pulse_path.exists():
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
                    envelope = math.exp(-3.5 * (float(i) / num_samples))
                    val = math.sin(2.0 * math.pi * freq * t) * envelope * volume
                    sample_int = int(val * 32767.0)
                    samples.append(sample_int)

            with wave.open(str(output_path), "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(2)
                wf.setframerate(sample_rate)
                packed = struct.pack(f"<{len(samples)}h", *samples)
                wf.writeframes(packed)
        except Exception:
            pass
