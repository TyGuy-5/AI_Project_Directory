#!/usr/bin/env python3
"""
J.A.R.V.I.S. Web Interface
Flask server bridging the web HUD and paired companion devices to JarvisEngine.

Usage:
    python -m jarvis.web.app              # http://127.0.0.1:5000
    python -m jarvis.web.app --port 8080  # custom port
"""

from __future__ import annotations

import argparse
import base64
import binascii
import json
import os
import sys
import tempfile
import threading
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

from flask import Flask, Response, jsonify, render_template, request, stream_with_context
from PIL import Image, UnidentifiedImageError

# Add parent directory to path so jarvis package is discoverable
sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))

from jarvis import __version__
from jarvis.core.config import Config
from jarvis.core.engine import JarvisEngine
from jarvis.core.ollama_client import OllamaError
from jarvis.core.paths import get_cache_dir
from jarvis.core.providers import ProviderError
from jarvis.security import phone_link
from jarvis.security.safety import ConfirmationManager

# ── Flask App Setup ─────────────────────────────────────────

app = Flask(
    __name__,
    template_folder=str(Path(__file__).parent / "templates"),
    static_folder=str(Path(__file__).parent / "static"),
)

# Thread-safe lazy engine container and locking
engine_state: dict[str, JarvisEngine | None] = {
    "engine": None,
}
_engine_init_lock = threading.Lock()
_engine_request_lock = threading.RLock()

_STATE_CHANGING_METHODS = frozenset({"POST", "PUT", "DELETE", "PATCH"})
_LOCAL_ORIGIN_HOSTS = frozenset({"localhost", "127.0.0.1", "::1"})


def init_engine(config: Config | None = None, *, strict: bool = False) -> JarvisEngine:
    """Initialize (or re-initialize) the unified Jarvis engine thread-safely."""
    with _engine_init_lock:
        cfg = config or Config()
        engine = JarvisEngine(cfg)
        try:
            active_model = engine.startup(strict=strict)
            print(f"  ✓ Active neural model: {active_model}")
        except OllamaError as e:
            print(f"  ⚠ Ollama notification: {e}")
        engine_state["engine"] = engine
        return engine


def get_engine() -> JarvisEngine:
    """Return the active JarvisEngine, initializing lazily if needed."""
    engine = engine_state["engine"]
    if engine is not None:
        return engine
    with _engine_init_lock:
        engine = engine_state["engine"]
        if engine is None:
            cfg = Config()
            engine = JarvisEngine(cfg)
            engine.startup(strict=False)
            engine_state["engine"] = engine
        return engine


# ── Security Middleware & Validation Helpers ────────────────


def _is_local_url_origin(raw: str) -> bool:
    if not raw:
        return False
    try:
        parsed = urlparse(raw)
    except ValueError:
        return False
    if parsed.scheme not in ("http", "https"):
        return False
    host = (parsed.hostname or "").lower()
    return host in _LOCAL_ORIGIN_HOSTS


@app.before_request
def _security_middleware():
    """Enforce PhoneLink companion auth and localhost CSRF/DNS-rebinding guards."""
    path = request.path or "/"
    method = (request.method or "GET").upper()

    # 1. Localhost CSRF / DNS-rebinding guard on state-changing requests
    if method in _STATE_CHANGING_METHODS:
        sec_fetch_site = (request.headers.get("Sec-Fetch-Site") or "").strip().lower()
        if sec_fetch_site == "cross-site":
            return jsonify({"error": "Cross-site request blocked"}), 403

        if "Origin" in request.headers:
            origin_val = (request.headers.get("Origin") or "").strip()
            if not _is_local_url_origin(origin_val):
                return jsonify({"error": "Cross-origin request blocked"}), 403

        if "Referer" in request.headers:
            referer_val = (request.headers.get("Referer") or "").strip()
            if not _is_local_url_origin(referer_val):
                return jsonify({"error": "Cross-origin referer blocked"}), 403

    # 2. PhoneLink / Companion authentication on /api/* and non-static mutations
    is_api = path == "/api" or path.startswith("/api/")
    is_non_static_mutation = method in _STATE_CHANGING_METHODS and not path.startswith("/static/")
    if not (is_api or is_non_static_mutation):
        return None

    local_req = phone_link.is_local(request.remote_addr, request.headers)

    # /api/pair is strictly localhost-only (even if a phone token is supplied)
    if path == "/api/pair":
        if not local_req:
            return jsonify({"error": "Pairing management is restricted to localhost"}), 403
        return None

    if not local_req:
        token = phone_link.extract_phone_token(request.headers)
        if not phone_link.verify(token):
            return jsonify({"error": "Companion device not paired"}), 403

    return None


def _parse_json_body(*, allow_empty: bool = False) -> tuple[dict[str, Any] | None, tuple[Response, int] | None]:
    """Parse JSON request body safely without raising 500 errors."""
    raw = request.get_data(cache=True)
    if not raw or not raw.strip():
        if allow_empty:
            return {}, None
        return None, (jsonify({"error": "JSON payload required"}), 400)

    try:
        parsed = request.get_json(force=True, silent=False)
    except Exception:
        return None, (jsonify({"error": "Invalid JSON payload"}), 400)

    if not isinstance(parsed, dict):
        return None, (jsonify({"error": "JSON object expected"}), 400)
    return parsed, None


def _parse_int_query(name: str, default: int, *, minimum: int = 1, maximum: int = 500) -> tuple[int | None, tuple[Response, int] | None]:
    raw = request.args.get(name)
    if raw is None or raw == "":
        return default, None
    try:
        val = int(raw)
    except ValueError:
        return None, (jsonify({"error": f"Invalid integer for '{name}'"}), 400)
    return max(minimum, min(maximum, val)), None


def _decode_base64_image(b64_img: Any) -> bytes:
    """Decode and validate a base64-encoded image payload."""
    if not isinstance(b64_img, str) or not b64_img.strip():
        raise ValueError("Image payload must be a non-empty base64 string")

    payload = b64_img.strip()
    if "," in payload:
        header, payload = payload.split(",", 1)
        if not header.lower().startswith("data:"):
            raise ValueError("Malformed data URI header")

    if not payload.strip():
        raise ValueError("Empty base64 image payload")

    try:
        raw_bytes = base64.b64decode(payload, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise ValueError(f"Invalid base64 image payload: {exc}") from exc

    if not raw_bytes:
        raise ValueError("Decoded image payload is empty")
    return raw_bytes


def _write_temp_cache_file(raw_bytes: bytes | None, *, suffix: str = ".jpg") -> Path:
    """Create a secure temporary file inside `get_cache_dir()`."""
    cache_dir = get_cache_dir()
    cache_dir.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix="jarvis_hud_", suffix=suffix, dir=str(cache_dir))
    os.close(fd)
    tmp_path = Path(tmp_name)
    if raw_bytes is not None:
        tmp_path.write_bytes(raw_bytes)
    return tmp_path


@app.errorhandler(404)
def _handle_404(err):
    if request.path.startswith("/api/"):
        return jsonify({"error": "Endpoint not found"}), 404
    return err


@app.errorhandler(405)
def _handle_405(err):
    if request.path.startswith("/api/"):
        return jsonify({"error": "Method not allowed"}), 405
    return err


# ── Core Routes ─────────────────────────────────────────────


@app.route("/")
def index():
    """Serve the main HUD terminal interface."""
    return render_template("index.html")


@app.route("/api/health")
def health():
    """Return structured health telemetry."""
    engine = get_engine()
    return jsonify({
        "status": "ok",
        "version": __version__,
        "provider": engine.router.active_provider,
        "model": engine.client._active_model,
        "degraded_mode": engine.degraded_mode,
        "scheduler_active": engine.scheduler.is_running,
    })


@app.route("/api/status")
def status():
    """Return live system telemetry."""
    engine = get_engine()
    with _engine_request_lock:
        payload = engine.get_status_payload()
    return jsonify(payload)


@app.route("/api/chat", methods=["POST"])
def chat():
    """Handle chat requests without streaming."""
    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    raw_msg = data.get("message")
    if raw_msg is None or not isinstance(raw_msg, str) or not raw_msg.strip():
        return jsonify({"error": "Empty directive"}), 400
    user_input = raw_msg.strip()

    agent_mode = data.get("agent_mode")
    if agent_mode is not None and not isinstance(agent_mode, bool):
        return jsonify({"error": "'agent_mode' must be a boolean"}), 400

    engine = get_engine()
    try:
        with _engine_request_lock:
            response = engine.process_input(
                user_input,
                via_web=True,
                channel="web",
                agent_mode=agent_mode,
            )
            pending = engine.list_pending_confirmations()
        msg_type = "command" if user_input.startswith("/") else "chat"
        return jsonify({
            "response": response,
            "type": msg_type,
            "pending_confirmations": pending,
        })
    except (OllamaError, ProviderError) as e:
        return jsonify({"error": str(e)}), 503


@app.route("/api/chat/stream", methods=["POST"])
def chat_stream():
    """Handle chat requests with Server-Sent Events (SSE) streaming."""
    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    raw_msg = data.get("message")
    if raw_msg is None or not isinstance(raw_msg, str) or not raw_msg.strip():
        return jsonify({"error": "Empty directive"}), 400
    user_input = raw_msg.strip()

    agent_mode = data.get("agent_mode")
    if agent_mode is not None and not isinstance(agent_mode, bool):
        return jsonify({"error": "'agent_mode' must be a boolean"}), 400

    engine = get_engine()

    # Slash commands execute synchronously under request lock
    if user_input.startswith("/"):
        with _engine_request_lock:
            result = engine.process_input(
                user_input,
                via_web=True,
                channel="web",
                agent_mode=agent_mode,
            )
            pending = engine.list_pending_confirmations()

        def command_stream():
            payload = {
                "token": result,
                "done": True,
                "type": "command",
                "pending_confirmations": pending,
            }
            yield f"data: {json.dumps(payload)}\n\n"

        return Response(
            stream_with_context(command_stream()),
            mimetype="text/event-stream",
            headers={
                "Cache-Control": "no-cache",
                "X-Accel-Buffering": "no",
            },
        )

    # Standard conversational generation streamed token-by-token
    def generate():
        with _engine_request_lock:
            try:
                for token in engine.process_input_stream(
                    user_input,
                    via_web=True,
                    channel="web",
                    agent_mode=agent_mode,
                ):
                    yield f"data: {json.dumps({'token': token, 'done': False})}\n\n"
                pending = engine.list_pending_confirmations()
                yield f"data: {json.dumps({'token': '', 'done': True, 'pending_confirmations': pending})}\n\n"
            except (OllamaError, ProviderError) as e:
                yield f"data: {json.dumps({'error': str(e), 'done': True})}\n\n"

    return Response(
        stream_with_context(generate()),
        mimetype="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
        },
    )


@app.route("/api/clear", methods=["POST"])
def clear_conversation():
    """Reset conversational context while preserving memory and dossier."""
    engine = get_engine()
    with _engine_request_lock:
        engine.conversation.clear()
    return jsonify({"status": "cleared"})


@app.route("/api/tools")
def list_tools():
    """Catalog available tools and subsystems."""
    engine = get_engine()
    tools = engine.tools.list_tools()
    return jsonify({
        "tools": [
            {"name": t.name, "description": t.description, "usage": t.usage}
            for t in tools
        ]
    })


# ── Providers, Skills, Scheduler, Traces, Audit, Confirm ───


@app.route("/api/providers", methods=["GET", "POST"])
def providers_endpoint():
    """List configured providers or switch active provider/model without exposing secrets."""
    engine = get_engine()
    if request.method == "GET":
        return jsonify({
            "active": engine.router.active_provider,
            "model": engine.router.active_model,
            "providers": engine.list_providers(),
        })

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    provider = data.get("provider")
    if not isinstance(provider, str) or not provider.strip():
        return jsonify({"error": "'provider' is required"}), 400

    model = data.get("model")
    if model is not None and not isinstance(model, str):
        return jsonify({"error": "'model' must be a string"}), 400

    try:
        with _engine_request_lock:
            info = engine.set_provider(provider.strip(), model=model.strip() if model else None)
            all_providers = engine.list_providers()
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    return jsonify({
        "status": "updated",
        **info,
        "providers": all_providers,
    })


@app.route("/api/skills")
def skills_endpoint():
    """List discovered skills."""
    engine = get_engine()
    return jsonify({"skills": engine.list_skills()})


@app.route("/api/schedule", methods=["GET", "POST"])
def schedule_endpoint():
    """List or create scheduled tasks."""
    engine = get_engine()
    if request.method == "GET":
        status_filter = request.args.get("status")
        return jsonify({"tasks": engine.list_scheduled_tasks(status=status_filter)})

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    prompt = data.get("prompt")
    schedule_type = data.get("schedule_type")
    schedule_value = data.get("schedule_value")
    if not isinstance(prompt, str) or not prompt.strip():
        return jsonify({"error": "'prompt' is required"}), 400
    if not isinstance(schedule_type, str) or not schedule_type.strip():
        return jsonify({"error": "'schedule_type' is required"}), 400
    if not isinstance(schedule_value, str) or not schedule_value.strip():
        return jsonify({"error": "'schedule_value' is required"}), 400

    kwargs: dict[str, Any] = {}
    if isinstance(data.get("agent"), str) and data["agent"].strip():
        kwargs["agent"] = data["agent"].strip()
    if isinstance(data.get("context_mode"), str) and data["context_mode"].strip():
        kwargs["context_mode"] = data["context_mode"].strip()

    try:
        with _engine_request_lock:
            task = engine.create_scheduled_task(
                prompt.strip(),
                schedule_type.strip(),
                schedule_value.strip(),
                **kwargs,
            )
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    return jsonify({"task": task}), 201


@app.route("/api/schedule/<task_id>", methods=["DELETE"])
def schedule_delete_endpoint(task_id: str):
    """Delete a scheduled task by ID."""
    engine = get_engine()
    with _engine_request_lock:
        deleted = engine.delete_scheduled_task(task_id)
    if not deleted:
        return jsonify({"error": f"Scheduled task '{task_id}' not found"}), 404
    return jsonify({"deleted": True, "id": task_id})


@app.route("/api/traces")
def traces_endpoint():
    """Query FTS5 trace store."""
    limit, err_resp = _parse_int_query("limit", 20, minimum=1, maximum=200)
    if err_resp is not None:
        return err_resp

    q = (request.args.get("q") or request.args.get("query") or "").strip()
    engine = get_engine()
    traces = engine.query_traces(query=q, limit=limit)
    return jsonify({"traces": traces})


@app.route("/api/audit")
def audit_endpoint():
    """Return recent redacted safety audit log entries."""
    limit, err_resp = _parse_int_query("limit", 100, minimum=1, maximum=500)
    if err_resp is not None:
        return err_resp

    engine = get_engine()
    entries = engine.get_audit_entries(limit=limit)
    return jsonify({"entries": entries})


@app.route("/api/confirm", methods=["GET", "POST"])
def confirm_endpoint():
    """Inspect pending confirmations or resolve a pending confirmation."""
    engine = get_engine()
    if request.method == "GET":
        return jsonify({"pending": engine.list_pending_confirmations()})

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    decision = data.get("decision")
    if not isinstance(decision, str) or not decision.strip():
        return jsonify({"error": "'decision' is required ('yes' or 'no')"}), 400

    dec_clean = decision.strip()
    if not (
        ConfirmationManager.is_affirmative(dec_clean)
        or ConfirmationManager.is_negative(dec_clean)
    ):
        return jsonify({"error": f"Invalid decision '{decision}'. Use 'yes' or 'no'."}), 400

    token_id = data.get("token_id")
    if token_id is not None and not isinstance(token_id, str):
        return jsonify({"error": "'token_id' must be a string"}), 400

    with _engine_request_lock:
        result = engine.resolve_confirmation(
            dec_clean,
            token_id=token_id.strip() if token_id else None,
        )

    if not result.get("resolved"):
        return jsonify({"error": result.get("message", "No matching pending confirmation")}), 404

    return jsonify(result)


# ── Companion Pairing & Sentinel Presence ───────────────────


@app.route("/api/pair", methods=["GET", "POST", "DELETE"])
def pair_endpoint():
    """Localhost-only companion pairing management (GET never reveals secret key)."""
    if request.method == "GET":
        return jsonify({
            "paired": phone_link.paired(),
            "header": phone_link.HEADER,
        })
    if request.method == "POST":
        token = phone_link.pair()
        return jsonify({
            "paired": True,
            "token": token,
            "header": phone_link.HEADER,
        })
    phone_link.unpair()
    return jsonify({"paired": False})


@app.route("/api/presence", methods=["GET", "POST"])
def presence_endpoint():
    """Get or update Sentinel HUD look ('orb'|'humanoid') and voice state."""
    engine = get_engine()
    if request.method == "GET":
        return jsonify(engine.get_presence())

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    look = data.get("look")
    state = data.get("state")
    if look is None and state is None:
        return jsonify({"error": "Provide 'look' and/or 'state'"}), 400
    if look is not None and not isinstance(look, str):
        return jsonify({"error": "'look' must be a string"}), 400
    if state is not None and not isinstance(state, str):
        return jsonify({"error": "'state' must be a string"}), 400

    try:
        with _engine_request_lock:
            updated = engine.set_presence(look=look, state=state)
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    return jsonify(updated)


# ── Persistent Memory & Dossier Routes ──────────────────────


@app.route("/api/notes", methods=["GET", "POST"])
def notes_endpoint():
    """List or add persistent notes."""
    engine = get_engine()
    if request.method == "GET":
        return jsonify({"notes": engine.list_notes()})

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    content = data.get("content")
    if not isinstance(content, str) or not content.strip():
        return jsonify({"error": "'content' is required"}), 400

    tags = data.get("tags")
    if tags is not None:
        if not isinstance(tags, list) or not all(isinstance(t, str) for t in tags):
            return jsonify({"error": "'tags' must be a list of strings"}), 400

    with _engine_request_lock:
        note = engine.add_note(content.strip(), tags=tags)
    return jsonify({"note": note}), 201


@app.route("/api/facts", methods=["GET", "POST"])
def facts_endpoint():
    """List or set persistent long-term facts."""
    engine = get_engine()
    if request.method == "GET":
        inc_raw = (request.args.get("include_untrusted") or "").strip().lower()
        include_untrusted = inc_raw in ("1", "true", "yes")
        return jsonify({"facts": engine.list_facts(include_untrusted=include_untrusted)})

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    key = data.get("key")
    value = data.get("value")
    trust = data.get("trust", "trusted")

    if not isinstance(key, str) or not key.strip():
        return jsonify({"error": "'key' is required"}), 400
    if value is None or (isinstance(value, str) and not value.strip()):
        return jsonify({"error": "'value' is required"}), 400
    if not isinstance(trust, str) or trust.strip().lower() not in ("trusted", "auto", "untrusted"):
        return jsonify({"error": "'trust' must be 'trusted', 'auto', or 'untrusted'"}), 400

    with _engine_request_lock:
        res = engine.set_fact(key.strip(), str(value).strip(), trust=trust.strip().lower())
    return jsonify(res)


@app.route("/api/context", methods=["GET", "POST"])
def context_endpoint():
    """Read or update the running context dossier."""
    engine = get_engine()
    if request.method == "GET":
        return jsonify({"context": engine.get_context()})

    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    entry = data.get("entry")
    if not isinstance(entry, str) or not entry.strip():
        return jsonify({"error": "'entry' is required"}), 400

    replace = data.get("replace", False)
    if not isinstance(replace, bool):
        return jsonify({"error": "'replace' must be a boolean"}), 400

    with _engine_request_lock:
        ctx = engine.update_context(entry.strip(), replace=replace)
    return jsonify({"context": ctx})


# ── Vision & Biometric Endpoints ────────────────────────────


@app.route("/api/vision/analyze", methods=["POST"])
def vision_analyze():
    """Analyze an uploaded frame or captured screen for objects and scene context."""
    data, err_resp = _parse_json_body(allow_empty=True)
    if err_resp is not None:
        return err_resp

    b64_img = data.get("image")
    prompt = data.get("prompt", "Catalog all prominent objects and tactical telemetry in view.")
    if not isinstance(prompt, str) or not prompt.strip():
        return jsonify({"error": "'prompt' must be a non-empty string"}), 400

    raw_bytes: bytes | None = None
    if b64_img is not None:
        try:
            raw_bytes = _decode_base64_image(b64_img)
        except ValueError as exc:
            return jsonify({"error": str(exc)}), 400

    temp_path = _write_temp_cache_file(raw_bytes, suffix=".jpg")
    try:
        if raw_bytes is None:
            from jarvis.vision.screen import capture_screen

            try:
                capture_screen(output_path=temp_path)
            except Exception as exc:
                return jsonify({"error": f"Screen capture unavailable: {exc}"}), 503
        else:
            # Verify decoded image bytes are valid before handing to VisionAnalyzer
            try:
                with Image.open(temp_path) as img:
                    img.verify()
            except (UnidentifiedImageError, OSError, ValueError) as exc:
                return jsonify({"error": f"Invalid image data: {exc}"}), 400

        from jarvis.vision.analyzer import VisionAnalyzer

        engine = get_engine()
        analyzer = VisionAnalyzer(config=engine.config)
        objects = analyzer.detect_objects(temp_path)
        analysis = analyzer.analyze_image(temp_path, prompt.strip())

        return jsonify({
            "status": "success",
            "objects": objects,
            "analysis": analysis,
        })
    finally:
        temp_path.unlink(missing_ok=True)


@app.route("/api/vision/enroll", methods=["POST"])
def vision_enroll():
    """Enroll a facial snapshot for the primary operator."""
    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    b64_img = data.get("image")
    if not b64_img:
        return jsonify({"error": "No image payload"}), 400

    try:
        raw_bytes = _decode_base64_image(b64_img)
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    temp_path = _write_temp_cache_file(raw_bytes, suffix=".jpg")
    try:
        try:
            with Image.open(temp_path) as img:
                img.verify()
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            return jsonify({"error": f"Invalid image data: {exc}"}), 400

        from jarvis.vision.face_id import FaceIDEngine

        face_id = FaceIDEngine()
        res = face_id.enroll(temp_path, label="hud_webcam")
        return jsonify(res)
    finally:
        temp_path.unlink(missing_ok=True)


@app.route("/api/vision/verify", methods=["POST"])
def vision_verify():
    """Verify facial frame against the operator's biometric profile."""
    data, err_resp = _parse_json_body(allow_empty=False)
    if err_resp is not None:
        return err_resp

    b64_img = data.get("image")
    if not b64_img:
        return jsonify({"error": "No image payload"}), 400

    try:
        raw_bytes = _decode_base64_image(b64_img)
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400

    temp_path = _write_temp_cache_file(raw_bytes, suffix=".jpg")
    try:
        try:
            with Image.open(temp_path) as img:
                img.verify()
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            return jsonify({"error": f"Invalid image data: {exc}"}), 400

        from jarvis.vision.face_id import FaceIDEngine

        face_id = FaceIDEngine()
        res = face_id.verify(temp_path)
        return jsonify(res)
    finally:
        temp_path.unlink(missing_ok=True)


@app.route("/api/godseye", methods=["GET"])
def godseye_status():
    """Return status metadata for the local God's Eye View 3D globe integration."""
    from jarvis.tools.godseye_tools import get_godseye_status

    return jsonify(get_godseye_status())


@app.route("/api/godseye/start", methods=["POST"])
def godseye_start():
    """Start the local God's Eye View server in keyless/configured mode."""
    from jarvis.tools.godseye_tools import GodsEyeTool

    res = GodsEyeTool().execute("start")
    code = 200 if res.success else 500
    return jsonify({"success": res.success, "output": res.output, "error": res.error}), code


@app.route("/api/godseye/stop", methods=["POST"])
def godseye_stop():
    """Stop the managed local God's Eye View process."""
    from jarvis.tools.godseye_tools import GodsEyeTool

    res = GodsEyeTool().execute("stop")
    code = 200 if res.success else 500
    return jsonify({"success": res.success, "output": res.output, "error": res.error}), code


# ── Main Entrypoint ─────────────────────────────────────────


def main():
    parser = argparse.ArgumentParser(description="J.A.R.V.I.S. Neural Web Interface")
    parser.add_argument("--port", "-p", type=int, default=5000)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--debug", action="store_true")
    args = parser.parse_args()

    print("\n  ⚡ J.A.R.V.I.S. Neural Web Interface — Mark I")
    print(f"  ⟶  http://{args.host}:{args.port}")
    print()

    init_engine()
    app.run(host=args.host, port=args.port, debug=args.debug)


if __name__ == "__main__":
    main()
