"""
Configuration loader for J.A.R.V.I.S.
Loads settings from YAML and provides typed access.
"""

import os
import yaml
from pathlib import Path
from typing import Any


# Default config path relative to the jarvis package
_PACKAGE_DIR = Path(__file__).resolve().parent.parent
_DEFAULT_CONFIG = _PACKAGE_DIR / "config" / "settings.yaml"
_USER_CONFIG = Path.home() / ".jarvis" / "settings.yaml"


class Config:
    """Hierarchical configuration: user overrides > defaults."""

    def __init__(self, config_path: str | Path | None = None):
        self._data: dict[str, Any] = {}
        self._load_defaults()
        if config_path:
            self._merge(self._read_yaml(Path(config_path)))
        elif _USER_CONFIG.exists():
            self._merge(self._read_yaml(_USER_CONFIG))

    # --- public accessors ---

    def get(self, dotpath: str, default: Any = None) -> Any:
        """Access nested config with dot notation: 'model.name' -> config['model']['name']"""
        keys = dotpath.split(".")
        node = self._data
        for k in keys:
            if isinstance(node, dict) and k in node:
                node = node[k]
            else:
                return default
        return node

    @property
    def model_name(self) -> str:
        return self.get("model.name", "llama3.2")

    @property
    def model_fallback(self) -> str:
        return self.get("model.fallback", "deepseek-r1:8b")

    @property
    def ollama_host(self) -> str:
        return self.get("model.host", "http://localhost:11434")

    @property
    def temperature(self) -> float:
        return float(self.get("model.temperature", 0.7))

    @property
    def top_p(self) -> float:
        return float(self.get("model.top_p", 0.9))

    @property
    def max_tokens(self) -> int:
        return int(self.get("model.max_tokens", -1))

    @property
    def context_window(self) -> int:
        return int(self.get("model.context_window", 4096))

    @property
    def persona_name(self) -> str:
        return self.get("persona.name", "J.A.R.V.I.S.")

    @property
    def user_title(self) -> str:
        return self.get("persona.user_title", "Sir")

    @property
    def system_prompt(self) -> str:
        return self.get("persona.system_prompt", "You are a helpful AI assistant.")

    @property
    def context_file(self) -> Path:
        raw = self.get("context.file", "config/context.md")
        path = Path(os.path.expanduser(raw))
        if not path.is_absolute():
            path = _PACKAGE_DIR / path
        return path

    @property
    def memory_dir(self) -> Path:
        raw = self.get("memory.directory", "~/.jarvis/memory")
        return Path(os.path.expanduser(raw))

    @property
    def max_context_turns(self) -> int:
        return int(self.get("memory.max_context_turns", 20))

    @property
    def long_term_memory_enabled(self) -> bool:
        return bool(self.get("memory.long_term_enabled", True))

    @property
    def streaming(self) -> bool:
        return bool(self.get("ui.streaming", True))

    @property
    def accent_color(self) -> str:
        return self.get("ui.accent_color", "cyan")

    @property
    def voice_enabled(self) -> bool:
        return bool(self.get("voice.enabled", False))

    @property
    def tts_engine(self) -> str:
        return self.get("voice.tts_engine", "voicebox")

    @property
    def tts_voice(self) -> str:
        return self.get("voice.tts_voice", "Daniel")

    @property
    def tts_rate(self) -> int:
        return int(self.get("voice.tts_rate", 195))

    @property
    def voicebox_url(self) -> str:
        return str(self.get("voice.voicebox_url", "http://127.0.0.1:17493"))

    @property
    def voicebox_voice(self) -> str:
        return str(self.get("voice.voicebox_voice", "kokoro:bm_george"))

    @property
    def voicebox_model(self) -> str:
        return str(self.get("voice.voicebox_model", "tts-1"))

    @property
    def voicebox_speed(self) -> float:
        return float(self.get("voice.voicebox_speed", 1.08))

    @property
    def voicebox_instructions(self) -> str:
        return str(self.get("voice.voicebox_instructions", ""))

    # --- internals ---

    def _load_defaults(self):
        if _DEFAULT_CONFIG.exists():
            self._data = self._read_yaml(_DEFAULT_CONFIG)

    @staticmethod
    def _read_yaml(path: Path) -> dict:
        with open(path, "r") as f:
            return yaml.safe_load(f) or {}

    def _merge(self, overrides: dict, base: dict | None = None):
        if base is None:
            base = self._data
        for key, value in overrides.items():
            if isinstance(value, dict) and isinstance(base.get(key), dict):
                self._merge(value, base[key])
            else:
                base[key] = value

    def __repr__(self):
        return f"Config(model={self.model_name!r}, persona={self.persona_name!r})"
