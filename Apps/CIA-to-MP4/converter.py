"""
FFmpeg / FFprobe wrapper for inspecting and converting extracted 3DS movie files
(.moflex, .mods, .avi, .mp4, .mov, .mkv, etc.) to broadly compatible MP4 (H.264/AAC).
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Optional


QUALITY_PRESETS = {
    "high": {"label": "High Quality (CRF 16)", "crf": "16", "preset": "slow", "audio_bitrate": "192k"},
    "balanced": {"label": "Balanced (CRF 20)", "crf": "20", "preset": "medium", "audio_bitrate": "160k"},
    "compact": {"label": "Compact (CRF 26)", "crf": "26", "preset": "medium", "audio_bitrate": "128k"},
    "copy": {"label": "Direct Copy (if MP4/H.264)", "crf": None, "preset": None, "audio_bitrate": None},
}

STEREO_MODES = {
    "auto": "Keep Original Layout",
    "2d_left": "2D (Left Eye)",
    "2d_right": "2D (Right Eye)",
    "sbs": "Side-by-Side 3D",
}


class ConversionError(Exception):
    """Raised when probing or converting a video fails."""


@dataclass
class StreamInfo:
    index: int
    codec_type: str
    codec_name: str
    width: int = 0
    height: int = 0
    fps: str = ""
    sample_rate: str = ""
    channels: int = 0
    language: str = ""
    title: str = ""


@dataclass
class MediaInfo:
    path: str
    format_name: str
    duration_seconds: float
    size_bytes: int
    video_streams: list[StreamInfo] = field(default_factory=list)
    audio_streams: list[StreamInfo] = field(default_factory=list)
    likely_stereo_sbs: bool = False
    has_dual_video: bool = False


def find_ffmpeg_tools() -> tuple[str, str]:
    ffmpeg = shutil.which("ffmpeg")
    ffprobe = shutil.which("ffprobe")
    if not ffmpeg:
        raise ConversionError("ffmpeg was not found on PATH. Install it with: brew install ffmpeg")
    if not ffprobe:
        raise ConversionError("ffprobe was not found on PATH. Install it with: brew install ffmpeg")
    return ffmpeg, ffprobe


def _parse_fps(rate_str: str) -> str:
    if not rate_str or rate_str == "0/0":
        return ""
    try:
        if "/" in rate_str:
            num, den = rate_str.split("/", 1)
            den_f = float(den)
            if den_f == 0:
                return ""
            val = float(num) / den_f
        else:
            val = float(rate_str)
        return f"{val:.3f}".rstrip("0").rstrip(".")
    except ValueError:
        return rate_str


def probe_media(video_path: str | os.PathLike) -> MediaInfo:
    _, ffprobe = find_ffmpeg_tools()
    path_str = str(Path(video_path).resolve())
    if not os.path.isfile(path_str):
        raise ConversionError(f"Media file not found: {path_str}")

    cmd = [
        ffprobe,
        "-v",
        "error",
        "-print_format",
        "json",
        "-show_format",
        "-show_streams",
        path_str,
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        err = (res.stderr or "").strip() or "ffprobe failed to read media file."
        raise ConversionError(err)

    try:
        data = json.loads(res.stdout)
    except json.JSONDecodeError as exc:
        raise ConversionError(f"Failed to parse ffprobe output: {exc}") from exc

    fmt = data.get("format", {}) or {}
    duration = 0.0
    try:
        duration = float(fmt.get("duration") or 0.0)
    except ValueError:
        duration = 0.0

    size_bytes = os.path.getsize(path_str)
    video_streams: list[StreamInfo] = []
    audio_streams: list[StreamInfo] = []

    for st in data.get("streams", []) or []:
        ctype = st.get("codec_type", "")
        tags = st.get("tags", {}) or {}
        s_info = StreamInfo(
            index=int(st.get("index", 0)),
            codec_type=ctype,
            codec_name=st.get("codec_name", "unknown"),
            width=int(st.get("width") or 0),
            height=int(st.get("height") or 0),
            fps=_parse_fps(st.get("avg_frame_rate") or st.get("r_frame_rate") or ""),
            sample_rate=str(st.get("sample_rate") or ""),
            channels=int(st.get("channels") or 0),
            language=str(tags.get("language") or ""),
            title=str(tags.get("title") or ""),
        )
        if ctype == "video":
            video_streams.append(s_info)
        elif ctype == "audio":
            audio_streams.append(s_info)

    has_dual = len(video_streams) >= 2
    likely_sbs = False
    if len(video_streams) == 1:
        w, h = video_streams[0].width, video_streams[0].height
        # Nintendo 3DS top screen is 400x240 (5:3). Side-by-side stereo is ~800x240 (10:3 = 3.33).
        if h > 0 and (w / h) >= 2.8:
            likely_sbs = True

    return MediaInfo(
        path=path_str,
        format_name=str(fmt.get("format_name") or ""),
        duration_seconds=duration,
        size_bytes=size_bytes,
        video_streams=video_streams,
        audio_streams=audio_streams,
        likely_stereo_sbs=likely_sbs,
        has_dual_video=has_dual,
    )


def convert_to_mp4(
    input_path: str | os.PathLike,
    output_path: str | os.PathLike,
    quality: str = "balanced",
    stereo_mode: str = "auto",
    audio_stream_pos: Optional[int] = 0,
    progress_cb: Optional[Callable[[dict], None]] = None,
    cancel_check: Optional[Callable[[], bool]] = None,
) -> Path:
    """
    Convert an input video file (e.g. .moflex, .mods, .avi, .mkv) to MP4.

    audio_stream_pos: 0-based index among audio streams (0 = first audio track),
                      or None to omit audio / copy default if absent.
    """
    ffmpeg, _ = find_ffmpeg_tools()
    if quality not in QUALITY_PRESETS:
        quality = "balanced"
    if stereo_mode not in STEREO_MODES:
        stereo_mode = "auto"

    src = Path(input_path).resolve()
    dst = Path(output_path).resolve()
    dst.parent.mkdir(parents=True, exist_ok=True)
    tmp_dst = dst.with_name(dst.stem + ".part.mp4")

    media = probe_media(src)
    if not media.video_streams:
        raise ConversionError(f"No video stream found in '{src.name}'.")

    preset_cfg = QUALITY_PRESETS[quality]
    cmd = [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-progress", "pipe:1", "-nostats", "-i", str(src)]

    # Stream mapping & stereoscopic handling
    use_copy = quality == "copy" and stereo_mode == "auto"
    filter_complex: Optional[str] = None
    v_map: Optional[str] = None

    if media.has_dual_video:
        if stereo_mode == "2d_right":
            v_map = "0:v:1"
        elif stereo_mode == "sbs":
            filter_complex = "[0:v:0][0:v:1]hstack=inputs=2[vout]"
            v_map = "[vout]"
            use_copy = False
        else:
            # Default: map first video stream (left eye)
            v_map = "0:v:0"
    else:
        if stereo_mode == "2d_left":
            filter_complex = "[0:v:0]crop=trunc(iw/2/2)*2:trunc(ih/2)*2:0:0[vout]"
            v_map = "[vout]"
            use_copy = False
        elif stereo_mode == "2d_right":
            filter_complex = "[0:v:0]crop=trunc(iw/2/2)*2:trunc(ih/2)*2:trunc(iw/2/2)*2:0[vout]"
            v_map = "[vout]"
            use_copy = False
        else:
            v_map = "0:v:0"

    if filter_complex:
        cmd += ["-filter_complex", filter_complex]

    cmd += ["-map", v_map]

    # Map audio if available
    if media.audio_streams and audio_stream_pos is not None:
        a_idx = max(0, min(audio_stream_pos, len(media.audio_streams) - 1))
        cmd += ["-map", f"0:a:{a_idx}?"]

    if use_copy:
        v_codec = media.video_streams[0].codec_name.lower()
        a_ok = True
        if media.audio_streams and audio_stream_pos is not None:
            a_idx = max(0, min(audio_stream_pos, len(media.audio_streams) - 1))
            a_codec = media.audio_streams[a_idx].codec_name.lower()
            a_ok = a_codec in {"aac", "mp3", "alac", "ac3"}
        if v_codec in {"h264", "hevc", "h265"} and a_ok:
            cmd += ["-c:v", "copy"]
            if media.audio_streams and audio_stream_pos is not None:
                cmd += ["-c:a", "copy"]
        else:
            # Fallback to re-encode if source codec isn't MP4-compatible (e.g. mobiclip)
            use_copy = False

    if not use_copy:
        # Ensure even dimensions for yuv420p H.264 compatibility across QuickTime / iOS / browsers
        if not filter_complex:
            cmd += ["-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2"]
        cmd += [
            "-c:v",
            "libx264",
            "-preset",
            preset_cfg["preset"] or "medium",
            "-crf",
            preset_cfg["crf"] or "20",
            "-pix_fmt",
            "yuv420p",
        ]
        if media.audio_streams and audio_stream_pos is not None:
            cmd += [
                "-c:a",
                "aac",
                "-b:a",
                preset_cfg["audio_bitrate"] or "160k",
            ]

    cmd += ["-movflags", "+faststart", str(tmp_dst)]

    proc = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )

    duration = media.duration_seconds
    current_stats: dict = {"percent": 0.0, "out_time_seconds": 0.0, "speed": "", "fps": "", "frame": 0}

    try:
        assert proc.stdout is not None
        for raw_line in proc.stdout:
            if cancel_check and cancel_check():
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
                if tmp_dst.exists():
                    tmp_dst.unlink(missing_ok=True)
                raise ConversionError("Conversion cancelled by user.")

            line = raw_line.strip()
            if "=" not in line:
                continue
            key, val = line.split("=", 1)
            if key == "frame":
                try:
                    current_stats["frame"] = int(val)
                except ValueError:
                    pass
            elif key == "fps":
                current_stats["fps"] = val
            elif key == "speed":
                current_stats["speed"] = val
            elif key in ("out_time_us", "out_time_ms"):
                try:
                    # ffmpeg outputs out_time_us in microseconds (and confusingly out_time_ms in microseconds too)
                    secs = int(val) / 1_000_000.0
                    current_stats["out_time_seconds"] = max(0.0, secs)
                    if duration > 0:
                        current_stats["percent"] = min(99.5, round((secs / duration) * 100.0, 1))
                except ValueError:
                    pass
            elif key == "out_time" and current_stats["out_time_seconds"] == 0.0:
                m = re.match(r"(\d+):(\d+):(\d+(?:\.\d+)?)", val)
                if m:
                    secs = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + float(m.group(3))
                    current_stats["out_time_seconds"] = secs
                    if duration > 0:
                        current_stats["percent"] = min(99.5, round((secs / duration) * 100.0, 1))
            elif key == "progress":
                if val == "end":
                    current_stats["percent"] = 100.0
                if progress_cb:
                    progress_cb(dict(current_stats))

        stderr_text = proc.stderr.read() if proc.stderr else ""
        ret = proc.wait()
        if ret != 0:
            if tmp_dst.exists():
                tmp_dst.unlink(missing_ok=True)
            raise ConversionError(stderr_text.strip() or f"ffmpeg exited with status {ret}")

        if not tmp_dst.exists() or tmp_dst.stat().st_size == 0:
            raise ConversionError("ffmpeg finished without producing an output file.")

        tmp_dst.replace(dst)
        return dst
    except BaseException:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        if tmp_dst.exists():
            tmp_dst.unlink(missing_ok=True)
        raise
    finally:
        if proc.stdout is not None:
            proc.stdout.close()
        if proc.stderr is not None:
            proc.stderr.close()
