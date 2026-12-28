"""GUI grounding & screenshot coordinate normalization for J.A.R.V.I.S.

Inspired by Roamies' ``pointing.mjs``:
- Detects models that output coordinates on a normalized 0–1000 grid
  (e.g. Qwen3-VL, Qwen3.5, Qwen3.6) instead of raw image pixels.
- Maps image/grid coordinates accurately back to screen points accounting for
  Retina scaling and capture bounds.
- Snaps loose bounding boxes onto the best-overlapping real UI control rect.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Sequence

_NORM1000_MODEL_RE = re.compile(r"\bqwen[\s_-]*(?:3(?:\.[56])?|2\.5)?[\s_-]*vl\b|\bqwen[\s_-]*3\.[56]\b", re.I)


@dataclass(frozen=True, slots=True)
class ShotMap:
    origin: tuple[float, float]
    sx: float
    sy: float
    size: tuple[int, int]
    scale: str  # "pixels" | "norm1000"


def detect_coord_scale(model_name: str | None) -> str:
    """Return ``'norm1000'`` for Qwen3-VL / Qwen3.5 / Qwen3.6 style models, else ``'pixels'``."""
    if model_name and _NORM1000_MODEL_RE.search(model_name):
        return "norm1000"
    return "pixels"


def shot_map(bounds: Sequence[float], img_w: int, img_h: int, scale: str = "pixels") -> ShotMap:
    """Build a coordinate map from screenshot/grid coordinates to screen points."""
    x, y, w, h = (float(bounds[0]), float(bounds[1]), float(bounds[2]), float(bounds[3]))
    gw, gh = (1000, 1000) if scale == "norm1000" else (max(1, int(img_w)), max(1, int(img_h)))
    return ShotMap(origin=(x, y), sx=w / gw, sy=h / gh, size=(gw, gh), scale=scale)


def shot_units(img_w: int, img_h: int, scale: str = "pixels", use: str = "draw or click") -> str:
    """Describe the coordinate space cleanly for LLM tool instructions."""
    if scale == "norm1000":
        return (
            f" ({img_w}×{img_h} px; for {use} give x, y on a 0–1000 grid over this image, "
            "not pixels: 0, 0 is its top-left corner and 1000, 1000 its bottom-right)"
        )
    return f" ({img_w}×{img_h} px; for {use} give x, y in this image's pixels)"


def shot_fits(bounds: Sequence[float], img_w: int, img_h: int, tolerance: float = 0.02) -> bool:
    """Return True iff the aspect ratio of the image matches the screen bounds."""
    _, _, w, h = bounds
    if w <= 0 or h <= 0 or img_w <= 0 or img_h <= 0:
        return False
    return abs((w / h) / (img_w / img_h) - 1.0) <= tolerance


def to_screen(mapping: ShotMap, x: float, y: float) -> tuple[int, int]:
    """Convert image/grid coordinates ``(x, y)`` into screen points."""
    return (
        round(mapping.origin[0] + float(x) * mapping.sx),
        round(mapping.origin[1] + float(y) * mapping.sy),
    )


def snap_rect(
    rect: Sequence[float],
    controls: Sequence[Sequence[float]],
    min_iou: float = 0.35,
) -> list[float] | None:
    """Snap a rough bounding box onto the best-matching UI control rectangle."""
    x, y, w, h = (float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3]))
    area = w * h
    if area <= 0:
        return None
    best: list[float] | None = None
    best_iou = min_iou
    for b in controls:
        if len(b) < 4 or b[2] <= 0 or b[3] <= 0:
            continue
        b_area = float(b[2]) * float(b[3])
        ratio = b_area / area
        if ratio < 0.4 or ratio > 2.5:
            continue
        ix = max(0.0, min(x + w, b[0] + b[2]) - max(x, b[0]))
        iy = max(0.0, min(y + h, b[1] + b[3]) - max(y, b[1]))
        inter = ix * iy
        iou = inter / (area + b_area - inter)
        if iou > best_iou:
            best_iou = iou
            best = [float(b[0]), float(b[1]), float(b[2]), float(b[3])]
    return best
