"""Unit tests for jarvis.web.app (Web HUD HTTP/SSE API, PhoneLink/CSRF, Vision, Concurrency, JS syntax)."""

from __future__ import annotations

import base64
import concurrent.futures
import io
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import httpx
from PIL import Image

import jarvis.web.app as web_app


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
        )
    }
    if extra:
        env.update(extra)
    return env


def _make_base64_image() -> str:
    img = Image.new("RGB", (64, 64))
    px = img.load()
    assert px is not None
    for y in range(64):
        for x in range(64):
            px[x, y] = ((x * 4) % 256, (y * 4) % 256, ((x + y) * 3) % 256)
    buf = io.BytesIO()
    img.save(buf, format="JPEG")
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode("ascii")


class TestWebHUD(unittest.TestCase):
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
        self._ollama_get_patch = patch(
            "jarvis.core.ollama_client.httpx.get",
            side_effect=httpx.ConnectError("offline"),
        )
        self._ollama_get_patch.start()

        # Reset lazy engine singleton before each test so it binds to isolated JARVIS_HOME
        web_app.engine_state["engine"] = None
        self.client = web_app.app.test_client()

    def tearDown(self) -> None:
        eng = web_app.engine_state.get("engine")
        if eng is not None:
            eng.shutdown()
            web_app.engine_state["engine"] = None
        self._ollama_get_patch.stop()
        self._audio_play_patch.stop()
        self._env_patch.stop()
        self._tmp.cleanup()

    def test_lazy_init_and_core_get_endpoints(self) -> None:
        self.assertIsNone(web_app.engine_state["engine"])

        r_idx = self.client.get("/")
        self.assertEqual(r_idx.status_code, 200)
        self.assertIn(b"J.A.R.V.I.S.", r_idx.data)

        r_health = self.client.get("/api/health")
        self.assertEqual(r_health.status_code, 200)
        hdata = r_health.get_json()
        self.assertEqual(hdata["status"], "ok")
        self.assertIsNotNone(web_app.engine_state["engine"])
        self.assertTrue(hdata["degraded_mode"])

        r_status = self.client.get("/api/status")
        self.assertEqual(r_status.status_code, 200)
        self.assertEqual(r_status.get_json()["status"], "online")

        r_tools = self.client.get("/api/tools")
        self.assertEqual(r_tools.status_code, 200)
        self.assertGreaterEqual(len(r_tools.get_json()["tools"]), 60)

        r_skills = self.client.get("/api/skills")
        self.assertEqual(r_skills.status_code, 200)
        skill_names = {s["name"] for s in r_skills.get_json()["skills"]}
        self.assertIn("code-review", skill_names)

    def test_chat_stream_and_confirmation_flow(self) -> None:
        # Invalid/empty JSON -> 400
        self.assertEqual(self.client.post("/api/chat", data="", content_type="application/json").status_code, 400)
        self.assertEqual(self.client.post("/api/chat", data="{bad", content_type="application/json").status_code, 400)
        self.assertEqual(self.client.post("/api/chat", json={"message": "   "}).status_code, 400)
        self.assertEqual(self.client.post("/api/chat/stream", json={"message": ""}).status_code, 400)

        # Command chat
        r_calc = self.client.post("/api/chat", json={"message": "/calc 2**10"})
        self.assertEqual(r_calc.status_code, 200)
        cdata = r_calc.get_json()
        self.assertEqual(cdata["type"], "command")
        self.assertEqual(cdata["response"], "1024")
        self.assertEqual(cdata["pending_confirmations"], [])

        # SSE stream command
        r_stream = self.client.post("/api/chat/stream", json={"message": "/calc 6*7"})
        self.assertEqual(r_stream.status_code, 200)
        self.assertIn("text/event-stream", r_stream.content_type)
        lines = [ln for ln in r_stream.data.decode("utf-8").splitlines() if ln.startswith("data: ")]
        self.assertEqual(len(lines), 1)
        sdata = json.loads(lines[0][6:])
        self.assertTrue(sdata["done"])
        self.assertEqual(sdata["token"], "42")

        # SSE stream chat in offline degraded mode
        r_chat_stream = self.client.post("/api/chat/stream", json={"message": "hello jarvis"})
        self.assertEqual(r_chat_stream.status_code, 200)
        stream_chunks = [
            json.loads(ln[6:])
            for ln in r_chat_stream.data.decode("utf-8").splitlines()
            if ln.startswith("data: ")
        ]
        self.assertTrue(any(c.get("done") for c in stream_chunks))

        # Gated action creates pending confirmation & /api/confirm resolves it
        r_gated = self.client.post("/api/chat", json={"message": "/toggle lock"})
        self.assertEqual(r_gated.status_code, 200)
        pending = r_gated.get_json()["pending_confirmations"]
        self.assertEqual(len(pending), 1)
        tok = pending[0]["token_id"]

        self.assertEqual(self.client.get("/api/confirm").get_json()["pending"][0]["token_id"], tok)
        self.assertEqual(self.client.post("/api/confirm", json={"decision": "maybe"}).status_code, 400)
        r_cancel = self.client.post("/api/confirm", json={"decision": "no", "token_id": tok})
        self.assertEqual(r_cancel.status_code, 200)
        self.assertFalse(r_cancel.get_json()["approved"])
        self.assertEqual(self.client.post("/api/confirm", json={"decision": "yes", "token_id": tok}).status_code, 404)

        self.assertEqual(self.client.post("/api/clear").status_code, 200)

    def test_providers_presence_schedule_traces_audit_memory_context(self) -> None:
        # Providers (keys never exposed)
        with patch.dict(os.environ, {"OPENAI_API_KEY": "sk-secret-do-not-leak-123456"}):
            r_prov = self.client.get("/api/providers")
            self.assertEqual(r_prov.status_code, 200)
            self.assertNotIn("sk-secret-do-not-leak", r_prov.data.decode("utf-8"))

        self.assertEqual(self.client.post("/api/providers", json={"provider": "bogus"}).status_code, 400)
        r_sw = self.client.post("/api/providers", json={"provider": "openai", "model": "gpt-4o-mini"})
        self.assertEqual(r_sw.status_code, 200)
        self.assertEqual(r_sw.get_json()["provider"], "openai")
        self.client.post("/api/providers", json={"provider": "ollama"})

        # Presence
        self.assertEqual(self.client.get("/api/presence").get_json()["look"], "orb")
        r_pres = self.client.post("/api/presence", json={"look": "humanoid", "state": "listening"})
        self.assertEqual(r_pres.status_code, 200)
        self.assertEqual(r_pres.get_json(), {"look": "humanoid", "state": "listening"})
        self.assertEqual(self.client.post("/api/presence", json={"look": "android"}).status_code, 400)

        # Schedule CRUD + 404
        r_sched_create = self.client.post(
            "/api/schedule",
            json={"prompt": "/time", "schedule_type": "interval", "schedule_value": "120"},
        )
        self.assertEqual(r_sched_create.status_code, 201)
        tid = r_sched_create.get_json()["task"]["id"]
        self.assertEqual(len(self.client.get("/api/schedule").get_json()["tasks"]), 1)
        self.assertEqual(self.client.delete(f"/api/schedule/{tid}").status_code, 200)
        self.assertEqual(self.client.delete(f"/api/schedule/{tid}").status_code, 404)

        # Traces & Audit
        self.client.post("/api/chat", json={"message": "/calc 3+4"})
        self.assertGreaterEqual(len(self.client.get("/api/traces").get_json()["traces"]), 1)
        self.assertGreaterEqual(len(self.client.get("/api/traces?q=calc").get_json()["traces"]), 1)
        self.assertEqual(self.client.get("/api/traces?limit=abc").status_code, 400)
        self.assertGreaterEqual(len(self.client.get("/api/audit").get_json()["entries"]), 1)

        # Notes, Facts, Context
        r_note = self.client.post("/api/notes", json={"content": "Web HUD note", "tags": ["hud"]})
        self.assertEqual(r_note.status_code, 201)
        self.assertEqual(len(self.client.get("/api/notes").get_json()["notes"]), 1)

        r_fact = self.client.post("/api/facts", json={"key": "city", "value": "Malibu"})
        self.assertEqual(r_fact.status_code, 200)
        self.assertEqual(self.client.get("/api/facts").get_json()["facts"]["city"], "Malibu")
        self.assertEqual(
            self.client.post("/api/facts", json={"key": "k", "value": "v", "trust": "bad"}).status_code,
            400,
        )

        r_ctx = self.client.post("/api/context", json={"entry": "HUD context entry"})
        self.assertEqual(r_ctx.status_code, 200)
        self.assertIn("HUD context entry", self.client.get("/api/context").get_json()["context"])

    def test_phone_link_and_csrf_guards(self) -> None:
        # Localhost GET /api/pair never leaks secret; POST returns token
        g0 = self.client.get("/api/pair")
        self.assertEqual(g0.status_code, 200)
        self.assertFalse(g0.get_json()["paired"])

        p1 = self.client.post("/api/pair")
        self.assertEqual(p1.status_code, 200)
        token = p1.get_json()["token"]
        self.assertTrue(token)

        g1 = self.client.get("/api/pair")
        self.assertEqual(g1.status_code, 200)
        self.assertTrue(g1.get_json()["paired"])
        self.assertNotIn("token", g1.get_json())

        # Remote / spoofed Host / X-Forwarded-For / Tailscale-User-Login blocked 403 without token
        for env_over, hdrs in (
            ({"REMOTE_ADDR": "203.0.113.5"}, {"Host": "localhost:5000"}),
            ({"REMOTE_ADDR": "127.0.0.1"}, {"Host": "evil.example:5000"}),
            ({"REMOTE_ADDR": "127.0.0.1"}, {"Host": "localhost:5000", "X-Forwarded-For": "203.0.113.5"}),
            ({"REMOTE_ADDR": "127.0.0.1"}, {"Host": "localhost:5000", "Tailscale-User-Login": "u@ex.com"}),
        ):
            r_blk = self.client.get("/api/status", environ_base=env_over, headers=hdrs)
            self.assertEqual(r_blk.status_code, 403)

            # With valid X-Jarvis-Phone, /api/status succeeds
            hdrs_ok = dict(hdrs)
            hdrs_ok["X-Jarvis-Phone"] = token
            r_ok = self.client.get("/api/status", environ_base=env_over, headers=hdrs_ok)
            self.assertEqual(r_ok.status_code, 200)

            # /api/pair remains localhost-only even WITH valid X-Jarvis-Phone
            r_pair_remote = self.client.get("/api/pair", environ_base=env_over, headers=hdrs_ok)
            self.assertEqual(r_pair_remote.status_code, 403)

        # Cross-site CSRF headers on state-changing requests -> 403
        for csrf_hdrs in (
            {"Sec-Fetch-Site": "cross-site"},
            {"Origin": "https://attacker.example"},
            {"Referer": "https://attacker.example/exploit.html"},
        ):
            r_csrf = self.client.post("/api/clear", headers=csrf_hdrs)
            self.assertEqual(r_csrf.status_code, 403)

        # DELETE /api/pair revokes remote access
        self.assertEqual(self.client.delete("/api/pair").status_code, 200)
        self.assertEqual(
            self.client.get(
                "/api/status",
                environ_base={"REMOTE_ADDR": "203.0.113.5"},
                headers={"Host": "localhost:5000", "X-Jarvis-Phone": token},
            ).status_code,
            403,
        )

    def test_vision_endpoints_validation_and_cache_cleanup(self) -> None:
        # Invalid base64 / corrupt image returns 400 (never 500)
        for endpoint in ("/api/vision/analyze", "/api/vision/enroll", "/api/vision/verify"):
            r_bad_b64 = self.client.post(endpoint, json={"image": "!!!not-base64!!!"})
            self.assertEqual(r_bad_b64.status_code, 400)

            not_an_img = base64.b64encode(b"not an image at all").decode("ascii")
            r_bad_img = self.client.post(endpoint, json={"image": not_an_img})
            self.assertEqual(r_bad_img.status_code, 400)

        self.assertEqual(self.client.post("/api/vision/enroll", json={}).status_code, 400)
        self.assertEqual(self.client.post("/api/vision/verify", json={}).status_code, 400)

        # Valid base64 image succeeds and leaves zero tempfiles in $JARVIS_HOME/cache
        b64_ok = _make_base64_image()
        with patch("jarvis.vision.analyzer.httpx.post", side_effect=RuntimeError("offline")):
            r_an = self.client.post("/api/vision/analyze", json={"image": b64_ok})
        self.assertEqual(r_an.status_code, 200)
        self.assertEqual(r_an.get_json()["status"], "success")

        r_en = self.client.post("/api/vision/enroll", json={"image": b64_ok})
        self.assertEqual(r_en.status_code, 200)
        self.assertTrue(r_en.get_json()["success"])

        r_vf = self.client.post("/api/vision/verify", json={"image": b64_ok})
        self.assertEqual(r_vf.status_code, 200)
        self.assertTrue(r_vf.get_json()["match"])

        cache_dir = self.jarvis_home / "cache"
        leftovers = list(cache_dir.glob("jarvis_hud_*")) if cache_dir.exists() else []
        self.assertEqual(leftovers, [])

    def test_concurrent_chat_requests(self) -> None:
        # Warm lazy init cleanly
        self.assertEqual(self.client.get("/api/health").status_code, 200)

        def _worker(i: int) -> tuple[int, str]:
            client = web_app.app.test_client()
            resp = client.post("/api/chat", json={"message": f"/calc {i} + 10"})
            return resp.status_code, resp.get_json()["response"]

        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            results = list(pool.map(_worker, range(12)))

        for i, (code, out) in enumerate(results):
            self.assertEqual(code, 200)
            self.assertEqual(out, str(i + 10))

    def test_frontend_app_js_syntax(self) -> None:
        node_bin = shutil.which("node")
        if not node_bin:
            self.skipTest("node not installed")
        js_path = Path(__file__).resolve().parent.parent / "web" / "static" / "js" / "app.js"
        proc = subprocess.run([node_bin, "--check", str(js_path)], capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, 0, msg=proc.stderr or proc.stdout)


if __name__ == "__main__":
    unittest.main()
