"""Unit tests for the J.A.R.V.I.S. God's Eye View integration tool and Web HUD route."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import httpx

import jarvis.web.app as web_app
from jarvis.tools.godseye_tools import (
    DEFAULT_URL,
    GodsEyeTool,
    configured_key_names,
    get_godseye_status,
)


class TestGodsEyeTool(unittest.TestCase):
    def test_status_and_never_exposes_key_values(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            (repo / "package.json").write_text('{"name":"gods-eye-view"}', encoding="utf-8")
            (repo / "node_modules").mkdir()
            secret_val = "demo-" + "secret-value-not-to-leak"
            (repo / ".env").write_text(
                f"CESIUM_ION_TOKEN={secret_val}\n# COMMENTED=abc\nEMPTY_KEY=\n",
                encoding="utf-8",
            )
            keys = configured_key_names(repo)
            self.assertEqual(keys, ["CESIUM_ION_TOKEN"])

            st = get_godseye_status(repo)
            self.assertTrue(st["installed"])
            self.assertTrue(st["dependencies_installed"])
            self.assertEqual(st["configured_keys"], ["CESIUM_ION_TOKEN"])
            self.assertNotIn(secret_val, str(st))

            tool = GodsEyeTool(repo_dir=repo)
            res = tool.execute("status")
            self.assertTrue(res.success)
            self.assertIn("CESIUM_ION_TOKEN", res.output)
            self.assertNotIn(secret_val, res.output)

    def test_url_and_invalid_subcommand(self) -> None:
        tool = GodsEyeTool()
        url_res = tool.execute("url")
        self.assertTrue(url_res.success)
        self.assertEqual(url_res.output, DEFAULT_URL)

        bad_res = tool.execute("nonexistent")
        self.assertFalse(bad_res.success)
        self.assertIn("Unknown /godseye subcommand", bad_res.error or "")

    def test_start_fails_gracefully_when_not_installed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tool = GodsEyeTool(repo_dir=Path(tmp) / "missing")
            res = tool.execute("start")
            self.assertFalse(res.success)
            self.assertIn("not found", (res.error or "").lower())

    def test_setup_does_not_leak_values(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            (repo / "package.json").write_text("{}", encoding="utf-8")
            secret_val = "op-" + "do-not-print-this"
            (repo / ".env").write_text(f"OPENAI_API_KEY={secret_val}\n", encoding="utf-8")
            tool = GodsEyeTool(repo_dir=repo)
            res = tool.execute("setup")
            self.assertTrue(res.success)
            self.assertIn("POWER UP", res.output)
            self.assertIn("OPENAI_API_KEY", res.output)
            self.assertNotIn(secret_val, res.output)

    def test_web_hud_godseye_endpoint(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            jh = (Path(tmp) / "jh").resolve()
            jh.mkdir(parents=True, exist_ok=True)
            with patch.dict(os.environ, {"JARVIS_HOME": str(jh)}, clear=False), \
                 patch("jarvis.voice.audio_manager.AudioManager.play", return_value=False), \
                 patch("jarvis.core.ollama_client.httpx.get", side_effect=httpx.ConnectError("offline")):
                web_app.engine_state["engine"] = None
                try:
                    client = web_app.app.test_client()
                    resp = client.get("/api/godseye")
                    self.assertEqual(resp.status_code, 200)
                    payload = resp.get_json()
                    self.assertIn("installed", payload)
                    self.assertIn("setup_url", payload)
                finally:
                    eng = web_app.engine_state.get("engine")
                    if eng is not None:
                        eng.shutdown()
                        web_app.engine_state["engine"] = None


if __name__ == "__main__":
    unittest.main()
