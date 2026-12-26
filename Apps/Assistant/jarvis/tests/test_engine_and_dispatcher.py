"""Unit tests for jarvis.core.engine and jarvis.core.dispatcher."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from jarvis.core.config import Config
from jarvis.core.dispatcher import DirectiveDispatcher
from jarvis.core.engine import JarvisEngine
from jarvis.core.ollama_client import OllamaError
from jarvis.tools.base import ToolRegistry, ToolResult
from jarvis.tools.vorssaint_tools import ALL_VORSSAINT_TOOLS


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
        )
    }
    if extra:
        env.update(extra)
    return env


class TestJarvisEngine(unittest.TestCase):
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
        self._audio_play_patch = patch(
            "jarvis.voice.audio_manager.AudioManager.play",
            return_value=False,
        )
        self._audio_play_patch.start()
        self.cfg = Config()

    def tearDown(self) -> None:
        self._audio_play_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_startup_degraded_vs_strict_and_shutdown(self) -> None:
        engine = JarvisEngine(self.cfg)
        try:
            with patch.object(
                engine.client,
                "ensure_model",
                side_effect=OllamaError("Ollama unreachable"),
            ):
                label = engine.startup(strict=False)
                self.assertTrue(engine.degraded_mode)
                self.assertIn("offline-fallback", label)
                self.assertIsNotNone(engine.startup_warning)
                greet = engine.greeting()
                self.assertIn("offline-fallback", greet)

                with self.assertRaises(OllamaError):
                    engine.startup(strict=True)
        finally:
            with patch("jarvis.tools.vorssaint_tools.KeepAwakeTool.cleanup") as mock_awake_cleanup:
                engine.conversation.add("user", "hello")
                engine.shutdown()
                mock_awake_cleanup.assert_called_once()

    def test_all_60_plus_tools_registered(self) -> None:
        engine = JarvisEngine(self.cfg)
        try:
            names = {t.name for t in engine.tools.list_tools()}
            self.assertGreaterEqual(len(names), 60)

            for cls in ALL_VORSSAINT_TOOLS:
                self.assertIn(cls().name, names)

            for required in (
                "schedule",
                "skill",
                "traces",
                "workflow",
                "audit",
                "confirm",
                "cancel",
                "pilot",
                "shell",
                "fetch",
                "briefing",
                "context",
                "diagnostics",
            ):
                self.assertIn(required, names)
        finally:
            engine.shutdown()

    def test_confirmation_interception_deferred_execution_and_unattended(self) -> None:
        engine = JarvisEngine(self.cfg)
        try:
            # Replace 'clean' tool execute with a spy to avoid touching macOS Trash
            clean_tool = engine.tools.get("clean")
            self.assertIsNotNone(clean_tool)
            assert clean_tool is not None
            clean_tool.execute = MagicMock(return_value=ToolResult(True, "Trash emptied (mock)"))

            # 1. Gated tool triggers pending confirmation
            prompt_msg = engine.process_input("/clean empty-trash")
            self.assertIsNotNone(prompt_msg)
            assert prompt_msg is not None
            self.assertIn("Confirmation required", prompt_msg)
            self.assertTrue(engine.confirmations.has_pending())
            clean_tool.execute.assert_not_called()

            # 2. Natural "yes" intercepted before dispatcher/LLM and runs deferred callback
            reply = engine.process_input("yes")
            self.assertEqual(reply, "Trash emptied (mock)")
            self.assertFalse(engine.confirmations.has_pending())
            clean_tool.execute.assert_called_once_with("empty-trash")

            # 3. /cancel aborts pending confirmation
            engine.process_input("/clean empty-trash")
            pending = engine.confirmations.peek()
            self.assertIsNotNone(pending)
            assert pending is not None
            cancel_msg = engine.process_input(f"/cancel {pending.token_id}")
            self.assertIsNotNone(cancel_msg)
            assert cancel_msg is not None
            self.assertIn("cancelled", cancel_msg.lower())
            self.assertFalse(engine.confirmations.has_pending())
            self.assertEqual(clean_tool.execute.call_count, 1)

            # 4. Natural "no" aborts pending confirmation
            engine.process_input("/clean empty-trash")
            no_msg = engine.process_input("no")
            self.assertIsNotNone(no_msg)
            assert no_msg is not None
            self.assertIn("cancelled", no_msg.lower())
            self.assertFalse(engine.confirmations.has_pending())

            # 5. /confirm <token_id> approves explicitly
            engine.process_input("/clean empty-trash")
            tok = engine.confirmations.peek()
            assert tok is not None
            ok_msg = engine.process_input(f"/confirm {tok.token_id}")
            self.assertEqual(ok_msg, "Trash emptied (mock)")
            self.assertEqual(clean_tool.execute.call_count, 2)

            # 6. unattended=True fails closed without queuing confirmation
            blocked_msg = engine.process_input("/clean empty-trash", unattended=True)
            self.assertIsNotNone(blocked_msg)
            assert blocked_msg is not None
            self.assertIn("unattended mode", blocked_msg)
            self.assertFalse(engine.confirmations.has_pending())
            self.assertEqual(clean_tool.execute.call_count, 2)

            # 7. Hard-blocked shell command rejected unconditionally
            hard_res = engine.execute_tool("shell", "rm -rf /", bypass_confirmation=True)
            self.assertFalse(hard_res.success)
            self.assertIn("Blocked", hard_res.error or "")

            # Audit entries recorded
            audit_rows = engine.get_audit_entries(limit=20)
            self.assertGreaterEqual(len(audit_rows), 4)
        finally:
            engine.shutdown()

    def test_agent_loop_trace_recording_and_loop_guard(self) -> None:
        engine = JarvisEngine(self.cfg)
        try:
            # 1. Successful 2-step agent loop: calls /calc then returns final answer
            with patch.object(
                engine.router,
                "chat",
                side_effect=["/calc 6*7", "The answer is 42, Sir."],
            ):
                out = engine.process_input("Compute 6*7", agent_mode=True)
            self.assertEqual(out, "The answer is 42, Sir.")

            traces = engine.query_traces("Compute 6*7", limit=5)
            self.assertGreaterEqual(len(traces), 1)
            full_trace = engine.traces.get(traces[0]["trace_id"])
            self.assertIsNotNone(full_trace)
            assert full_trace is not None
            self.assertTrue(any(s["step_type"] == "agent_tool" for s in full_trace["steps"]))

            # 2. Degenerate identical loop halted by LoopGuard
            with patch.object(
                engine.router,
                "chat",
                return_value="/calc 1+1",
            ):
                halted = engine.process_input("Loop forever", agent_mode=True)
            self.assertIsNotNone(halted)
            assert halted is not None
            self.assertIn("Agent loop halted", halted)
        finally:
            engine.shutdown()


class TestDirectiveDispatcher(unittest.TestCase):
    def test_analyze_and_dispatch_and_telemetry_format(self) -> None:
        reg = ToolRegistry()
        calls: list[tuple[str, str]] = []

        def fake_exec(name: str, args: str) -> ToolResult:
            calls.append((name, args))
            return ToolResult(True, f"{name}-ok:{args}")

        dispatched = DirectiveDispatcher(reg, tool_executor=fake_exec).analyze_and_dispatch(
            "what time is it and check system status and run diagnostics"
        )
        names = [d[0] for d in dispatched]
        self.assertEqual(names, ["sysinfo", "diagnostics", "time"])

        injected = DirectiveDispatcher(reg).format_telemetry_injection(dispatched)
        self.assertIn("[AUTONOMOUS DIRECTIVE EXECUTION TELEMETRY]", injected)
        self.assertIn("SUBSYSTEM: TIME", injected)
        self.assertIn("SUBSYSTEM: SYSINFO", injected)


if __name__ == "__main__":
    unittest.main()
