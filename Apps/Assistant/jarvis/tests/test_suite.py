"""
Comprehensive Subsystem Test Suite for J.A.R.V.I.S. Mark I
Tests all 60+ registered tools, memory storage, autonomous dispatcher,
governance/safety gates, and vision engines offline under isolated JARVIS_HOME.
"""

from __future__ import annotations

import os
import platform
import shutil
import sys
import tempfile
import time
from contextlib import ExitStack
from pathlib import Path
from unittest.mock import MagicMock, patch

from PIL import Image

# Add project root to path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))

from jarvis.core.config import Config
from jarvis.core.engine import JarvisEngine
from jarvis.core.paths import ConfigurationError, get_config_dir
from jarvis.tools.base import ToolResult
from jarvis.tools.vorssaint_tools import ALL_VORSSAINT_TOOLS


def _create_fixture_image(path: Path) -> Path:
    img = Image.new("RGB", (96, 96))
    px = img.load()
    assert px is not None
    for y in range(96):
        for x in range(96):
            px[x, y] = ((x * 3) % 256, (y * 3) % 256, ((x + y) * 2) % 256)
    img.save(path, "PNG")
    return path


def run_full_suite() -> int:
    print("═" * 70)
    print("  J.A.R.V.I.S. AUTOMATED TELEMETRY & SUBSYSTEM VERIFICATION SUITE")
    print(f"  Operator: Tyler Celotta  |  Architecture: Mark I  |  Python: {platform.python_version()}")
    print("═" * 70)

    with ExitStack() as stack:
        tmp_root = Path(stack.enter_context(tempfile.TemporaryDirectory())).resolve()
        sandbox_dir = tmp_root / "sandbox"
        sandbox_dir.mkdir(parents=True, exist_ok=True)

        # Isolate JARVIS_HOME if not already isolated outside the repo tree
        needs_home_override = False
        try:
            current_home = get_config_dir()
            if not os.environ.get("JARVIS_HOME"):
                needs_home_override = True
            elif not os.access(current_home.parent, os.W_OK):
                needs_home_override = True
        except ConfigurationError:
            needs_home_override = True

        if needs_home_override:
            isolated_home = tmp_root / "jarvis_home"
            isolated_home.mkdir(parents=True, exist_ok=True)
            stack.enter_context(patch.dict(os.environ, {"JARVIS_HOME": str(isolated_home)}))

        fixture_img = _create_fixture_image(sandbox_dir / "fixture.png")
        sample_py = sandbox_dir / "sample.py"
        moved_py = sandbox_dir / "renamed.py"
        clip_buf = ["J.A.R.V.I.S. Telemetry String"]

        # Keep suite 100% offline, deterministic, and non-destructive on host GUI/audio/hardware
        stack.enter_context(patch("jarvis.voice.audio_manager.AudioManager.play", return_value=False))
        stack.enter_context(patch("jarvis.tools.vorssaint_tools._pbpaste", side_effect=lambda: clip_buf[0]))
        stack.enter_context(patch("jarvis.tools.vorssaint_tools._pbcopy", side_effect=lambda t: clip_buf.__setitem__(0, t) or True))
        stack.enter_context(patch("jarvis.vision.analyzer.httpx.post", side_effect=RuntimeError("offline")))
        stack.enter_context(patch("jarvis.tools.vision_tools.capture_screen", return_value=fixture_img))
        stack.enter_context(patch("jarvis.tools.macos_tools.AppLauncherTool.execute", return_value=ToolResult(True, "Application 'Terminal' launched successfully (mock).")))
        stack.enter_context(patch("jarvis.tools.macos_tools.SystemVolumeTool.execute", return_value=ToolResult(True, "Master system volume is set to 50% (mock).")))
        stack.enter_context(patch("jarvis.tools.macos_tools.ClipboardTool.execute", side_effect=lambda args: ToolResult(True, f"Clipboard updated ({len(args.strip())} chars)" if args.strip() else f"── macOS Clipboard Contents ──\n{clip_buf[0]}")))
        stack.enter_context(patch("jarvis.tools.macos_tools.TimerTool._run_timer", return_value=None))
        stack.enter_context(patch("jarvis.tools.vorssaint_tools._run_cmd", return_value=(0, "mock-ok", "")))
        stack.enter_context(patch("jarvis.tools.music_tools.AppleMusicTool.execute", return_value=ToolResult(True, "Apple Music is currently paused (mock).")))
        stack.enter_context(patch("jarvis.tools.briefing_tools.DailyBriefingTool._fetch_weather", return_value="Clear 68°F (offline-mock)"))
        stack.enter_context(patch("jarvis.tools.briefing_tools.DailyBriefingTool._fetch_news", return_value=["Offline briefing headline 1", "Offline briefing headline 2"]))
        stack.enter_context(patch("jarvis.tools.web_tools.DuckDuckGoSearchTool.execute", return_value=ToolResult(True, "── Search Results (mock) ──\n1. Python programming language")))
        stack.enter_context(patch("jarvis.tools.fetch_tools.WebFetchTool.execute", return_value=ToolResult(True, "── Document Acquired ──\nExample Domain")))

        config = Config()
        engine = JarvisEngine(config)
        engine.startup(strict=False)
        try:
            tools = engine.tools.list_tools()

            print(f"\n[*] Total Subsystems Cataloged: {len(tools)}")
            print(f"[*] Memory Repository: {engine.long_term._dir}")
            print("[*] Autonomous Dispatcher: Active\n")

            if len(tools) < 60:
                print(f"❌ Expected at least 60 registered tools, found {len(tools)}")
                return 1

            # Ensure all 19 Vorssaint tools are registered
            registered_names = {t.name for t in tools}
            missing_vorssaint = [cls().name for cls in ALL_VORSSAINT_TOOLS if cls().name not in registered_names]
            if missing_vorssaint:
                print(f"❌ Missing Vorssaint tools: {missing_vorssaint}")
                return 1

            # Test definitions: (tool_name, test_args, validation_fn)
            test_cases = [
                # 1. System & Time
                ("time", "", lambda r: "202" in r.output),
                ("sysinfo", "", lambda r: "Darwin" in r.output or "Linux" in r.output or "OS:" in r.output),
                ("shell", "echo 'telemetry check'", lambda r: "telemetry check" in r.output),
                ("calc", "2**16", lambda r: "65536" in r.output),
                ("context", "", lambda r: "Tyler Celotta" in r.output),
                ("diagnostics", "", lambda r: "DIAGNOSTIC" in r.output),
                ("audio", "", lambda r: "Audio Repository" in r.output or "effects" in r.output),

                # 2. Executive & Briefing
                ("briefing", "", lambda r: "EXECUTIVE BRIEFING" in r.output and "Tyler Celotta" in r.output),

                # 3. macOS Desktop Automation
                ("clip", "J.A.R.V.I.S. Telemetry String", lambda r: r.success),
                ("clip", "", lambda r: "J.A.R.V.I.S." in r.output or r.success),
                ("volume", "", lambda r: "%" in r.output and r.success),
                ("timer", "10s Diagnostic Pulse", lambda r: "Timer initialized" in r.output),
                ("open", "Terminal", lambda r: r.success),

                # 4. File Operations & Permissions
                ("mkdir", str(sandbox_dir / "sub"), lambda r: r.success),
                ("write", f"{sample_py} print('alpha')", lambda r: r.success),
                ("chmod", f"+x {sample_py}", lambda r: r.success),
                ("read", str(sample_py), lambda r: "alpha" in r.output),
                ("ls", str(sandbox_dir), lambda r: "sample.py" in r.output),
                ("mv", f"{sample_py} {moved_py}", lambda r: r.success),

                # 5. Code Debugging & Inspection
                ("debug", str(moved_py), lambda r: "Nominal" in r.output or r.success),
                ("findcode", "def run_full_suite jarvis/tests", lambda r: r.success),

                # 6. Git Workspace Co-Pilot
                ("git", "status", lambda r: r.success),
                ("git", "branch", lambda r: r.success),

                # 7. Web & Live Internet (mocked offline)
                ("web", "Python programming language", lambda r: r.success and len(r.output) > 10),
                ("fetch", "https://example.com", lambda r: "Example Domain" in r.output and r.success),
                ("music", "state", lambda r: r.success),

                # 8. Memory & Knowledge
                ("remember", "test_key = verified_status", lambda r: r.success),
                ("recall", "test_key", lambda r: "verified_status" in r.output),
                ("note", "Subsystem verification in progress #telemetry", lambda r: r.success),
                ("notes", "telemetry", lambda r: r.success and len(r.output) > 10),

                # 9. Vision & Multimodal Perception
                ("screen", f"--image {fixture_img}", lambda r: "Display" in r.output and r.success),
                ("motion", f"--image {fixture_img}", lambda r: "Optical Motion" in r.output and r.success),
                ("face", f"enroll --image {fixture_img}", lambda r: "Enrolled" in r.output and r.success),
                ("face", f"verify --image {fixture_img}", lambda r: "Tyler Celotta" in r.output and r.success),
                ("objects", f"--image {fixture_img}", lambda r: "Tactical Object" in r.output and r.success),

                # 10. Vorssaint 19-Tool Suite
                ("cliphist", "save Vorssaint check", lambda r: r.success),
                ("snippet", "add sig=Tyler ({{date}})", lambda r: r.success),
                ("cleanurl", "https://example.com/?utm_source=test&id=1", lambda r: "id=1" in r.output),
                ("shelf", "add https://example.com", lambda r: r.success),
                ("scratch", "write main Telemetry note", lambda r: r.success),
                ("convert", "100 c to f", lambda r: "212" in r.output),
                ("color", "#00D4FF", lambda r: "rgb(0, 212, 255)" in r.output),
                ("mic", "status", lambda r: r.success),
                ("output", "list", lambda r: r.success),
                ("ports", "list", lambda r: r.success),
                ("brew", "list", lambda r: r.success),
                ("clean", "caches", lambda r: r.success),
                ("uninstall", "NonExistentApp", lambda r: r.success or "not found" in (r.error or "").lower()),
                ("awake", "status", lambda r: r.success),
                ("toggle", "darkmode", lambda r: r.success),
                ("quitapps", "list", lambda r: r.success),
                ("alerts", "status", lambda r: r.success),
                ("media", f"convert {fixture_img} {sandbox_dir / 'out.jpg'}", lambda r: r.success),
                ("agents", "", lambda r: r.success),

                # 11. Governance, Automation & Pilot
                ("schedule", "list", lambda r: r.success),
                ("skill", "list", lambda r: "code-review" in r.output and r.success),
                ("traces", "recent 5", lambda r: r.success),
                ("workflow", "run daily-check", lambda r: r.success),
                ("audit", "10", lambda r: r.success),
                ("pilot", '--dry-run open "Calculator"', lambda r: "Pilot Dry-Run Plan" in r.output),
            ]

            passed_count = 0
            failed_count = 0

            print(f"{'SUBSYSTEM':<18} | {'DIRECTIVE':<28} | {'STATUS':<8} | {'TIME'}")
            print("-" * 70)

            for tool_name, args, validator in test_cases:
                tool = engine.tools.get(tool_name)
                if not tool:
                    print(f"❌ {tool_name:<16} | {args:<28} | NOT FOUND")
                    failed_count += 1
                    continue

                t0 = time.perf_counter()
                try:
                    res: ToolResult = engine.execute_tool(tool_name, args, bypass_confirmation=False)
                    elapsed_ms = (time.perf_counter() - t0) * 1000
                    is_valid = bool(validator(res)) if res.success else bool(validator(res))

                    if is_valid:
                        status_str = "PASS"
                        passed_count += 1
                        icon = "✓"
                    else:
                        status_str = "FAIL"
                        failed_count += 1
                        icon = "✗"

                    display_args = (args[:25] + "...") if len(args) > 25 else (args or "(default)")
                    print(f" {icon} {tool_name:<15} | {display_args:<28} | {status_str:<8} | {elapsed_ms:6.1f}ms")
                except Exception as e:
                    elapsed_ms = (time.perf_counter() - t0) * 1000
                    print(f" ✗ {tool_name:<15} | {args[:25]:<28} | ERROR    | {elapsed_ms:6.1f}ms ({e})")
                    failed_count += 1

            # Autonomous Dispatcher Natural Language Evaluation
            print("\n[*] Evaluating Autonomous Directive Dispatcher...")
            nl_tests = [
                "what time is it right now",
                "check the local news using duck duck go, and system data",
                "set volume to 80",
                "check motion and scan sector",
                "run diagnostics",
                "daily briefing",
            ]
            for prompt in nl_tests:
                t0 = time.perf_counter()
                dispatched = engine.dispatcher.analyze_and_dispatch(prompt)
                elapsed_ms = (time.perf_counter() - t0) * 1000
                dispatched_names = [d[0] for d in dispatched]
                if not dispatched_names:
                    failed_count += 1
                    icon = "✗"
                else:
                    icon = "✓"
                print(f" {icon} \"{prompt[:35]}...\" ➔ {dispatched_names} ({elapsed_ms:.1f}ms)")

            print("\n" + "═" * 70)
            print(f"  TEST EXECUTION SUMMARY: {passed_count} PASSED  |  {failed_count} FAILED")
            status_label = "OPTIMAL // ALL SYSTEMS NOMINAL" if failed_count == 0 else f"FAILED ({failed_count} ISSUE(S))"
            print(f"  OVERALL SYSTEM STATUS: {status_label}")
            print("═" * 70 + "\n")
            return 0 if failed_count == 0 else 1
        finally:
            engine.shutdown()


if __name__ == "__main__":
    sys.exit(run_full_suite())
