"""
J.A.R.V.I.S. Optical Motion Tracking Engine
Computes frame differencing, spatial motion vectors, and movement centroids
using high-performance NumPy matrix operations and Pillow.
"""

from pathlib import Path
from typing import Dict, Any, List, Tuple
import numpy as np
from PIL import Image


class MotionTracker:
    """
    Real-time optical motion tracker.
    Maintains a rolling background frame buffer and detects dynamic movement deltas.
    """

    def __init__(self, threshold: int = 25, min_area_ratio: float = 0.005):
        self.threshold = threshold
        self.min_area_ratio = min_area_ratio
        self._prev_frame: np.ndarray | None = None

    def process_frame(self, image: Image.Image | str | Path) -> Dict[str, Any]:
        """
        Analyze an image against the previous frame for motion delta.
        Returns motion percentage, movement regions (bounding boxes), and centroid.
        """
        if isinstance(image, (str, Path)):
            img = Image.open(image).convert("L")
        else:
            img = image.convert("L")

        # Downscale for microsecond processing
        img_small = img.resize((320, 240), Image.Resampling.BILINEAR)
        current = np.array(img_small, dtype=np.int16)

        if self._prev_frame is None:
            self._prev_frame = current
            return {
                "motion_detected": False,
                "delta_percentage": 0.0,
                "intensity": "Nominal / Baseline Established",
                "bounding_boxes": [],
                "centroid": None,
            }

        # Calculate absolute difference matrix
        diff = np.abs(current - self._prev_frame)
        motion_mask = diff > self.threshold
        motion_pixels = int(np.sum(motion_mask))
        total_pixels = motion_mask.size
        delta_ratio = motion_pixels / total_pixels

        self._prev_frame = current

        # Determine intensity label
        if delta_ratio > 0.20:
            intensity = "High Velocity / Sector Alert"
        elif delta_ratio > 0.05:
            intensity = "Moderate Activity Detected"
        elif delta_ratio > 0.005:
            intensity = "Minor Spatial Shift"
        else:
            intensity = "Quiescent / Static"

        # Find motion bounds
        boxes: List[Dict[str, int]] = []
        centroid: Tuple[int, int] | None = None

        if motion_pixels > (total_pixels * self.min_area_ratio):
            y_indices, x_indices = np.where(motion_mask)
            if len(x_indices) > 0 and len(y_indices) > 0:
                min_x, max_x = int(np.min(x_indices)), int(np.max(x_indices))
                min_y, max_y = int(np.min(y_indices)), int(np.max(y_indices))
                
                # Normalize to 0-100 coordinates
                boxes.append({
                    "x": int(min_x / 320 * 100),
                    "y": int(min_y / 240 * 100),
                    "width": int((max_x - min_x) / 320 * 100),
                    "height": int((max_y - min_y) / 240 * 100),
                })
                centroid = (
                    int(np.mean(x_indices) / 320 * 100),
                    int(np.mean(y_indices) / 240 * 100),
                )

        return {
            "motion_detected": delta_ratio > self.min_area_ratio,
            "delta_percentage": round(delta_ratio * 100, 2),
            "intensity": intensity,
            "bounding_boxes": boxes,
            "centroid": centroid,
        }

    def reset(self):
        """Reset baseline frame."""
        self._prev_frame = None
