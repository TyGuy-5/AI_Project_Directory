"""Unit tests for jarvis.core.diagnostics."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

import httpx

from jarvis.core.config import Config
from jarvis.core.diagnostics import SystemDiagnostics


def _clean_env(extra: dict[str, str] | None = None) -> dict[str, str]:
    env = {
        k: v
        for k, v in os.environ.items()
        if k not in ("JARVIS_HOME", "OPENJARVIS_HOME", "XDG_DATA_HOME")
    }
    if extra:
        env.update(extra)
    return env


class TestSystemDiagnostics(unittest.TestCase):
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
        self.cfg = Config()

    def tearDown(self) -> None:
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_offline_non_strict_warns_vs_strict_fails(self) -> None:
        diag = SystemDiagnostics(self.cfg)

        with (
            patch("jarvis.core.diagnostics.httpx.get", side_effect=httpx.ConnectError("offline")),
            patch("jarvis.core.diagnostics.shutil.disk_usage", return_value=(500 * 1024**3, 100 * 1024**3, 400 * 1024**3)),
            patch.object(diag, "_check_say", return_value=(True, "macOS 'say' online | Voice: Daniel (Installed)")),
        ):
            non_strict = diag.run_all(strict=False)
            strict = diag.run_all(strict=True)

        non_strict_map = {r.name: r.status for r in non_strict["results"]}
        strict_map = {r.name: r.status for r in strict["results"]}

        self.assertEqual(non_strict_map["Ollama Core Daemon"], "WARN")
        self.assertEqual(non_strict_map["Model Allocation"], "WARN")
        self.assertEqual(non_strict["fail_count"], 0)
        self.assertEqual(non_strict["overall_status"], "NOMINAL")

        self.assertEqual(strict_map["Ollama Core Daemon"], "FAIL")
        self.assertEqual(strict_map["Model Allocation"], "FAIL")
        self.assertGreaterEqual(strict["fail_count"], 2)
        self.assertEqual(strict["overall_status"], "DEGRADED")

    def test_online_ollama_passes(self) -> None:
        diag = SystemDiagnostics(self.cfg)
        tags_resp = MagicMock(status_code=200)
        tags_resp.json.return_value = {"models": [{"name": "llama3.2:latest"}]}

        def _fake_get(url: str, timeout: float = 3.0):
            if url.endswith("/api/tags"):
                return tags_resp
            raise httpx.ConnectError("voicebox offline")

        with (
            patch("jarvis.core.diagnostics.httpx.get", side_effect=_fake_get),
            patch("jarvis.core.diagnostics.shutil.disk_usage", return_value=(500 * 1024**3, 100 * 1024**3, 400 * 1024**3)),
            patch.object(diag, "_check_say", return_value=(True, "macOS 'say' online | Voice: Daniel (Installed)")),
        ):
            report = diag.run_all(strict=True)

        self.assertEqual(report["fail_count"], 0)
        self.assertEqual(report["warn_count"], 0)
        self.assertEqual(report["overall_status"], "OPTIMAL")

    def test_voicebox_check_without_spurious_warning(self) -> None:
        diag = SystemDiagnostics(self.cfg)

        # Case 1: Voicebox offline, macOS 'say' fallback available -> PASS (no spurious WARN)
        with (
            patch("jarvis.core.diagnostics.httpx.get", side_effect=httpx.ConnectError("offline")),
            patch.object(diag, "_check_say", return_value=(True, "macOS 'say' online | Voice: Daniel (Installed)")),
        ):
            res_fallback = diag.check_voice_subsystem()
        self.assertEqual(res_fallback.status, "PASS")
        self.assertIn("fallback active", res_fallback.detail)

        # Case 2: Voicebox online -> PASS
        vb_resp = MagicMock(status_code=200)
        with patch("jarvis.core.diagnostics.httpx.get", return_value=vb_resp):
            res_online = diag.check_voice_subsystem()
        self.assertEqual(res_online.status, "PASS")
        self.assertIn("Voicebox online", res_online.detail)

        # Case 3: Voicebox offline and no local fallback -> WARN
        with (
            patch("jarvis.core.diagnostics.httpx.get", side_effect=httpx.ConnectError("offline")),
            patch.object(diag, "_check_say", return_value=(False, "")),
            patch.object(diag, "_check_pyttsx3", return_value=False),
        ):
            res_none = diag.check_voice_subsystem()
        self.assertEqual(res_none.status, "WARN")


if __name__ == "__main__":
    unittest.main()
