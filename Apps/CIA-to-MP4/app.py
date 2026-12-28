#!/usr/bin/env python3
"""
Local Flask web app for importing Nintendo 3DS .cia movie files (or .moflex/.mods)
and converting them to MP4 with live progress tracking.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid
from dataclasses import asdict
from pathlib import Path
from typing import Any
from urllib.parse import quote

from flask import Flask, Response, jsonify, request, send_file, send_from_directory

from cia_decrypt import LOCAL_KEYS_DIR, detect_decryption_environment, load_aes_keys
from cia_parser import (
    CIAEncryptedError,
    CIAParseError,
    VIDEO_EXTENSIONS,
    extract_romfs_file,
    inspect_cia,
)
from converter import (
    QUALITY_PRESETS,
    STEREO_MODES,
    ConversionError,
    convert_to_mp4,
    find_ffmpeg_tools,
    probe_media,
)

BASE_DIR = Path(__file__).resolve().parent
UPLOAD_DIR = BASE_DIR / "uploads"
WORK_DIR = BASE_DIR / "work"
OUTPUT_DIR = BASE_DIR / "output"
STATIC_DIR = BASE_DIR / "static"

ALLOWED_IMPORT_EXTENSIONS = {".cia"} | VIDEO_EXTENSIONS

for d in (UPLOAD_DIR, WORK_DIR, OUTPUT_DIR):
    d.mkdir(parents=True, exist_ok=True)

app = Flask(__name__, static_folder=str(STATIC_DIR), static_url_path="")
# Allow huge movie CIA uploads (up to 8 GB) streamed directly to disk
app.config["MAX_CONTENT_LENGTH"] = 8 * 1024 * 1024 * 1024

_lock = threading.Lock()
# session_id -> metadata for an imported file (uploaded or local path)
_sources: dict[str, dict[str, Any]] = {}
# job_id -> job state dict
_jobs: dict[str, dict[str, Any]] = {}
_job_cancels: dict[str, threading.Event] = {}


def _safe_filename(name: str, fallback: str = "movie") -> str:
    stem = re.sub(r"[^\w\s.\-()]+", "_", name, flags=re.UNICODE).strip(" ._")
    return stem[:120] if stem else fallback


def _unique_output_path(desired_stem: str) -> Path:
    stem = _safe_filename(desired_stem, "movie")
    candidate = OUTPUT_DIR / f"{stem}.mp4"
    counter = 2
    while candidate.exists():
        candidate = OUTPUT_DIR / f"{stem}_{counter}.mp4"
        counter += 1
    return candidate


def _inspect_source_file(file_path: Path, display_name: str, is_upload: bool) -> dict[str, Any]:
    ext = file_path.suffix.lower()
    if ext not in ALLOWED_IMPORT_EXTENSIONS:
        raise ValueError(
            f"Unsupported file type '{ext}'. Expected .cia or a video file "
            f"({', '.join(sorted(VIDEO_EXTENSIONS))})."
        )

    source_id = uuid.uuid4().hex[:12]

    if ext == ".cia":
        info = inspect_cia(file_path)
        entries = []
        for idx, v in enumerate(info.videos):
            entries.append(
                {
                    "index": idx,
                    "name": v.name,
                    "romfs_path": v.romfs_path,
                    "size": v.size,
                    "content_index": v.content_index,
                    "_raw": v,
                }
            )
        record = {
            "source_id": source_id,
            "kind": "cia",
            "path": str(file_path),
            "is_upload": is_upload,
            "display_name": display_name,
            "file_size": info.file_size,
            "title_id": info.title_id,
            "short_title": info.short_title,
            "long_title": info.long_title,
            "publisher": info.publisher,
            "icon_png_base64": info.icon_png_base64,
            "decrypted_on_the_fly": info.decrypted_on_the_fly,
            "key_source": info.key_source,
            "warnings": info.warnings,
            "total_romfs_files": len(info.files),
            "non_video_files": [
                {"name": f.name, "romfs_path": f.romfs_path, "size": f.size}
                for f in info.files
                if not f.is_video
            ][:30],
            "videos": entries,
        }
    else:
        media = probe_media(file_path)
        entry = {
            "index": 0,
            "name": display_name,
            "romfs_path": display_name,
            "size": media.size_bytes,
            "duration_seconds": media.duration_seconds,
            "format_name": media.format_name,
            "video_streams": [asdict(s) for s in media.video_streams],
            "audio_streams": [asdict(s) for s in media.audio_streams],
            "likely_stereo_sbs": media.likely_stereo_sbs,
            "has_dual_video": media.has_dual_video,
        }
        record = {
            "source_id": source_id,
            "kind": "video",
            "path": str(file_path),
            "is_upload": is_upload,
            "display_name": display_name,
            "file_size": media.size_bytes,
            "title_id": "",
            "short_title": Path(display_name).stem,
            "long_title": "",
            "publisher": "",
            "icon_png_base64": None,
            "warnings": [],
            "total_romfs_files": 1,
            "non_video_files": [],
            "videos": [entry],
        }

    with _lock:
        _sources[source_id] = record

    return _public_source(record)


def _public_source(record: dict[str, Any]) -> dict[str, Any]:
    out = {k: v for k, v in record.items() if k not in ("videos", "path")}
    out["path_hint"] = record["path"] if not record["is_upload"] else record["display_name"]
    out["videos"] = [{k: v for k, v in entry.items() if k != "_raw"} for entry in record["videos"]]
    return out


def _public_job(job: dict[str, Any]) -> dict[str, Any]:
    return dict(job)


def _update_job(job_id: str, **fields: Any) -> None:
    with _lock:
        if job_id in _jobs:
            _jobs[job_id].update(fields)
            _jobs[job_id]["updated_at"] = time.time()


def _run_conversion_job(
    job_id: str,
    source: dict[str, Any],
    selected_indices: list[int],
    quality: str,
    stereo_mode: str,
    audio_track: int,
    custom_name: str,
) -> None:
    cancel_evt = _job_cancels[job_id]
    job_work_dir = WORK_DIR / job_id
    job_work_dir.mkdir(parents=True, exist_ok=True)
    outputs_made: list[dict[str, Any]] = []

    try:
        total_items = len(selected_indices)
        for i, v_idx in enumerate(selected_indices):
            if cancel_evt.is_set():
                raise ConversionError("Conversion cancelled by user.")

            entry = source["videos"][v_idx]
            prefix = f"[{i + 1}/{total_items}] " if total_items > 1 else ""

            if source["kind"] == "cia":
                raw_entry = entry["_raw"]
                extracted_path = job_work_dir / f"{i}_{_safe_filename(entry['name'], 'video')}"
                _update_job(
                    job_id,
                    status="extracting",
                    stage=f"{prefix}Extracting {entry['name']} from .cia…",
                    percent=0.0,
                    detail="",
                )

                def on_extract(cur: int, tot: int) -> None:
                    if cancel_evt.is_set():
                        raise ConversionError("Conversion cancelled by user.")
                    pct = round((cur / max(tot, 1)) * 100.0, 1)
                    # Map extraction to 0..25% overall
                    overall = round((i + (pct / 100.0) * 0.25) / total_items * 100.0, 1)
                    _update_job(
                        job_id,
                        percent=overall,
                        detail=f"Extracted {cur / (1024 * 1024):.1f} / {tot / (1024 * 1024):.1f} MB",
                    )

                extract_romfs_file(source["path"], raw_entry, extracted_path, progress_cb=on_extract)
                input_video = extracted_path
                base_offset = 0.25
                conv_weight = 0.75
            else:
                input_video = Path(source["path"])
                base_offset = 0.0
                conv_weight = 1.0

            _update_job(
                job_id,
                status="probing",
                stage=f"{prefix}Analyzing video & audio streams…",
                detail=entry["name"],
            )
            media = probe_media(input_video)

            if custom_name and total_items == 1:
                desired_stem = Path(custom_name).stem
            elif total_items == 1 and source.get("short_title") and len(entry["name"]) <= 12:
                desired_stem = source["short_title"]
            else:
                desired_stem = Path(entry["name"]).stem

            out_path = _unique_output_path(desired_stem)
            _update_job(
                job_id,
                status="converting",
                stage=f"{prefix}Converting to {out_path.name}…",
                detail="Starting FFmpeg…",
            )

            def on_conv(stats: dict[str, Any]) -> None:
                local_pct = stats.get("percent", 0.0)
                overall = round((i + base_offset + (local_pct / 100.0) * conv_weight) / total_items * 100.0, 1)
                detail_parts = []
                if stats.get("fps"):
                    detail_parts.append(f"{stats['fps']} fps")
                if stats.get("speed"):
                    detail_parts.append(stats["speed"])
                _update_job(
                    job_id,
                    percent=min(99.9, overall),
                    detail=" • ".join(detail_parts),
                )

            convert_to_mp4(
                input_video,
                out_path,
                quality=quality,
                stereo_mode=stereo_mode,
                audio_stream_pos=audio_track if media.audio_streams else None,
                progress_cb=on_conv,
                cancel_check=cancel_evt.is_set,
            )

            out_media = probe_media(out_path)
            outputs_made.append(
                {
                    "filename": out_path.name,
                    "size_bytes": out_path.stat().st_size,
                    "duration_seconds": out_media.duration_seconds,
                    "width": out_media.video_streams[0].width if out_media.video_streams else 0,
                    "height": out_media.video_streams[0].height if out_media.video_streams else 0,
                    "download_url": f"/api/outputs/{quote(out_path.name)}",
                }
            )

            if source["kind"] == "cia":
                input_video.unlink(missing_ok=True)

        _update_job(
            job_id,
            status="done",
            stage="Complete",
            percent=100.0,
            detail=f"{len(outputs_made)} MP4 file(s) ready",
            outputs=outputs_made,
        )
    except (CIAEncryptedError, CIAParseError, ConversionError) as exc:
        status = "cancelled" if cancel_evt.is_set() else "error"
        _update_job(job_id, status=status, stage=status.title(), error=str(exc), detail=str(exc))
    except Exception as exc:  # pragma: no cover
        _update_job(job_id, status="error", stage="Error", error=str(exc), detail=str(exc))
    finally:
        shutil.rmtree(job_work_dir, ignore_errors=True)
        with _lock:
            _job_cancels.pop(job_id, None)


@app.get("/")
def index():
    return send_from_directory(str(STATIC_DIR), "index.html")


@app.get("/api/health")
def api_health():
    ffmpeg_ok = False
    ffmpeg_version = ""
    try:
        ffmpeg, _ = find_ffmpeg_tools()
        res = subprocess.run([ffmpeg, "-version"], capture_output=True, text=True)
        if res.returncode == 0:
            ffmpeg_ok = True
            ffmpeg_version = (res.stdout.splitlines()[0] if res.stdout else "").strip()
    except ConversionError as exc:
        ffmpeg_version = str(exc)

    return jsonify(
        {
            "ok": ffmpeg_ok,
            "ffmpeg_version": ffmpeg_version,
            "output_dir": str(OUTPUT_DIR),
            "quality_presets": QUALITY_PRESETS,
            "stereo_modes": STEREO_MODES,
            "is_macos": sys.platform == "darwin",
            "decryption": detect_decryption_environment(),
        }
    )


@app.get("/api/keys")
def api_keys_status():
    return jsonify(detect_decryption_environment())


@app.post("/api/keys/upload")
def api_keys_upload():
    """Save a user-supplied aes_keys.txt or seeddb.bin locally in keys/ (gitignored)."""
    if "file" not in request.files:
        return jsonify({"error": "No file uploaded."}), 400
    f = request.files["file"]
    if not f.filename:
        return jsonify({"error": "Empty filename."}), 400

    orig = Path(f.filename).name.lower()
    LOCAL_KEYS_DIR.mkdir(parents=True, exist_ok=True)
    if orig.endswith(".bin") or "seeddb" in orig:
        dest = LOCAL_KEYS_DIR / "seeddb.bin"
    elif orig.endswith(".txt") or "aes_keys" in orig:
        dest = LOCAL_KEYS_DIR / "aes_keys.txt"
    else:
        return jsonify({"error": "Upload either aes_keys.txt (.txt) or seeddb.bin (.bin)."}), 400

    f.save(str(dest))
    env = detect_decryption_environment()
    if dest.name == "aes_keys.txt" and not env["keyring"]["loaded"]:
        dest.unlink(missing_ok=True)
        return jsonify(
            {
                "error": "No valid 3DS keys were found in that file. "
                "Expected Citra/Azahar format lines like slot0x2CKeyX=<32 hex chars>."
            }
        ), 400
    return jsonify(env)


@app.delete("/api/keys/<name>")
def api_keys_delete(name: str):
    if name not in ("aes_keys.txt", "seeddb.bin"):
        return jsonify({"error": "Invalid key filename."}), 400
    target = LOCAL_KEYS_DIR / name
    if target.is_file():
        target.unlink()
    return jsonify(detect_decryption_environment())


@app.post("/api/upload")
def api_upload():
    if "file" not in request.files:
        return jsonify({"error": "No file uploaded."}), 400
    uploaded = request.files["file"]
    if not uploaded.filename:
        return jsonify({"error": "Empty filename."}), 400

    orig_name = Path(uploaded.filename).name
    ext = Path(orig_name).suffix.lower()
    if ext not in ALLOWED_IMPORT_EXTENSIONS:
        return jsonify(
            {"error": f"Unsupported file type '{ext}'. Upload a .cia, .moflex, .mods, or video file."}
        ), 400

    dest = UPLOAD_DIR / f"{uuid.uuid4().hex[:10]}_{_safe_filename(orig_name, 'import' + ext)}"
    # Ensure exact extension is preserved
    if dest.suffix.lower() != ext:
        dest = dest.with_suffix(ext)

    # Stream uploaded bytes straight to disk
    with open(dest, "wb") as out:
        shutil.copyfileobj(uploaded.stream, out, length=4 * 1024 * 1024)

    try:
        result = _inspect_source_file(dest, orig_name, is_upload=True)
        return jsonify(result)
    except (CIAEncryptedError, CIAParseError, ConversionError, ValueError) as exc:
        dest.unlink(missing_ok=True)
        return jsonify({"error": str(exc), "encrypted": isinstance(exc, CIAEncryptedError)}), 400


@app.post("/api/inspect-path")
def api_inspect_path():
    body = request.get_json(silent=True) or {}
    raw_path = str(body.get("path") or "").strip()
    if not raw_path:
        return jsonify({"error": "Provide a file path."}), 400

    # Strip accidental surrounding quotes or shell-escaped spaces from Terminal drag-and-drop
    if (raw_path.startswith('"') and raw_path.endswith('"')) or (
        raw_path.startswith("'") and raw_path.endswith("'")
    ):
        raw_path = raw_path[1:-1]
    file_path = Path(raw_path).expanduser().resolve()
    if not file_path.is_file():
        return jsonify({"error": f"File not found: {file_path}"}), 404

    try:
        result = _inspect_source_file(file_path, file_path.name, is_upload=False)
        return jsonify(result)
    except (CIAEncryptedError, CIAParseError, ConversionError, ValueError) as exc:
        return jsonify({"error": str(exc), "encrypted": isinstance(exc, CIAEncryptedError)}), 400


@app.post("/api/pick-file")
def api_pick_file():
    if sys.platform != "darwin":
        return jsonify({"error": "Native file picker is only available on macOS."}), 400
    script = (
        'try\n'
        '  POSIX path of (choose file with prompt "Select a .cia or .moflex movie file")\n'
        'on error number -128\n'
        '  return ""\n'
        'end try'
    )
    res = subprocess.run(["osascript", "-e", script], capture_output=True, text=True)
    if res.returncode != 0:
        return jsonify({"error": (res.stderr or "Could not open Finder picker.").strip()}), 500
    chosen = res.stdout.strip()
    if not chosen:
        return jsonify({"cancelled": True})
    file_path = Path(chosen).resolve()
    try:
        result = _inspect_source_file(file_path, file_path.name, is_upload=False)
        return jsonify(result)
    except (CIAEncryptedError, CIAParseError, ConversionError, ValueError) as exc:
        return jsonify({"error": str(exc), "encrypted": isinstance(exc, CIAEncryptedError)}), 400


@app.post("/api/convert")
def api_convert():
    body = request.get_json(silent=True) or {}
    source_id = str(body.get("source_id") or "")
    with _lock:
        source = _sources.get(source_id)
    if not source:
        return jsonify({"error": "Source file session not found. Please re-import the file."}), 404

    videos = source.get("videos") or []
    if not videos:
        return jsonify({"error": "No video files were found inside this archive."}), 400

    raw_indices = body.get("video_indices")
    if not isinstance(raw_indices, list) or not raw_indices:
        selected_indices = [0]
    else:
        selected_indices = sorted({int(i) for i in raw_indices if 0 <= int(i) < len(videos)})
    if not selected_indices:
        return jsonify({"error": "Select at least one valid video stream to convert."}), 400

    quality = str(body.get("quality") or "balanced")
    if quality not in QUALITY_PRESETS:
        quality = "balanced"
    stereo_mode = str(body.get("stereo_mode") or "auto")
    if stereo_mode not in STEREO_MODES:
        stereo_mode = "auto"
    audio_track = int(body.get("audio_track") or 0)
    custom_name = str(body.get("output_name") or "").strip()

    job_id = uuid.uuid4().hex[:12]
    job = {
        "job_id": job_id,
        "source_name": source.get("short_title") or source["display_name"],
        "source_kind": source["kind"],
        "icon_png_base64": source.get("icon_png_base64"),
        "quality": quality,
        "stereo_mode": stereo_mode,
        "status": "queued",
        "stage": "Queued…",
        "percent": 0.0,
        "detail": "",
        "error": None,
        "outputs": [],
        "created_at": time.time(),
        "updated_at": time.time(),
    }
    with _lock:
        _jobs[job_id] = job
        _job_cancels[job_id] = threading.Event()

    t = threading.Thread(
        target=_run_conversion_job,
        args=(job_id, source, selected_indices, quality, stereo_mode, audio_track, custom_name),
        daemon=True,
    )
    t.start()
    return jsonify(_public_job(job)), 202


@app.get("/api/jobs")
def api_jobs():
    with _lock:
        items = [_public_job(j) for j in sorted(_jobs.values(), key=lambda x: x["created_at"], reverse=True)]
    return jsonify({"jobs": items})


@app.get("/api/jobs/<job_id>/events")
def api_job_events(job_id: str):
    def generate():
        last_payload = ""
        while True:
            with _lock:
                job = _jobs.get(job_id)
                snapshot = _public_job(job) if job else None
            if snapshot is None:
                yield f"data: {json.dumps({'error': 'Job not found'})}\n\n"
                break
            payload = json.dumps(snapshot)
            if payload != last_payload:
                last_payload = payload
                yield f"data: {payload}\n\n"
            if snapshot["status"] in ("done", "error", "cancelled"):
                break
            time.sleep(0.25)

    return Response(generate(), mimetype="text/event-stream", headers={"Cache-Control": "no-cache"})


@app.post("/api/jobs/<job_id>/cancel")
def api_job_cancel(job_id: str):
    with _lock:
        evt = _job_cancels.get(job_id)
    if evt:
        evt.set()
        return jsonify({"ok": True})
    return jsonify({"ok": False, "error": "Job is not running."}), 404


@app.get("/api/outputs")
def api_outputs():
    items = []
    for p in sorted(OUTPUT_DIR.glob("*.mp4"), key=lambda x: x.stat().st_mtime, reverse=True):
        if p.name.endswith(".part.mp4"):
            continue
        stat = p.stat()
        items.append(
            {
                "filename": p.name,
                "size_bytes": stat.st_size,
                "modified_at": stat.st_mtime,
                "download_url": f"/api/outputs/{quote(p.name)}",
            }
        )
    return jsonify({"outputs": items, "output_dir": str(OUTPUT_DIR)})


@app.get("/api/outputs/<path:filename>")
def api_download_output(filename: str):
    target = (OUTPUT_DIR / filename).resolve()
    if OUTPUT_DIR.resolve() not in target.parents or not target.is_file():
        return jsonify({"error": "File not found."}), 404
    as_attachment = request.args.get("download") == "1"
    return send_file(target, as_attachment=as_attachment, conditional=True)


@app.delete("/api/outputs/<path:filename>")
def api_delete_output(filename: str):
    target = (OUTPUT_DIR / filename).resolve()
    if OUTPUT_DIR.resolve() not in target.parents or not target.is_file():
        return jsonify({"error": "File not found."}), 404
    target.unlink()
    return jsonify({"ok": True})


@app.post("/api/reveal")
def api_reveal():
    if sys.platform != "darwin":
        return jsonify({"error": "Finder reveal is only supported on macOS."}), 400
    body = request.get_json(silent=True) or {}
    filename = str(body.get("filename") or "").strip()
    if filename:
        target = (OUTPUT_DIR / filename).resolve()
        if OUTPUT_DIR.resolve() not in target.parents or not target.exists():
            return jsonify({"error": "File not found."}), 404
        subprocess.Popen(["open", "-R", str(target)])
    else:
        subprocess.Popen(["open", str(OUTPUT_DIR)])
    return jsonify({"ok": True})


def main() -> None:
    port = int(os.environ.get("PORT", "5080"))
    print(f"CIA to MP4 Converter running at http://127.0.0.1:{port}")
    print(f"Output directory: {OUTPUT_DIR}")
    app.run(host="127.0.0.1", port=port, debug=False, threaded=True)


if __name__ == "__main__":
    main()
