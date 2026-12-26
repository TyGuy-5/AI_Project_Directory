"""Unit tests for jarvis.core.paths and jarvis.core.config."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from jarvis.core.config import Config
from jarvis.core.paths import (
    ConfigurationError,
    _find_source_root,
    get_cache_dir,
    get_config_dir,
    get_config_path,
    get_data_dir,
)


def _clean_env(extra: dict[str, str] | None = None) -> dict[str, str]:
    env = {
        k: v
        for k, v in os.environ.items()
        if k not in ("JARVIS_HOME", "OPENJARVIS_HOME", "XDG_DATA_HOME")
    }
    if extra:
        env.update(extra)
    return env


class TestPaths(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp_root = Path(self._tmp.name).resolve()

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_precedence_jarvis_over_openjarvis_and_xdg(self) -> None:
        jarvis_home = self.tmp_root / "jhome"
        openjarvis_home = self.tmp_root / "ojhome"
        xdg_home = self.tmp_root / "xdg"

        with patch.dict(
            os.environ,
            _clean_env(
                {
                    "JARVIS_HOME": str(jarvis_home),
                    "OPENJARVIS_HOME": str(openjarvis_home),
                    "XDG_DATA_HOME": str(xdg_home),
                }
            ),
            clear=True,
        ):
            self.assertEqual(get_config_dir(), jarvis_home)
            self.assertEqual(get_data_dir(), jarvis_home)
            self.assertEqual(get_cache_dir(), jarvis_home / "cache")
            self.assertEqual(get_config_path(), jarvis_home / "settings.yaml")

    def test_precedence_openjarvis_over_xdg(self) -> None:
        openjarvis_home = self.tmp_root / "ojhome"
        xdg_home = self.tmp_root / "xdg"

        with patch.dict(
            os.environ,
            _clean_env(
                {
                    "OPENJARVIS_HOME": str(openjarvis_home),
                    "XDG_DATA_HOME": str(xdg_home),
                }
            ),
            clear=True,
        ):
            self.assertEqual(get_config_dir(), openjarvis_home)

    def test_precedence_xdg_over_default_home(self) -> None:
        xdg_home = self.tmp_root / "xdg"
        fake_home = self.tmp_root / "userhome"

        with (
            patch.dict(os.environ, _clean_env({"XDG_DATA_HOME": str(xdg_home)}), clear=True),
            patch("pathlib.Path.home", return_value=fake_home),
        ):
            self.assertEqual(get_config_dir(), xdg_home / "jarvis")

    def test_default_falls_back_to_dot_jarvis(self) -> None:
        fake_home = self.tmp_root / "userhome"
        with (
            patch.dict(os.environ, _clean_env(), clear=True),
            patch("pathlib.Path.home", return_value=fake_home),
        ):
            self.assertEqual(get_config_dir(), fake_home / ".jarvis")

    def test_rejects_repo_tree_paths(self) -> None:
        repo_root = _find_source_root()
        self.assertIsNotNone(repo_root)
        assert repo_root is not None

        for candidate in (
            repo_root,
            repo_root / "jarvis",
            repo_root / "jarvis" / "tests" / "tmp_state",
        ):
            with patch.dict(
                os.environ,
                _clean_env({"JARVIS_HOME": str(candidate)}),
                clear=True,
            ):
                with self.assertRaises(ConfigurationError):
                    get_config_dir()

        with patch.dict(
            os.environ,
            _clean_env({"XDG_DATA_HOME": str(repo_root)}),
            clear=True,
        ):
            with self.assertRaises(ConfigurationError):
                get_config_dir()


class TestConfig(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.jarvis_home = (Path(self._tmp.name) / "jarvis_home").resolve()
        self.jarvis_home.mkdir(parents=True, exist_ok=True)
        self._env_patch = patch.dict(
            os.environ,
            _clean_env({"JARVIS_HOME": str(self.jarvis_home)}),
            clear=True,
        )
        self._env_patch.start()

    def tearDown(self) -> None:
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_defaults_and_non_breaking_keys(self) -> None:
        cfg = Config()
        self.assertEqual(cfg.model_name, "llama3.2")
        self.assertEqual(cfg.model_fallback, "deepseek-r1:8b")
        self.assertEqual(cfg.ollama_host, "http://localhost:11434")
        self.assertAlmostEqual(cfg.temperature, 0.7)
        self.assertAlmostEqual(cfg.top_p, 0.9)
        self.assertEqual(cfg.max_tokens, -1)
        self.assertEqual(cfg.context_window, 4096)
        self.assertEqual(cfg.persona_name, "J.A.R.V.I.S.")
        self.assertEqual(cfg.user_title, "Sir")
        self.assertEqual(cfg.memory_dir, self.jarvis_home / "memory")
        self.assertEqual(cfg.max_context_turns, 20)
        self.assertTrue(cfg.long_term_memory_enabled)
        self.assertTrue(cfg.streaming)
        self.assertEqual(cfg.tts_engine, "voicebox")
        self.assertEqual(cfg.active_provider, "ollama")
        self.assertEqual(cfg.provider_fallback, "ollama")
        self.assertEqual(cfg.cloud_keys_file, self.jarvis_home / "cloud-keys.env")
        self.assertEqual(cfg.omniroute_url, "http://127.0.0.1:20128")
        self.assertEqual(cfg.omniroute_model, "ultron-free")
        self.assertFalse(cfg.agent_enabled)
        self.assertEqual(cfg.agent_max_steps, 8)
        self.assertEqual(cfg.scheduler_poll_interval, 30)

        sec = cfg.security_settings
        self.assertTrue(sec["redact_cloud_inputs"])
        self.assertTrue(sec["ssrf_protection"])
        self.assertTrue(sec["injection_scanning"])
        self.assertTrue(sec["require_confirmation"])
        self.assertFalse(sec["confirm_destructive_memory"])
        self.assertEqual(sec["confirmation_ttl_seconds"], 120)
        self.assertTrue(sec["audit_log_enabled"])

        skill_dirs = cfg.skills_directories
        self.assertEqual(len(skill_dirs), 2)
        self.assertEqual(skill_dirs[0].name, "builtin")
        self.assertEqual(skill_dirs[1], self.jarvis_home / "skills")

    def test_user_override_and_context_overlay(self) -> None:
        user_settings = self.jarvis_home / "settings.yaml"
        user_settings.write_text(
            "model:\n  name: qwen2.5:14b\nprovider:\n  active: omniroute\nagent:\n  enabled: true\n",
            encoding="utf-8",
        )
        cfg = Config()
        self.assertEqual(cfg.model_name, "qwen2.5:14b")
        # Non-overridden siblings remain intact via deep merge
        self.assertEqual(cfg.ollama_host, "http://localhost:11434")
        self.assertEqual(cfg.active_provider, "omniroute")
        self.assertTrue(cfg.agent_enabled)

        # Without user context overlay, falls back to bundled context.md
        self.assertEqual(cfg.context_file, cfg.bundled_context_file)

        # With user context overlay, prefers JARVIS_HOME/context.md
        overlay = self.jarvis_home / "context.md"
        overlay.write_text("# Custom Dossier\n", encoding="utf-8")
        self.assertEqual(cfg.context_file, overlay)

    def test_explicit_config_path_overrides_user_config(self) -> None:
        user_settings = self.jarvis_home / "settings.yaml"
        user_settings.write_text("model:\n  name: from-user\n", encoding="utf-8")

        explicit = Path(self._tmp.name) / "explicit.yaml"
        explicit.write_text("model:\n  name: from-explicit\n", encoding="utf-8")

        cfg = Config(config_path=explicit)
        self.assertEqual(cfg.model_name, "from-explicit")


if __name__ == "__main__":
    unittest.main()
