"""
Screen capture utility for J.A.R.V.I.S.
Captures the user's macOS display silently using `get_cache_dir()` + `tempfile` cleanup.
"""

from __future__ import annotations

import base64
import platform
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

from ..core.paths import get_cache_dir


def capture_screen(output_path: Path | str | None = None, max_dim: int = 1280) -> Path:
    """
    Capture the macOS screen silently using native `screencapture`.
    Writes only to `output_path` or inside `get_cache_dir()`, and cleans up raw temp files.
    """
    cache_dir = get_cache_dir()
    cache_dir.mkdir(parents=True, exist_ok=True)

    if output_path is None:
        target = cache_dir / "jarvis_screen.jpg"
    else:
        target = Path(output_path)

    if platform.system() != "Darwin" or not Path("/usr/sbin/screencapture").exists():
        if not shutil.which("screencapture"):
            raise RuntimeError("macOS 'screencapture' utility is unavailable on this host.")
        screencapture_bin = shutil.which("screencapture") or "/usr/sbin/screencapture"
    else:
        screencapture_bin = "/usr/sbin/screencapture"

    fd, raw_name = tempfile.mkstemp(prefix="jarvis_screen_raw_", suffix=".png", dir=str(cache_dir))
    raw_png = Path(raw_name)
    try:
        import os
        os.close(fd)
    except OSError:
        pass

    try:
        proc = subprocess.run(
            [screencapture_bin, "-x", "-t", "png", str(raw_png)],
            capture_output=True,
            text=True,
            timeout=10,
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "").strip()
            raise RuntimeError(
                f"Screen capture failed (exit {proc.returncode}): "
                f"{err or 'Screen Recording permission or GUI session unavailable'}"
            )

        if not raw_png.exists() or raw_png.stat().st_size == 0:
            raise FileNotFoundError(
                "Screen capture output file was not created (Screen Recording permission may be disabled)."
            )

        with Image.open(raw_png) as img:
            img = img.convert("RGB")
            w, h = img.size
            if max(w, h) > max_dim:
                scale = max_dim / max(w, h)
                new_size = (max(1, int(w * scale)), max(1, int(h * scale)))
                img = img.resize(new_size, Image.Resampling.LANCZOS)

            target.parent.mkdir(parents=True, exist_ok=True)
            img.save(str(target), "JPEG", quality=85, optimize=True)

        return target
    finally:
        raw_png.unlink(missing_ok=True)


def capture_screen_base64(max_dim: int = 1280) -> str:
    """Capture screen and return base64-encoded JPEG string."""
    cache_dir = get_cache_dir()
    cache_dir.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix="jarvis_b64_", suffix=".jpg", dir=str(cache_dir))
    tmp_path = Path(tmp_name)
    try:
        import os
        os.close(fd)
    except OSError:
        pass

    try:
        path = capture_screen(output_path=tmp_path, max_dim=max_dim)
        return base64.b64encode(path.read_bytes()).decode("utf-8")
    finally:
        tmp_path.unlink(missing_ok=True)
