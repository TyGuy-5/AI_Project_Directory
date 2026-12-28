"""Comprehensive tests for Roamies-inspired features integrated into J.A.R.V.I.S."""

from __future__ import annotations

import json
import os
import tempfile
import time
import unittest
from datetime import datetime
from pathlib import Path
from unittest.mock import patch

from jarvis.core.briefing_tracker import BriefingTracker, brief_day
from jarvis.core.cards import extract_cards, format_card_fence, validate_card
from jarvis.core.config import Config
from jarvis.core.engine import JarvisEngine
from jarvis.core.focus import (
    FocusManager,
    check_block,
    match_distraction,
    parse_distractions,
    start_block,
)
from jarvis.core.usage import UsageLog
from jarvis.desktop.companion import clean_wake_name, detect_wake_word
from jarvis.memory.commitments import (
    CommitmentStore,
    parse_due,
    parse_repeat,
    snooze_target,
    snooze_until,
)
from jarvis.memory.store import LongTermMemory
from jarvis.security.safety import is_risky_click, needs_tool_confirmation, risky_kind
from jarvis.vision.grounding import (
    detect_coord_scale,
    shot_fits,
    shot_map,
    shot_units,
    snap_rect,
    to_screen,
)
from jarvis.web import app as web_app


def _iso_env(home: str) -> dict[str, str]:
    env = {k: v for k, v in os.environ.items() if k not in ("JARVIS_HOME", "OPENJARVIS_HOME", "XDG_DATA_HOME")}
    env["JARVIS_HOME"] = home
    return env


class TestCommitmentsAndSnooze(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.store = CommitmentStore(Path(self._tmp.name) / "commitments.json")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_parse_due_variants(self) -> None:
        base_dt = datetime(2026, 6, 15, 10, 0, 0)
        base_ms = int(base_dt.timestamp() * 1000)
        self.assertEqual(parse_due("in 15m", base_ms), base_ms + 15 * 60_000)
        self.assertEqual(parse_due("in 1h30m", base_ms), base_ms + 90 * 60_000)
        self.assertEqual(parse_due("in 2 days", base_ms), base_ms + 2 * 86_400_000)
        self.assertIsNone(parse_due("", base_ms))

        tmr = datetime.fromtimestamp(parse_due("tomorrow 9am", base_ms) / 1000.0)
        self.assertEqual((tmr.day, tmr.hour, tmr.minute), (16, 9, 0))

        tonight = datetime.fromtimestamp(parse_due("tonight", base_ms) / 1000.0)
        self.assertEqual((tonight.day, tonight.hour), (15, 20))

        with self.assertRaises(ValueError):
            parse_due("not a real date", base_ms)

    def test_parse_repeat_and_min_interval(self) -> None:
        self.assertEqual(parse_repeat("daily")[0], "daily")
        self.assertEqual(parse_repeat("every weekday")[0], "weekdays")
        self.assertEqual(parse_repeat("mon,wed,fri")[0], "mon,wed,fri")
        self.assertEqual(parse_repeat("every 2 hours")[0], "every 2 hours")
        self.assertIsNone(parse_repeat("none"))
        with self.assertRaises(ValueError):
            parse_repeat("every 1 minute")

    def test_repeating_reminder_and_snooze(self) -> None:
        # Monday 2026-06-15 09:00
        start_ms = int(datetime(2026, 6, 15, 9, 0, 0).timestamp() * 1000)
        item = self.store.add("Standup", start_ms, kind="reminder", repeat="weekdays", now_ms=start_ms - 60_000)
        self.assertEqual(item["repeat"], "weekdays")

        # Fire due reminder -> advances to Tuesday 09:00
        due = self.store.take_due_reminders(now_ms=start_ms + 1_000)
        self.assertEqual(len(due), 1)
        self.assertIsNotNone(due[0]["next"])
        next_dt = datetime.fromtimestamp(due[0]["next"] / 1000.0)
        self.assertEqual((next_dt.day, next_dt.hour), (16, 9))

        # Snooze with no explicit id targets the just-fired reminder
        snz = self.store.snooze("10 minutes", now_ms=start_ms + 5_000)
        self.assertEqual(snz["id"], item["id"])
        self.assertEqual(snz["due"], start_ms + 5_000 + 10 * 60_000)

        # Standalone helpers
        self.assertEqual(snooze_target(None, [{"id": "c1", "at": 1000}], now_ms=2000), "c1")
        self.assertIsNone(snooze_target(None, [{"id": "c1", "at": 1000}], now_ms=40 * 60_000))
        self.assertGreater(snooze_until("tomorrow", due_ms=start_ms, now_ms=start_ms), start_ms)


class TestUsageAndFocus(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_usage_ledger_rolls_up_without_storing_text(self) -> None:
        file_path = self.tmp / "usage.jsonl"
        log = UsageLog(file_path)
        now_ms = int(time.time() * 1000)
        log.record(tokens_in=100, tokens_out=50, provider="ollama", model="llama3.2", latency_ms=250, ts_ms=now_ms)
        log.record(tokens_in=200, tokens_out=100, cache_write=20, provider="ollama", model="llama3.2", ts_ms=now_ms)

        reloaded = UsageLog(file_path)
        today = reloaded.today(now_ms)
        self.assertEqual(today["requests"], 2)
        self.assertEqual(today["tokens"], 470)
        self.assertEqual(len(reloaded.history(days=7, now_ms=now_ms)), 7)

    def test_focus_streak_and_distractions(self) -> None:
        self.assertEqual(parse_distractions("https://www.youtube.com/watch?v=1, Steam, reddit.com"), ["youtube.com", "Steam", "reddit.com"])
        self.assertEqual(match_distraction({"app": "Safari", "url": "https://sub.reddit.com/r/python"}), "reddit.com")
        self.assertIsNone(match_distraction({"app": "J.A.R.V.I.S.", "title": "youtube.com"}))

        blk = start_block(25, "Deep work", now_ms=1_000)
        self.assertEqual(check_block(blk, {"app": "Safari", "url": "https://youtube.com"}, ["youtube.com"], now_ms=21_000), {})
        nudge = check_block(blk, {"app": "Safari", "url": "https://youtube.com"}, ["youtube.com"], now_ms=41_000)
        self.assertEqual(nudge, {"nudge": "youtube.com"})
        # Cooldown suppresses immediate repeat
        self.assertEqual(check_block(blk, {"app": "Safari", "url": "https://youtube.com"}, ["youtube.com"], now_ms=61_000), {})

        fm = FocusManager(self.tmp / "focus.json")
        st = fm.start(30, "Write tests", now_ms=1_000)
        self.assertTrue(st["active"])
        self.assertEqual(st["task"], "Write tests")
        fm.stop()
        self.assertFalse(fm.status(now_ms=2_000)["active"])


class TestCardsGroundingSafetyWakeFacts(unittest.TestCase):
    def test_cards_validate_and_extract(self) -> None:
        bad, errs = validate_card({"kind": "script", "text": "alert(1)"})
        self.assertIsNone(bad)
        self.assertTrue(errs)

        fence = format_card_fence({
            "kind": "bars",
            "title": "Reading",
            "unit": "m",
            "bars": [{"label": "Mon", "value": 30}, {"label": "Wed", "value": 57}],
        })
        extracted = extract_cards(f"Here you go:\n{fence}\nDone.")
        self.assertEqual(len(extracted), 1)
        self.assertEqual(extracted[0]["kind"], "bars")

    def test_gui_grounding(self) -> None:
        self.assertEqual(detect_coord_scale("qwen3-vl:8b"), "norm1000")
        self.assertEqual(detect_coord_scale("llama3.2"), "pixels")

        m = shot_map([100, 50, 1000, 500], 2000, 1000, scale="norm1000")
        self.assertEqual(to_screen(m, 500, 500), (600, 300))
        self.assertIn("0–1000", shot_units(2000, 1000, "norm1000"))
        self.assertTrue(shot_fits([0, 0, 1440, 900], 2880, 1800))
        self.assertFalse(shot_fits([0, 0, 1440, 900], 1000, 1000))
        self.assertEqual(snap_rect([10, 10, 100, 40], [[12, 10, 98, 40], [300, 300, 50, 50]]), [12.0, 10.0, 98.0, 40.0])

    def test_risky_click_and_confirmation(self) -> None:
        self.assertTrue(is_risky_click("Delete Account"))
        self.assertEqual(risky_kind("Confirm Payment"), "confirm payment")
        self.assertFalse(is_risky_click("Save Draft"))
        req, summary = needs_tool_confirmation("pilot", 'click "Delete Project"')
        self.assertTrue(req)
        self.assertIn("HIGH-RISK", summary)

    def test_wake_name_validator(self) -> None:
        self.assertEqual(clean_wake_name("Jarvis"), (True, "", ""))
        self.assertEqual(clean_wake_name("Hey Friday"), (True, "Friday", ""))
        self.assertFalse(clean_wake_name("siri")[0])
        self.assertFalse(clean_wake_name("ai")[0])
        self.assertEqual(detect_wake_word("Hey Friday /time", wake_name="Friday"), (True, "/time"))

    def test_briefing_rollover(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tracker = BriefingTracker(Path(tmp) / "brief.json")
            late_night = datetime(2026, 6, 15, 2, 30, 0).timestamp() * 1000
            morning = datetime(2026, 6, 15, 8, 0, 0).timestamp() * 1000
            self.assertEqual(brief_day(late_night), "2026-06-14")
            self.assertEqual(brief_day(morning), "2026-06-15")
            self.assertTrue(tracker.should_brief_today(ts_ms=morning))
            tracker.mark_briefed(ts_ms=morning)
            self.assertFalse(tracker.should_brief_today(ts_ms=morning))

    def test_pick_facts_relevance(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            mem = LongTermMemory(Path(tmp))
            for i in range(15):
                mem.set_fact(f"noise_{i}", f"unrelated item {i}")
            mem.set_fact("rocket_fuel", "methane and liquid oxygen")
            picked = mem.pick_facts("tell me about rocket methane", limit=10)
            self.assertEqual(len(picked), 10)
            self.assertIn("rocket_fuel", picked)


class TestEngineAndWebIntegration(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.env_patch = patch.dict(os.environ, _iso_env(self._tmp.name), clear=True)
        self.env_patch.start()
        self.cfg = Config()
        self.engine = JarvisEngine(self.cfg)
        self.engine.degraded_mode = True
        web_app.engine_state["engine"] = self.engine
        self.client = web_app.app.test_client()

    def tearDown(self) -> None:
        web_app.engine_state["engine"] = None
        self.engine.shutdown()
        self.env_patch.stop()
        self._tmp.cleanup()

    def test_new_tools_and_lite_mode(self) -> None:
        out = self.engine.process_input("/remind in 20m --repeat daily | Drink water")
        self.assertIn("Reminder [", out)
        board = self.engine.process_input("/commitments")
        self.assertIn("Drink water", board)
        card = self.engine.process_input("/card demo quiz")
        self.assertIn("```jarvis-card", card)

        # Enable Lite Mode -> disables heavy tools like shell
        self.assertIn("ENABLED", self.engine.process_input("/lite on"))
        blocked = self.engine.process_input("/shell echo hi")
        self.assertIn("Lite Mode", blocked)
        self.assertIn("DISABLED", self.engine.process_input("/lite off"))

    def test_web_hud_roamies_routes(self) -> None:
        r_add = self.client.post("/api/commitments", json={"text": "Ship feature", "due": "in 30m", "repeat": "weekly"})
        self.assertEqual(r_add.status_code, 201)
        cid = r_add.get_json()["item"]["id"]

        r_snz = self.client.post(f"/api/commitments/{cid}/snooze", json={"until": "15m"})
        self.assertEqual(r_snz.status_code, 200)

        r_done = self.client.post(f"/api/commitments/{cid}/done")
        self.assertEqual(r_done.status_code, 200)
        self.assertTrue(r_done.get_json()["item"]["advanced"])

        r_del = self.client.delete(f"/api/commitments/{cid}")
        self.assertEqual(r_del.status_code, 200)

        self.assertEqual(self.client.get("/api/usage?days=7").status_code, 200)

        r_f = self.client.post("/api/focus", json={"action": "start", "minutes": 25, "task": "Code"})
        self.assertEqual(r_f.status_code, 200)
        self.assertTrue(r_f.get_json()["active"])
        self.client.post("/api/focus", json={"action": "stop"})

        r_l = self.client.post("/api/lite", json={"enabled": True})
        self.assertEqual(r_l.status_code, 200)
        self.assertTrue(r_l.get_json()["lite_mode"])


if __name__ == "__main__":
    unittest.main()
