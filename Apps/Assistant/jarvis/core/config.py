"""
Configuration loader for J.A.R.V.I.S.
Loads settings from YAML and provides typed access while honoring
env-aware Jarvis home isolation (JARVIS_HOME / OPENJARVIS_HOME / XDG_DATA_HOME).
"""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

import yaml

from .paths import get_config_dir, get_config_path

# Default config path relative to the jarvis package
_PACKAGE_DIR = Path(__file__).resolve().parent.parent
_DEFAULT_CONFIG = _PACKAGE_DIR / "config" / "settings.yaml"
_USER_CONFIG = Path.home() / ".jarvis" / "settings.yaml"


class Config:
    """Hierarchical configuration: user overrides > defaults."""

    def __init__(self, config_path: str | Path | None = None):
        self._data: dict[str, Any] = {}
        self._load_defaults()
        user_cfg = get_config_path()
        if config_path:
            self._merge(self._read_yaml(Path(config_path)))
        elif user_cfg.exists():
            self._merge(self._read_yaml(user_cfg))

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
    def bundled_context_file(self) -> Path:
        return _PACKAGE_DIR / "config" / "context.md"

    @property
    def user_context_file(self) -> Path:
        return get_config_dir() / "context.md"

    @property
    def context_file(self) -> Path:
        raw = self.get("context.file", "config/context.md")
        if raw == "config/context.md":
            user_ctx = self.user_context_file
            if user_ctx.exists():
                return user_ctx
            return self.bundled_context_file
        path = Path(os.path.expanduser(raw))
        if not path.is_absolute():
            path = _PACKAGE_DIR / path
        return path

    @property
    def memory_dir(self) -> Path:
        raw = self.get("memory.directory", "~/.jarvis/memory")
        if not raw or raw == "~/.jarvis/memory":
            return get_config_dir() / "memory"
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

    # --- provider / security / agent / skills / scheduler ---

    @property
    def active_provider(self) -> str:
        return str(self.get("provider.active", "ollama"))

    @property
    def provider_fallback(self) -> str:
        return str(self.get("provider.fallback", "ollama"))

    @property
    def cloud_keys_file(self) -> Path:
        raw = str(self.get("provider.keys_file", "cloud-keys.env"))
        path = Path(os.path.expanduser(raw))
        if not path.is_absolute():
            path = get_config_dir() / path
        return path

    @property
    def omniroute_url(self) -> str:
        return str(self.get("provider.omniroute_url", "http://127.0.0.1:20128"))

    @property
    def omniroute_model(self) -> str:
        return str(self.get("provider.omniroute_model", "ultron-free"))

    @property
    def security_settings(self) -> dict[str, Any]:
        return dict(self.get("security", {}) or {})

    @property
    def agent_enabled(self) -> bool:
        return bool(self.get("agent.enabled", False))

    @property
    def agent_max_steps(self) -> int:
        return int(self.get("agent.max_steps", 8))

    @property
    def lite_mode(self) -> bool:
        return bool(self.get("agent.lite_mode", False))

    @property
    def briefing_auto_daily(self) -> bool:
        return bool(self.get("briefing.auto_daily", False))

    @property
    def skills_directories(self) -> list[Path]:
        raw_list = self.get("skills.directories", ["skills/builtin", "~/.jarvis/skills"])
        dirs: list[Path] = []
        for entry in raw_list or []:
            s = str(entry)
            if s.startswith("~/.jarvis/"):
                dirs.append(get_config_dir() / s[len("~/.jarvis/"):])
            elif s == "~/.jarvis":
                dirs.append(get_config_dir())
            else:
                p = Path(os.path.expanduser(s))
                if not p.is_absolute():
                    p = _PACKAGE_DIR / p
                dirs.append(p)
        return dirs

    @property
    def scheduler_poll_interval(self) -> int:
        return int(self.get("scheduler.poll_interval_seconds", 30))

    # --- internals ---

    def _load_defaults(self):
        if _DEFAULT_CONFIG.exists():
            self._data = self._read_yaml(_DEFAULT_CONFIG)

    @staticmethod
    def _read_yaml(path: Path) -> dict:
        with open(path, "r", encoding="utf-8") as f:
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
