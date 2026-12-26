"""
Vision, Motion, Object Recognition, and FaceID Tools for J.A.R.V.I.S.
Provides terminal and HUD access to multimodal perception with optional
fixture `image_path` support and graceful headless/TCC error handling.
"""

from __future__ import annotations

import os
import re
from pathlib import Path

from ..vision.analyzer import VisionAnalyzer
from ..vision.face_id import FaceIDEngine
from ..vision.motion import MotionTracker
from ..vision.screen import capture_screen
from .base import Tool, ToolResult


def _extract_image_flag(args: str, image_path: Path | str | None = None) -> tuple[str, Path | None]:
    """Extract optional `--image <path>` flag or explicit fixture path from args."""
    if image_path is not None:
        return args.strip(), Path(os.path.expanduser(str(image_path)))

    m = re.search(r'(?:^|\s)--image\s+(?:"([^"]+)"|\'([^\']+)\'|(\S+))', args)
    if m:
        raw_path = m.group(1) or m.group(2) or m.group(3)
        cleaned = (args[: m.start()] + " " + args[m.end() :]).strip()
        return cleaned, Path(os.path.expanduser(raw_path))

    return args.strip(), None


class ScreenTool(Tool):
    """Capture and analyze the active macOS screen (or an optional fixture image)."""

    name = "screen"
    description = "Capture display and analyze what's on screen (e.g., /screen or /screen --image img.png what is this?)"
    usage = "/screen [--image <path>] [question or instruction]"

    def __init__(self, analyzer: VisionAnalyzer | None = None):
        self.analyzer = analyzer or VisionAnalyzer()

    def execute(self, args: str, *, image_path: Path | str | None = None) -> ToolResult:
        cleaned, fixture = _extract_image_flag(args, image_path=image_path)
        prompt = cleaned or "Describe what you see on the screen and highlight any notable text or errors."
        try:
            screen_file = fixture if fixture is not None else capture_screen()
            if not Path(screen_file).exists():
                return ToolResult(False, "", f"Image file not found: {screen_file}")
            analysis = self.analyzer.analyze_image(screen_file, prompt)
            return ToolResult(True, f"── Display Visual Telemetry ──\n{analysis}")
        except Exception as e:
            return ToolResult(False, "", f"Screen analysis unavailable: {e}")


class MotionTool(Tool):
    """Detect optical motion and spatial shift between frames."""

    name = "motion"
    description = "Inspect optical motion telemetry across visual feeds (e.g., /motion [--image <path>])"
    usage = "/motion [scan] [--image <path>]"

    def __init__(self):
        self.tracker = MotionTracker()

    def execute(self, args: str, *, image_path: Path | str | None = None) -> ToolResult:
        cleaned, fixture = _extract_image_flag(args, image_path=image_path)
        if fixture is None and cleaned and Path(os.path.expanduser(cleaned)).is_file():
            fixture = Path(os.path.expanduser(cleaned))
        try:
            frame = fixture if fixture is not None else capture_screen(max_dim=640)
            if not Path(frame).exists():
                return ToolResult(False, "", f"Image file not found: {frame}")
            data = self.tracker.process_frame(frame)

            status = "ACTIVE MOTION" if data["motion_detected"] else "STATIC"
            lines = [
                "── Optical Motion Telemetry ──",
                f"• Status: {status}",
                f"• Delta Shift: {data['delta_percentage']}%",
                f"• Intensity: {data['intensity']}",
            ]
            if data["bounding_boxes"]:
                lines.append(f"• Active Sectors: {len(data['bounding_boxes'])} localized motion clusters")
                for i, box in enumerate(data["bounding_boxes"], 1):
                    lines.append(f"  [Cluster {i}] X:{box['x']}% Y:{box['y']}% W:{box['width']}% H:{box['height']}%")
            else:
                lines.append("• Spatial Grid: No anomalous kinetic disturbance detected.")

            return ToolResult(True, "\n".join(lines))
        except Exception as e:
            return ToolResult(False, "", f"Motion telemetry unavailable: {e}")


class FaceIdTool(Tool):
    """Facial recognition and biometric identity verification."""

    name = "face"
    description = "Verify operator biometric identity or enroll face (e.g., /face verify or /face enroll [--image <path>])"
    usage = "/face [verify|enroll] [--image <path>]"

    def __init__(self, face_engine: FaceIDEngine | None = None):
        self._face_engine = face_engine

    @property
    def engine(self) -> FaceIDEngine:
        if self._face_engine is None:
            self._face_engine = FaceIDEngine()
        return self._face_engine

    def execute(self, args: str, *, image_path: Path | str | None = None) -> ToolResult:
        cleaned, fixture = _extract_image_flag(args, image_path=image_path)
        subcmd = cleaned.lower()

        if subcmd == "enroll":
            try:
                frame = fixture if fixture is not None else capture_screen(max_dim=640)
                if not Path(frame).exists():
                    return ToolResult(False, "", f"Image file not found: {frame}")
                res = self.engine.enroll(frame, label="desktop_baseline")
                return ToolResult(
                    True,
                    f"── Biometric Profile Enrolled ──\n"
                    f"• Operator: {res['subject']}\n"
                    f"• Clearance: {res['clearance']}\n"
                    f"• Snapshot: {res['enrolled_id']}\n"
                    f"• Total Reference Vectors: {res['total_references']}\n"
                    f"Facial matrix updated successfully, Tyler.",
                )
            except Exception as e:
                return ToolResult(False, "", f"Enrollment unavailable: {e}")

        try:
            frame = fixture if fixture is not None else capture_screen(max_dim=640)
            if not Path(frame).exists():
                return ToolResult(False, "", f"Image file not found: {frame}")
            res = self.engine.verify(frame)
            status_symbol = "✓" if res["match"] else "⚠"
            return ToolResult(
                True,
                f"── Biometric Telemetry Scan ──\n"
                f"{status_symbol} Subject: {res['subject']}\n"
                f"• Clearance: {res['clearance']}\n"
                f"• Match Confidence: {res['confidence']}%\n"
                f"• Biometric Status: {res['status']}",
            )
        except Exception as e:
            return ToolResult(False, "", f"Biometric verification unavailable: {e}")


class ObjectTool(Tool):
    """Detect and catalog objects in current visual field."""

    name = "objects"
    description = "Detect and label objects in screen or camera view (e.g., /objects [--image <path>])"
    usage = "/objects [screen|cam] [--image <path>]"

    def __init__(self, analyzer: VisionAnalyzer | None = None):
        self.analyzer = analyzer or VisionAnalyzer()

    def execute(self, args: str, *, image_path: Path | str | None = None) -> ToolResult:
        _cleaned, fixture = _extract_image_flag(args, image_path=image_path)
        try:
            frame = fixture if fixture is not None else capture_screen(max_dim=800)
            if not Path(frame).exists():
                return ToolResult(False, "", f"Image file not found: {frame}")
            items = self.analyzer.detect_objects(frame)
            if not items:
                return ToolResult(True, "Visual scanner completed: No discrete objects isolated.")

            lines = ["── Tactical Object Recognition Telemetry ──"]
            for item in items:
                conf = item.get("confidence", 90.0)
                label = item.get("label", "Unknown Object")
                status = item.get("status", "Detected")
                lines.append(f"  [TARGET] {label:<28} | Conf: {conf}% | {status}")
            lines.append("Object catalog synchronized with spatial telemetry.")
            return ToolResult(True, "\n".join(lines))
        except Exception as e:
            return ToolResult(False, "", f"Object detection unavailable: {e}")
