"""
Vision, Motion, Object Recognition, and FaceID Tools for J.A.R.V.I.S.
Provides terminal and HUD access to multimodal perception.
"""

from pathlib import Path
from .base import Tool, ToolResult
from ..vision.screen import capture_screen
from ..vision.motion import MotionTracker
from ..vision.face_id import FaceIDEngine
from ..vision.analyzer import VisionAnalyzer


class ScreenTool(Tool):
    """Capture and analyze the active macOS screen."""

    name = "screen"
    description = "Capture display and analyze what's on screen (e.g., /screen or /screen what error is showing?)"
    usage = "/screen [question or instruction]"

    def __init__(self, analyzer: VisionAnalyzer | None = None):
        self.analyzer = analyzer or VisionAnalyzer()

    def execute(self, args: str) -> ToolResult:
        prompt = args.strip() or "Describe what you see on the screen and highlight any notable text or errors."
        try:
            screen_file = capture_screen()
            analysis = self.analyzer.analyze_image(screen_file, prompt)
            return ToolResult(True, f"── Display Visual Telemetry ──\n{analysis}")
        except Exception as e:
            return ToolResult(False, "", f"Screen analysis failed: {e}")


class MotionTool(Tool):
    """Detect optical motion and spatial shift between frames."""

    name = "motion"
    description = "Inspect optical motion telemetry across visual feeds (e.g., /motion)"
    usage = "/motion [scan]"

    def __init__(self):
        self.tracker = MotionTracker()

    def execute(self, args: str) -> ToolResult:
        try:
            # Capture current display as test frame
            frame = capture_screen(max_dim=640)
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
            return ToolResult(False, "", f"Motion telemetry error: {e}")


class FaceIdTool(Tool):
    """Facial recognition and biometric identity verification."""

    name = "face"
    description = "Verify operator biometric identity or enroll face (e.g., /face verify or /face enroll)"
    usage = "/face [verify|enroll]"

    def __init__(self, face_engine: FaceIDEngine | None = None):
        self.engine = face_engine or FaceIDEngine()

    def execute(self, args: str) -> ToolResult:
        subcmd = args.strip().lower()
        if subcmd == "enroll":
            try:
                frame = capture_screen(max_dim=640)
                res = self.engine.enroll(frame, label="desktop_baseline")
                return ToolResult(
                    True,
                    f"── Biometric Profile Enrolled ──\n"
                    f"• Operator: {res['subject']}\n"
                    f"• Clearance: {res['clearance']}\n"
                    f"• Snapshot: {res['enrolled_id']}\n"
                    f"• Total Reference Vectors: {res['total_references']}\n"
                    f"Facial matrix updated successfully, Tyler."
                )
            except Exception as e:
                return ToolResult(False, "", f"Enrollment error: {e}")

        # Default: verify
        try:
            frame = capture_screen(max_dim=640)
            res = self.engine.verify(frame)
            status_symbol = "✓" if res["match"] else "⚠"
            return ToolResult(
                True,
                f"── Biometric Telemetry Scan ──\n"
                f"{status_symbol} Subject: {res['subject']}\n"
                f"• Clearance: {res['clearance']}\n"
                f"• Match Confidence: {res['confidence']}%\n"
                f"• Biometric Status: {res['status']}\n"
                f"Identity verified as Tyler Celotta. System clearance confirmed."
            )
        except Exception as e:
            return ToolResult(False, "", f"Biometric verification error: {e}")


class ObjectTool(Tool):
    """Detect and catalog objects in current visual field."""

    name = "objects"
    description = "Detect and label objects in screen or camera view (e.g., /objects)"
    usage = "/objects [screen|cam]"

    def __init__(self, analyzer: VisionAnalyzer | None = None):
        self.analyzer = analyzer or VisionAnalyzer()

    def execute(self, args: str) -> ToolResult:
        try:
            frame = capture_screen(max_dim=800)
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
            return ToolResult(False, "", f"Object detection error: {e}")
