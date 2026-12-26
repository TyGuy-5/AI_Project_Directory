"""Unit tests for jarvis.core.providers and jarvis.core.loop_guard."""

from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from jarvis.core.config import Config
from jarvis.core.loop_guard import LoopGuard, LoopGuardConfig
from jarvis.core.ollama_client import OllamaClient
from jarvis.core.providers import (
    SUPPORTED_PROVIDERS,
    ProviderRouter,
    load_cloud_keys,
)
from jarvis.security.safety import HIDDEN


def _clean_env(extra: dict[str, str] | None = None) -> dict[str, str]:
    env = {
        k: v
        for k, v in os.environ.items()
        if k
        not in (
            "JARVIS_HOME",
            "OPENJARVIS_HOME",
            "XDG_DATA_HOME",
            "JARVIS_PROVIDER",
            "OPENAI_API_KEY",
            "ANTHROPIC_API_KEY",
            "GEMINI_API_KEY",
            "GOOGLE_API_KEY",
            "OPENROUTER_API_KEY",
            "NVIDIA_API_KEY",
            "DEEPSEEK_API_KEY",
            "OMNIROUTE_API_KEY",
            "JARVIS_API_KEY",
            "ULTRON_API_KEY",
        )
    }
    if extra:
        env.update(extra)
    return env


class _FakeStreamResponse:
    def __init__(self, lines: list[str], status_code: int = 200) -> None:
        self._lines = lines
        self.status_code = status_code

    def raise_for_status(self) -> None:
        if self.status_code >= 400:
            raise RuntimeError(f"HTTP {self.status_code}")

    def iter_lines(self):
        return iter(self._lines)

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False


class TestProviderRouter(unittest.TestCase):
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

    def test_supported_providers_and_key_loading(self) -> None:
        expected = {
            "ollama",
            "omniroute",
            "openai",
            "gemini",
            "claude",
            "openrouter",
            "nvidia",
            "deepseek",
            "custom",
        }
        self.assertEqual(set(SUPPORTED_PROVIDERS.keys()), expected)

        keys_file = self.jarvis_home / "cloud-keys.env"
        keys_file.write_text(
            "# comment\n"
            'OPENAI_API_KEY="sk-file-openai-1234567890abcdef"\n'
            "export ANTHROPIC_API_KEY='sk-ant-file-1234567890abcdef'\n"
            "GEMINI_API_KEY=AIzaSyFromFileKey12345678901234567890123\n",
            encoding="utf-8",
        )
        loaded = load_cloud_keys(keys_file)
        self.assertEqual(loaded["OPENAI_API_KEY"], "sk-file-openai-1234567890abcdef")
        self.assertEqual(loaded["ANTHROPIC_API_KEY"], "sk-ant-file-1234567890abcdef")

        # Process env overrides cloud-keys.env
        with patch.dict(os.environ, {"OPENAI_API_KEY": "sk-env-override-1234567890"}):
            loaded2 = load_cloud_keys(keys_file)
            self.assertEqual(loaded2["OPENAI_API_KEY"], "sk-env-override-1234567890")

        router = ProviderRouter(Config())
        listing = router.list_providers()
        self.assertEqual({p["name"] for p in listing}, expected)
        # Never expose raw API keys in list_providers()
        serialized = json.dumps(listing)
        self.assertNotIn("sk-file-openai", serialized)
        self.assertNotIn("sk-ant-file", serialized)

        with self.assertRaises(ValueError):
            router.set_provider("nonexistent-provider")

    def test_non_local_redaction_and_openai_compat(self) -> None:
        keys_file = self.jarvis_home / "cloud-keys.env"
        keys_file.write_text("OPENAI_API_KEY=sk-test-openai-key-1234567890\n", encoding="utf-8")

        router = ProviderRouter(Config())
        router.set_provider("openai", "gpt-4o-mini")

        fake_resp = MagicMock()
        fake_resp.json.return_value = {
            "choices": [{"message": {"content": "Sanitized response"}}]
        }

        with patch("jarvis.core.providers.httpx.post", return_value=fake_resp) as mock_post:
            out = router.chat(
                [
                    {"role": "system", "content": "System prompt"},
                    {"role": "user", "content": "My token is sk-proj-secret1234567890abcdef"},
                ]
            )
        self.assertEqual(out, "Sanitized response")
        self.assertEqual(router.last_provider_used, "openai")

        call_kwargs = mock_post.call_args.kwargs
        sent_messages = call_kwargs["json"]["messages"]
        self.assertNotIn("sk-proj-secret1234567890abcdef", sent_messages[1]["content"])
        self.assertIn(HIDDEN, sent_messages[1]["content"])

    def test_anthropic_request_format_and_sse_streaming(self) -> None:
        keys_file = self.jarvis_home / "cloud-keys.env"
        keys_file.write_text("ANTHROPIC_API_KEY=sk-ant-test-key-1234567890\n", encoding="utf-8")

        router = ProviderRouter(Config())
        router.set_provider("claude", "claude-sonnet-4-20250514")

        messages = [
            {"role": "system", "content": "Be concise."},
            {"role": "user", "content": "Analyze sk-proj-abc123def456ghi789"},
        ]

        # Non-streaming /v1/messages check
        fake_resp = MagicMock()
        fake_resp.json.return_value = {
            "content": [{"type": "text", "text": "Anthropic reply"}]
        }
        with patch("jarvis.core.providers.httpx.post", return_value=fake_resp) as mock_post:
            reply = router.chat(messages)

        self.assertEqual(reply, "Anthropic reply")
        url = mock_post.call_args.args[0]
        self.assertTrue(url.endswith("/v1/messages"))
        headers = mock_post.call_args.kwargs["headers"]
        self.assertEqual(headers["x-api-key"], "sk-ant-test-key-1234567890")
        self.assertEqual(headers["anthropic-version"], "2023-06-01")

        payload = mock_post.call_args.kwargs["json"]
        self.assertEqual(payload["system"], "Be concise.")
        self.assertEqual(payload["messages"][0]["role"], "user")
        self.assertEqual(payload["messages"][0]["content"][0]["type"], "text")
        self.assertIn(HIDDEN, payload["messages"][0]["content"][0]["text"])
        self.assertNotIn("sk-proj-abc123def456ghi789", payload["messages"][0]["content"][0]["text"])

        # Streaming SSE content_block_delta parsing
        sse_lines = [
            "event: message_start",
            'data: {"type": "message_start", "message": {"id": "msg_1"}}',
            "",
            'data: {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "Hello "}}',
            'data: {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "Sir."}}',
            'data: {"type": "message_stop"}',
        ]
        with patch(
            "jarvis.core.providers.httpx.stream",
            return_value=_FakeStreamResponse(sse_lines),
        ) as mock_stream:
            tokens = list(router.chat_stream(messages))

        self.assertEqual(tokens, ["Hello ", "Sir."])
        self.assertEqual(mock_stream.call_args.args[0], "POST")
        self.assertTrue(mock_stream.call_args.args[1].endswith("/v1/messages"))
        self.assertTrue(mock_stream.call_args.kwargs["json"]["stream"])

    def test_fallback_to_local_ollama_on_remote_failure(self) -> None:
        ollama = OllamaClient()
        ollama.chat = MagicMock(return_value="Local Ollama fallback")
        ollama.chat_stream = MagicMock(return_value=iter(["Local ", "stream"]))

        router = ProviderRouter(Config(), ollama_client=ollama)
        # Missing OPENAI_API_KEY triggers fallback to local Ollama
        router.set_provider("openai", "gpt-4o-mini")

        result = router.chat([{"role": "user", "content": "Hello"}])
        self.assertEqual(result, "Local Ollama fallback")
        self.assertEqual(router.last_provider_used, "ollama")
        self.assertIsNotNone(router.last_fallback_reason)
        ollama.chat.assert_called_once()

        # Stream fallback when HTTP error occurs before first token
        with patch.dict(os.environ, {"OPENAI_API_KEY": "sk-secret-key-1234567890"}):
            with patch(
                "jarvis.core.providers.httpx.stream",
                side_effect=RuntimeError("boom with sk-secret-key-1234567890"),
            ):
                streamed = list(router.chat_stream([{"role": "user", "content": "Hi"}]))
        self.assertEqual(streamed, ["Local ", "stream"])
        self.assertEqual(router.last_provider_used, "ollama")
        self.assertIsNotNone(router.last_fallback_reason)
        assert router.last_fallback_reason is not None
        self.assertNotIn("sk-secret-key-1234567890", router.last_fallback_reason)


class TestLoopGuard(unittest.TestCase):
    def test_identical_call_block_and_warn(self) -> None:
        guard = LoopGuard(
            LoopGuardConfig(
                max_identical_calls=2,
                poll_tool_budget=10,
                warn_before_block=True,
            )
        )
        self.assertFalse(guard.check_call("calc", "2+2").blocked)
        self.assertFalse(guard.check_call("calc", "2+2").blocked)
        warn_verdict = guard.check_call("calc", "2+2")
        self.assertTrue(warn_verdict.warned)
        self.assertFalse(warn_verdict.blocked)

        block_verdict = guard.check_call("calc", "2+2")
        self.assertTrue(block_verdict.blocked)
        self.assertIn("Identical call", block_verdict.reason)

    def test_ping_pong_detection_ab_ab(self) -> None:
        guard = LoopGuard(
            LoopGuardConfig(
                max_identical_calls=10,
                poll_tool_budget=10,
                ping_pong_window=4,
                warn_before_block=False,
            )
        )
        # A-B-A-B with distinct args per call
        self.assertFalse(guard.check_call("tool_a", "1").blocked)
        self.assertFalse(guard.check_call("tool_b", "1").blocked)
        self.assertFalse(guard.check_call("tool_a", "2").blocked)
        verdict = guard.check_call("tool_b", "2")
        self.assertTrue(verdict.blocked)
        self.assertIn("ping-pong", verdict.reason)

    def test_poll_budget_and_reset(self) -> None:
        guard = LoopGuard(
            LoopGuardConfig(
                max_identical_calls=10,
                poll_tool_budget=3,
                warn_before_block=False,
            )
        )
        for i in range(3):
            self.assertFalse(guard.check_call("status", f"arg-{i}").blocked)
        verdict = guard.check_call("status", "arg-3")
        self.assertTrue(verdict.blocked)
        self.assertIn("poll budget", verdict.reason)

        guard.reset()
        self.assertFalse(guard.check_call("status", "arg-0").blocked)

    def test_context_compression_preserves_system_and_enforces_limit(self) -> None:
        guard = LoopGuard(LoopGuardConfig(max_context_messages=8))
        msgs = [{"role": "system", "content": "System instructions"}]
        for i in range(15):
            msgs.append({"role": "tool", "content": f"Verbose tool output {i}"})
            msgs.append({"role": "user", "content": f"Follow up {i}"})

        compressed = guard.compress_context(msgs)
        self.assertLessEqual(len(compressed), 8)
        self.assertEqual(compressed[0]["role"], "system")
        self.assertEqual(compressed[0]["content"], "System instructions")

        # Stage 1 only (within limit after tool truncation when limit >= len(msgs) is false -> Stage 2)
        guard_stage2 = LoopGuard(LoopGuardConfig(max_context_messages=6))
        msgs2 = [
            {"role": "system", "content": "Sys"},
            {"role": "tool", "content": "old tool"},
            {"role": "user", "content": "u1"},
            {"role": "assistant", "content": "a1"},
            {"role": "user", "content": "u2"},
            {"role": "assistant", "content": "a2"},
            {"role": "user", "content": "u3"},
        ]
        res2 = guard_stage2.compress_context(msgs2)
        self.assertLessEqual(len(res2), 6)
        self.assertEqual(res2[0]["content"], "Sys")
        self.assertEqual(res2[-1]["content"], "u3")


if __name__ == "__main__":
    unittest.main()
