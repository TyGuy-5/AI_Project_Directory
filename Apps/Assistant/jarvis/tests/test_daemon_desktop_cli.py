"""Unit tests for jarvis.daemon, jarvis.desktop, and jarvis.__main__ (two-stage CLI)."""

from __future__ import annotations

import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stdout
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest.mock import MagicMock, patch

import httpx

from jarvis.__main__ import main as cli_main, parse_args
from jarvis.core.config import Config
from jarvis.core.engine import JarvisEngine
from jarvis.daemon.__main__ import main as daemon_main
from jarvis.daemon.scheduler import (
    SchedulerStore,
    TaskScheduler,
    cron_matches,
    next_cron_run,
)
from jarvis.desktop.__main__ import main as desktop_main
from jarvis.desktop.companion import (
    DesktopCompanion,
    detect_wake_word,
    has_window_server,
    is_stop_phrase,
)


def _clean_env(extra: dict[str, str] | None = None) -> dict[str, str]:
    env = {
        k: v
        for k, v in os.environ.items()
        if k
        not in (
            "JARVIS_HOME",
            "OPENJARVIS_HOME",
            "XDG_DATA_HOME",
            "JARVIS_HEADLESS",
            "JARVIS_PROVIDER",
        )
    }
    if extra:
        env.update(extra)
    return env


class TestSchedulerAndDaemon(unittest.TestCase):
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

    def tearDown(self) -> None:
        self._audio_play_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_cron_matcher_and_next_run(self) -> None:
        # 2026-12-28 is a Monday (weekday=0 -> cron dow=1)
        dt = datetime(2026, 12, 28, 9, 30, tzinfo=timezone.utc)
        self.assertTrue(cron_matches("30 9 * * mon", dt))
        self.assertTrue(cron_matches("*/15 9 28 dec 1", dt))
        self.assertFalse(cron_matches("0 9 * * *", dt))
        self.assertTrue(cron_matches("@daily", datetime(2026, 12, 28, 0, 0, tzinfo=timezone.utc)))

        nxt = next_cron_run("0 10 * * *", after=dt)
        self.assertEqual(nxt, datetime(2026, 12, 28, 10, 0, tzinfo=timezone.utc))

    def test_scheduler_store_due_execution_and_unattended_gating(self) -> None:
        engine = JarvisEngine(Config())
        try:
            store = engine.scheduler_store
            sched = TaskScheduler(store, engine=engine, poll_interval=10)

            past_iso = (datetime.now(timezone.utc) - timedelta(minutes=2)).isoformat()
            future_iso = (datetime.now(timezone.utc) + timedelta(hours=2)).isoformat()

            t_once = sched.create_task("/calc 3*7", "once", past_iso)
            t_future = sched.create_task("/time", "once", future_iso)
            t_gated = sched.create_task("/clean empty-trash", "once", past_iso)

            # Force t_interval due right now
            t_interval = sched.create_task("/time", "interval", "60")
            d_int = store.get_task(t_interval.id)
            assert d_int is not None
            d_int["next_run"] = past_iso
            store.update_task(d_int)

            runs = sched.run_due_once()
            run_map = {r["task_id"]: r for r in runs}

            self.assertIn(t_once.id, run_map)
            self.assertTrue(run_map[t_once.id]["success"])
            self.assertEqual(run_map[t_once.id]["result"], "21")

            self.assertNotIn(t_future.id, run_map)

            # Gated action must fail closed under unattended=True
            self.assertIn(t_gated.id, run_map)
            self.assertFalse(run_map[t_gated.id]["success"])
            self.assertIn("unattended", run_map[t_gated.id]["error"].lower())

            # 'once' task becomes completed; 'interval' remains active with future next_run
            self.assertEqual(sched.get_task(t_once.id).status, "completed")
            self.assertEqual(sched.get_task(t_interval.id).status, "active")

            # Pause / resume / cancel / delete
            sched.pause_task(t_interval.id)
            self.assertEqual(sched.get_task(t_interval.id).status, "paused")
            sched.resume_task(t_interval.id)
            self.assertEqual(sched.get_task(t_interval.id).status, "active")
            sched.cancel_task(t_interval.id)
            self.assertEqual(sched.get_task(t_interval.id).status, "cancelled")
            self.assertGreaterEqual(len(sched.get_run_logs(t_once.id)), 1)
            self.assertTrue(sched.delete_task(t_interval.id))
        finally:
            engine.shutdown()

    def test_daemon_cli_entrypoints(self) -> None:
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc_status = daemon_main(["--status"])
            rc_list = daemon_main(["--list"])
        self.assertEqual(rc_status, 0)
        self.assertEqual(rc_list, 0)
        self.assertIn("J.A.R.V.I.S. Scheduler Status", buf.getvalue())

        # Seed a due task and run `daemon --once`
        store = SchedulerStore()
        past_iso = (datetime.now(timezone.utc) - timedelta(seconds=30)).isoformat()
        store.save_task(
            {
                "id": "due001",
                "prompt": "/calc 10+5",
                "schedule_type": "once",
                "schedule_value": past_iso,
                "status": "active",
                "next_run": past_iso,
            }
        )
        store.close()

        buf_once = io.StringIO()
        with (
            patch("jarvis.core.ollama_client.httpx.get", side_effect=httpx.ConnectError("offline")),
            redirect_stdout(buf_once),
        ):
            rc_once = daemon_main(["--once"])
        self.assertEqual(rc_once, 0)
        self.assertIn("1 due task(s) executed", buf_once.getvalue())
        self.assertIn("[OK] due001", buf_once.getvalue())


class TestDesktopCompanion(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.jarvis_home = (Path(self._tmp.name) / "jarvis_home").resolve()
        self.jarvis_home.mkdir(parents=True, exist_ok=True)
        self._env_patch = patch.dict(
            os.environ,
            _clean_env({"JARVIS_HOME": str(self.jarvis_home), "JARVIS_HEADLESS": "1"}),
            clear=True,
        )
        self._env_patch.start()
        self._audio_play_patch = patch(
            "jarvis.voice.audio_manager.AudioManager.play",
            return_value=False,
        )
        self._audio_play_patch.start()

    def tearDown(self) -> None:
        self._audio_play_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_wake_word_state_machine_and_headless_fallback(self) -> None:
        self.assertFalse(has_window_server())
        self.assertEqual(detect_wake_word("Hey Jarvis check status"), (True, "check status"))
        self.assertEqual(detect_wake_word("just talking"), (False, "just talking"))
        self.assertTrue(is_stop_phrase("stop"))

        fake_engine = MagicMock()
        fake_engine.config = Config()
        fake_engine.voice = None
        fake_engine.process_input.return_value = "12:00 PM"

        companion = DesktopCompanion(engine=fake_engine, config=fake_engine.config, follow_up_seconds=5.0)
        # Non-wake ignored
        ignored = companion.process_transcript("what is the weather", require_wake=True)
        self.assertFalse(ignored["wake_detected"])

        # Bare wake opens follow-up window
        bare = companion.process_transcript("Hey Jarvis", require_wake=True)
        self.assertTrue(bare["wake_detected"])
        self.assertEqual(bare["state"], "listening")

        # Follow-up command executes without repeating wake word
        follow = companion.process_transcript("/time", require_wake=True)
        self.assertTrue(follow["wake_detected"])
        self.assertEqual(follow["response"], "12:00 PM")
        fake_engine.process_input.assert_called_once_with("/time", channel="desktop")

        # Stop phrase resets state
        stopped = companion.process_transcript("stop", require_wake=True)
        self.assertEqual(stopped["command"], "stop")
        self.assertEqual(companion.state, "idle")

        # Pause listening persists desktop.json
        companion.set_listening(False)
        self.assertEqual(companion.state, "paused")
        self.assertTrue((self.jarvis_home / "desktop.json").exists())
        paused = companion.process_transcript("Hey Jarvis /time", require_wake=True)
        self.assertFalse(paused["wake_detected"])

    def test_desktop_cli_dry_run_status_and_wake(self) -> None:
        with patch("jarvis.core.ollama_client.httpx.get", side_effect=httpx.ConnectError("offline")):
            buf_status = io.StringIO()
            with redirect_stdout(buf_status):
                self.assertEqual(desktop_main(["--status"]), 0)
            status_json = json.loads(buf_status.getvalue())
            self.assertFalse(status_json["gui_session"])

            buf_dry = io.StringIO()
            with redirect_stdout(buf_dry):
                self.assertEqual(desktop_main(["--dry-run"]), 0)
            dry_json = json.loads(buf_dry.getvalue())
            self.assertEqual(dry_json["mode"], "headless-dry-run")
            self.assertTrue(dry_json["wake_test"]["wake_detected"])

            buf_wake = io.StringIO()
            with redirect_stdout(buf_wake):
                self.assertEqual(desktop_main(["--wake", "Hey Jarvis /calc 7*8"]), 0)
            wake_json = json.loads(buf_wake.getvalue())
            self.assertEqual(wake_json["response"], "56")


class TestTwoStageCLI(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.jarvis_home = (Path(self._tmp.name) / "jarvis_home").resolve()
        self.jarvis_home.mkdir(parents=True, exist_ok=True)
        self._env_patch = patch.dict(
            os.environ,
            _clean_env({"JARVIS_HOME": str(self.jarvis_home), "JARVIS_HEADLESS": "1"}),
            clear=True,
        )
        self._env_patch.start()
        self._audio_play_patch = patch(
            "jarvis.voice.audio_manager.AudioManager.play",
            return_value=False,
        )
        self._audio_play_patch.start()

    def tearDown(self) -> None:
        self._audio_play_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_parse_args_two_stage_ordering(self) -> None:
        ns1 = parse_args(["--strict", "doctor"])
        self.assertEqual(ns1.command, "doctor")
        self.assertTrue(ns1.strict)

        ns2 = parse_args(["doctor", "--strict"])
        self.assertEqual(ns2.command, "doctor")
        self.assertTrue(ns2.strict)

        ns3 = parse_args(["--model", "qwen2.5", "ask", "hello", "world"])
        self.assertEqual(ns3.command, "ask")
        self.assertEqual(ns3.model, "qwen2.5")
        self.assertEqual(ns3.prompt, ["hello", "world"])

        ns4 = parse_args(["--ask", "/briefing"])
        self.assertEqual(ns4.ask, "/briefing")

        with self.assertRaises(SystemExit) as ctx:
            parse_args(["unknown-subcommand"])
        self.assertEqual(ctx.exception.code, 2)

    def test_cli_subcommands_end_to_end_offline(self) -> None:
        with (
            patch("jarvis.core.diagnostics.httpx.get", side_effect=httpx.ConnectError("offline")),
            patch("jarvis.core.ollama_client.httpx.get", side_effect=httpx.ConnectError("offline")),
            patch("jarvis.core.diagnostics.shutil.disk_usage", return_value=(500 * 1024**3, 100 * 1024**3, 400 * 1024**3)),
            patch("jarvis.core.diagnostics.SystemDiagnostics._check_say", return_value=(True, "macOS 'say' online")),
        ):
            # --diagnostics
            b_diag = io.StringIO()
            with redirect_stdout(b_diag):
                self.assertEqual(cli_main(["--diagnostics"]), 0)
            self.assertIn("SYSTEM DIAGNOSTIC TELEMETRY", b_diag.getvalue())

            # doctor vs doctor --strict
            with redirect_stdout(io.StringIO()):
                self.assertEqual(cli_main(["doctor"]), 0)
                self.assertEqual(cli_main(["doctor", "--strict"]), 1)

            # --ask "/briefing"
            b_ask = io.StringIO()
            with redirect_stdout(b_ask):
                self.assertEqual(cli_main(["--ask", "/briefing"]), 0)
            self.assertIn("EXECUTIVE BRIEFING", b_ask.getvalue())

            # skill, schedule, trace
            b_skill = io.StringIO()
            with redirect_stdout(b_skill):
                self.assertEqual(cli_main(["skill", "list"]), 0)
            self.assertIn("code-review", b_skill.getvalue())

            b_sched = io.StringIO()
            with redirect_stdout(b_sched):
                self.assertEqual(cli_main(["schedule", "list"]), 0)
            self.assertIn("No scheduled tasks", b_sched.getvalue())

            b_trace = io.StringIO()
            with redirect_stdout(b_trace):
                self.assertEqual(cli_main(["trace", "list"]), 0)
            self.assertIn("Recent Traces", b_trace.getvalue())

            # pair status / create / unpair
            b_pair = io.StringIO()
            with redirect_stdout(b_pair):
                self.assertEqual(cli_main(["pair", "status"]), 0)
                self.assertEqual(cli_main(["pair", "create"]), 0)
                self.assertEqual(cli_main(["pair", "unpair"]), 0)
            out_pair = b_pair.getvalue()
            self.assertIn("Companion paired: NO", out_pair)
            self.assertIn("X-Jarvis-Phone", out_pair)
            self.assertIn("Companion unpaired", out_pair)


if __name__ == "__main__":
    unittest.main()
