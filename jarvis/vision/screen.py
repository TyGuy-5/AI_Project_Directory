"""
Screen capture utility for J.A.R.V.I.S.
Captures the user's macOS display silently and provides downsampled/base64 representations.
"""

import base64
import io
import subprocess
from pathlib import Path
from PIL import Image


def capture_screen(output_path: Path | str | None = None, max_dim: int = 1280) -> Path:
    """
    Capture the macOS screen silently using native `screencapture`.
    Compresses and resizes the image to keep memory low and inference fast.
    """
    if output_path is None:
        target = Path("/tmp/jarvis_screen.jpg")
    else:
        target = Path(output_path)

    raw_png = Path("/tmp/jarvis_screen_raw.png")

    try:
        # -x: do not play sound
        # -t png: capture in PNG
        subprocess.run(
            ["/usr/sbin/screencapture", "-x", "-t", "png", str(raw_png)],
            check=True,
            capture_output=True,
        )

        if not raw_png.exists():
            raise FileNotFoundError("Screen capture output file was not created.")

        # Open and downsample to avoid multi-megabyte payloads
        with Image.open(raw_png) as img:
            img = img.convert("RGB")
            w, h = img.size
            if max(w, h) > max_dim:
                scale = max_dim / max(w, h)
                new_size = (int(w * scale), int(h * scale))
                img = img.resize(new_size, Image.Resampling.LANCZOS)
            
            target.parent.mkdir(parents=True, exist_ok=True)
            img.save(str(target), "JPEG", quality=85, optimize=True)

        return target
    finally:
        if raw_png.exists():
            try:
                raw_png.unlink()
            except OSError:
                pass


def capture_screen_base64(max_dim: int = 1280) -> str:
    """Capture screen and return base64-encoded JPEG string."""
    path = capture_screen(max_dim=max_dim)
    with open(path, "rb") as f:
        data = f.read()
    return base64.b64encode(data).decode("utf-8")
