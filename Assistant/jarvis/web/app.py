#!/usr/bin/env python3
"""
J.A.R.V.I.S. Web Interface
Flask server bridging the web HUD to the JarvisEngine and local Ollama model.

Usage:
    python -m jarvis.web.app              # http://localhost:5000
    python -m jarvis.web.app --port 8080  # custom port
"""

import argparse
import json
import sys
import os
from pathlib import Path

from flask import Flask, render_template, request, jsonify, Response, stream_with_context

# Add parent directory to path so jarvis package is discoverable
sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))

from jarvis.core.config import Config
from jarvis.core.engine import JarvisEngine
from jarvis.core.ollama_client import OllamaError

# ── Flask App Setup ─────────────────────────────────────────

app = Flask(
    __name__,
    template_folder=str(Path(__file__).parent / "templates"),
    static_folder=str(Path(__file__).parent / "static"),
)

# Global engine container
engine_state = {
    "engine": None,
}


def init_engine():
    """Initialize the unified Jarvis engine."""
    config = Config()
    engine = JarvisEngine(config)
    try:
        active_model = engine.startup()
        print(f"  ✓ Connected to Ollama model: {active_model}")
    except OllamaError as e:
        print(f"  ⚠ Ollama notification: {e}")
    engine_state["engine"] = engine


# ── Routes ──────────────────────────────────────────────────

@app.route("/")
def index():
    """Serve the main HUD terminal interface."""
    return render_template("index.html")


@app.route("/api/status")
def status():
    """Return live system telemetry."""
    engine = engine_state["engine"]
    if not engine:
        return jsonify({"status": "uninitialized"}), 500

    return jsonify({
        "status": "online",
        "model": engine.client._active_model,
        "persona": engine.config.persona_name,
        "user_title": engine.config.user_title,
        "ollama_connected": engine.client.is_server_running(),
        "memory_turns": engine.conversation.turn_count,
        "facts_count": len(engine.long_term.all_facts()),
        "has_context": engine.config.context_file.exists(),
    })


@app.route("/api/chat", methods=["POST"])
def chat():
    """Handle chat requests without streaming."""
    data = request.json or {}
    user_input = data.get("message", "").strip()

    if not user_input:
        return jsonify({"error": "Empty directive"}), 400

    engine = engine_state["engine"]
    try:
        response = engine.process_input(user_input)
        msg_type = "command" if user_input.startswith("/") else "chat"
        return jsonify({"response": response, "type": msg_type})
    except OllamaError as e:
        return jsonify({"error": str(e)}), 500


@app.route("/api/chat/stream", methods=["POST"])
def chat_stream():
    """Handle chat requests with Server-Sent Events (SSE) streaming."""
    data = request.json or {}
    user_input = data.get("message", "").strip()

    if not user_input:
        return jsonify({"error": "Empty directive"}), 400

    engine = engine_state["engine"]

    # Slash commands execute synchronously
    if user_input.startswith("/"):
        result = engine.process_input(user_input)

        def command_stream():
            yield f"data: {json.dumps({'token': result, 'done': True, 'type': 'command'})}\n\n"

        return Response(
            stream_with_context(command_stream()),
            mimetype="text/event-stream",
        )

    # Standard conversational generation streamed token-by-token
    def generate():
        try:
            for token in engine.process_input_stream(user_input):
                yield f"data: {json.dumps({'token': token, 'done': False})}\n\n"
            yield f"data: {json.dumps({'token': '', 'done': True})}\n\n"
        except OllamaError as e:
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
    engine = engine_state["engine"]
    if engine:
        engine.conversation.clear()
    return jsonify({"status": "cleared"})


@app.route("/api/tools")
def list_tools():
    """Catalog available tools and subsystems."""
    engine = engine_state["engine"]
    if not engine:
        return jsonify({"tools": []})
    tools = engine.tools.list_tools()
    return jsonify({
        "tools": [
            {"name": t.name, "description": t.description, "usage": t.usage}
            for t in tools
        ]
    })


# ── Vision & Biometric Endpoints ───────────────────────────

@app.route("/api/vision/analyze", methods=["POST"])
def vision_analyze():
    """Analyze an uploaded frame or captured screen for objects and scene context."""
    data = request.json or {}
    b64_img = data.get("image")
    prompt = data.get("prompt", "Catalog all prominent objects and tactical telemetry in view.")

    temp_path = Path("/tmp/jarvis_hud_frame.jpg")
    if b64_img:
        import base64
        if "," in b64_img:
            b64_img = b64_img.split(",", 1)[1]
        temp_path.write_bytes(base64.b64decode(b64_img))
    else:
        from jarvis.vision.screen import capture_screen
        temp_path = capture_screen(output_path=temp_path)

    from jarvis.vision.analyzer import VisionAnalyzer
    analyzer = VisionAnalyzer()
    objects = analyzer.detect_objects(temp_path)
    analysis = analyzer.analyze_image(temp_path, prompt)

    return jsonify({
        "status": "success",
        "objects": objects,
        "analysis": analysis,
    })


@app.route("/api/vision/enroll", methods=["POST"])
def vision_enroll():
    """Enroll a facial snapshot for Tyler Celotta."""
    data = request.json or {}
    b64_img = data.get("image")
    if not b64_img:
        return jsonify({"error": "No image payload"}), 400

    import base64
    if "," in b64_img:
        b64_img = b64_img.split(",", 1)[1]
    
    temp_path = Path("/tmp/jarvis_enroll_temp.jpg")
    temp_path.write_bytes(base64.b64decode(b64_img))

    from jarvis.vision.face_id import FaceIDEngine
    face_id = FaceIDEngine()
    res = face_id.enroll(temp_path, label="hud_webcam")
    return jsonify(res)


@app.route("/api/vision/verify", methods=["POST"])
def vision_verify():
    """Verify facial frame against Tyler Celotta's biometric profile."""
    data = request.json or {}
    b64_img = data.get("image")
    if not b64_img:
        return jsonify({"error": "No image payload"}), 400

    import base64
    if "," in b64_img:
        b64_img = b64_img.split(",", 1)[1]

    temp_path = Path("/tmp/jarvis_verify_temp.jpg")
    temp_path.write_bytes(base64.b64decode(b64_img))

    from jarvis.vision.face_id import FaceIDEngine
    face_id = FaceIDEngine()
    res = face_id.verify(temp_path)
    return jsonify(res)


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
