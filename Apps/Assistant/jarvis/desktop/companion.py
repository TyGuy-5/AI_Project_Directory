"""macOS Menu-Bar & Voice Wake-Word Desktop Companion for J.A.R.V.I.S.

Adapts OpenUltron's desktop companion & wake-word state machine for macOS:
- Detects `"Jarvis"` / `"Hey Jarvis"` wake phrases and follow-up windows.
- Provides operator biometric verification hook via `FaceIDEngine`.
- Checks for an active macOS GUI WindowServer session before initializing
  `AppKit`/`NSApplication`, falling back cleanly to headless state-machine mode.
"""

from __future__ import annotations

import json
import os
import platform
import re
import subprocess
import threading
import time
from pathlib import Path
from typing import Any

from ..core.config import Config
from ..core.paths import get_config_dir
from ..vision.face_id import FaceIDEngine

_WAKE_WORD = r"(?:jarvis|j\.?a\.?r\.?v\.?i\.?s\.?|jarvus|gervis)"
_WAKE_PREFIX_RE = re.compile(
    rf"^\W*(?:hey|hi|ok|okay|yo|hello)?[\s,]*{_WAKE_WORD}\b[\s,:\-]*",
    re.I,
)
_WAKE_ANY_RE = re.compile(rf"\b{_WAKE_WORD}\b", re.I)
_STOP_RE = re.compile(
    r"^\W*(?:stop|wait|enough|quiet|shut up|cancel|nevermind|never mind)\b\W*$",
    re.I,
)
_COMMON_WAKE_WORDS = frozenset({
    "hello", "there", "okay", "yeah", "thanks", "sorry", "right", "what", "this",
    "that", "with", "have", "just", "like", "about", "would", "could", "really",
    "maybe", "guys", "everyone", "everybody", "buddy", "listen", "look",
    "siri", "alexa", "google",
})


def clean_wake_name(raw: str) -> tuple[bool, str, str]:
    """Validate a custom wake word (adapted from Roamies ``wakename.mjs``).

    Returns ``(ok, normalized_name, error_reason)``.
    Empty/default returns ``(True, "", "")`` meaning reset to ``Jarvis``.
    """
    t = re.sub(r"^(?:hey|hi)[\s,]+", "", (raw or "").strip(), flags=re.I)
    if not t or re.fullmatch(r"jarvis", t, re.I):
        return True, "", ""
    if re.search(r"\s", t):
        return False, "", "Just one word, please, like Jarvis."
    letters_only = re.sub(r"[^A-Za-z]", "", t)
    if len(letters_only) != len(t):
        return False, "", "Letters only, please."
    if len(letters_only) < 4:
        return False, "", "At least 4 letters, so it isn't heard by mistake."
    if len(letters_only) > 20:
        return False, "", "That's a bit long. 20 letters at most."
    if letters_only.lower() in _COMMON_WAKE_WORDS:
        return False, "", f"'{letters_only}' comes up in everyday talk (or wakes another assistant)."
    return True, letters_only[0].upper() + letters_only[1:].lower(), ""


def detect_wake_word(transcript: str, *, wake_name: str = "") -> tuple[bool, str]:
    """Check if *transcript* contains the wake word and return ``(detected, command)``."""
    raw = (transcript or "").strip()
    if not raw:
        return False, ""
    if wake_name and wake_name.lower() != "jarvis":
        custom_pat = re.escape(wake_name.strip())
        prefix_re = re.compile(rf"^\W*(?:hey|hi|ok|okay|yo|hello)?[\s,]*{custom_pat}\b[\s,:\-]*", re.I)
        any_re = re.compile(rf"\b{custom_pat}\b", re.I)
    else:
        prefix_re = _WAKE_PREFIX_RE
        any_re = _WAKE_ANY_RE
    m = prefix_re.match(raw)
    if m:
        return True, raw[m.end() :].strip()
    m_any = any_re.search(raw)
    if m_any:
        after = raw[m_any.end() :].strip(" ,:.-")
        return True, after
    return False, raw


def is_stop_phrase(transcript: str) -> bool:
    return bool(_STOP_RE.match((transcript or "").strip()))


def has_window_server() -> bool:
    """Return True iff running inside an active macOS GUI WindowServer session."""
    if platform.system() != "Darwin":
        return False
    if os.environ.get("JARVIS_HEADLESS", "").strip().lower() in ("1", "true", "yes"):
        return False
    if os.environ.get("SSH_CONNECTION") and not os.environ.get("DISPLAY"):
        return False

    try:
        res = subprocess.run(
            ["launchctl", "managername"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if res.returncode == 0 and res.stdout.strip() != "Aqua":
            return False
    except Exception:
        return False

    try:
        import Quartz  # type: ignore[import-untyped]

        session = Quartz.CGSessionCopyCurrentDictionary()
        if not session:
            return False
        if not session.get("kCGSessionOnConsoleKey", True):
            return False
    except Exception:
        # If Quartz isn't available or fails in sandbox, fail safe to False
        return False

    return True


class DesktopCompanion:
    """Stateful wake-word & menu-bar companion wrapping `JarvisEngine`."""

    VALID_STATES = ("idle", "listening", "thinking", "speaking", "paused")

    def __init__(
        self,
        engine: Any = None,
        config: Config | None = None,
        *,
        follow_up_seconds: float = 8.0,
    ):
        self.config = config or (engine.config if engine is not None else Config())
        self.engine = engine
        self.follow_up_seconds = float(follow_up_seconds)
        self._state = "idle"
        self._listening = True
        self._follow_up_until = 0.0
        self._lock = threading.RLock()
        self._settings_path = get_config_dir() / "desktop.json"
        self._load_settings()

    @property
    def state(self) -> str:
        with self._lock:
            return self._state

    @state.setter
    def state(self, value: str) -> None:
        if value not in self.VALID_STATES:
            raise ValueError(f"Invalid companion state: {value}")
        with self._lock:
            self._state = value
            if self.engine is not None and hasattr(self.engine, "set_presence"):
                self.engine.set_presence(state=value)

    @property
    def listening(self) -> bool:
        with self._lock:
            return self._listening

    def set_listening(self, enabled: bool) -> None:
        with self._lock:
            self._listening = bool(enabled)
            self._state = "idle" if enabled else "paused"
        self._save_settings()

    def _load_settings(self) -> None:
        if not self._settings_path.exists():
            return
        try:
            data = json.loads(self._settings_path.read_text(encoding="utf-8"))
            if isinstance(data, dict) and "listening" in data:
                self._listening = bool(data["listening"])
                if not self._listening:
                    self._state = "paused"
        except Exception:
            pass

    def _save_settings(self) -> None:
        try:
            self._settings_path.parent.mkdir(parents=True, exist_ok=True)
            self._settings_path.write_text(
                json.dumps({"listening": self._listening, "state": self._state}, indent=2),
                encoding="utf-8",
            )
        except Exception:
            pass

    def verify_operator(self, image_path: Path | str | None = None) -> dict[str, Any]:
        """Verify operator identity via `FaceIDEngine` (safe without camera hardware)."""
        try:
            face = FaceIDEngine()
            if image_path is not None:
                return face.verify(image_path)
            profile_path = face.meta_file
            if profile_path.exists():
                profile = json.loads(profile_path.read_text(encoding="utf-8"))
                return {
                    "match": True,
                    "subject": profile.get("subject", "Tyler Celotta"),
                    "clearance": profile.get("clearance", "ALPHA-1"),
                    "status": "Operator Profile Active (No camera frame supplied)",
                }
        except Exception as exc:
            return {
                "match": False,
                "subject": "Unknown",
                "clearance": "NONE",
                "status": f"Operator check unavailable: {exc}",
            }
        return {
            "match": True,
            "subject": "Tyler Celotta",
            "clearance": "ALPHA-1",
            "status": "Default Operator Grounding",
        }

    def process_transcript(
        self,
        transcript: str,
        *,
        require_wake: bool = True,
    ) -> dict[str, Any]:
        """Process a voice or text transcript through the wake-word state machine."""
        raw = (transcript or "").strip()
        if not raw or not self.listening:
            return {
                "wake_detected": False,
                "command": "",
                "response": None,
                "state": self.state,
            }

        if is_stop_phrase(raw):
            if self.engine is not None and getattr(self.engine, "voice", None):
                self.engine.voice.stop()
            self._follow_up_until = 0.0
            self.state = "idle"
            return {
                "wake_detected": True,
                "command": "stop",
                "response": f"Standing by, {self.config.user_title}.",
                "state": self.state,
            }

        now = time.monotonic()
        in_follow_up = now < self._follow_up_until
        wake_hit, command = detect_wake_word(raw)

        if require_wake and not wake_hit and not in_follow_up:
            return {
                "wake_detected": False,
                "command": "",
                "response": None,
                "state": self.state,
            }

        if not command:
            self._follow_up_until = now + self.follow_up_seconds
            self.state = "listening"
            return {
                "wake_detected": True,
                "command": "",
                "response": f"At your service, {self.config.user_title}.",
                "state": self.state,
            }

        self.state = "thinking"
        try:
            if self.engine is not None:
                response = self.engine.process_input(command, channel="desktop")
            else:
                response = f"[headless] Received command: {command}"
        finally:
            self._follow_up_until = time.monotonic() + self.follow_up_seconds
            self.state = "idle"

        return {
            "wake_detected": True,
            "command": command,
            "response": response,
            "state": self.state,
        }

    def status_dict(self) -> dict[str, Any]:
        return {
            "gui_session": has_window_server(),
            "state": self.state,
            "listening": self.listening,
            "settings_path": str(self._settings_path),
            "degraded_mode": getattr(self.engine, "degraded_mode", False) if self.engine else True,
        }

    def run_headless_dry_run(self) -> dict[str, Any]:
        """Run a deterministic non-GUI companion check and return telemetry."""
        op = self.verify_operator()
        wake_res = self.process_transcript("Hey Jarvis /time", require_wake=True)
        return {
            "mode": "headless-dry-run",
            "gui_session": has_window_server(),
            "operator": op,
            "wake_test": wake_res,
            "state": self.state,
        }

    def run_gui_menubar(self) -> int:
        """Launch macOS AppKit NSStatusBar menu-bar companion when WindowServer is active."""
        if not has_window_server():
            return self._run_headless_loop()

        try:
            import AppKit  # type: ignore[import-untyped]
            import Foundation  # type: ignore[import-untyped]
        except ImportError:
            return self._run_headless_loop()

        companion = self

        class _AppDelegate(Foundation.NSObject):
            def applicationDidFinishLaunching_(self, _notification):
                status_bar = AppKit.NSStatusBar.systemStatusBar()
                self._item = status_bar.statusItemWithLength_(AppKit.NSVariableStatusItemLength)
                self._item.button().setTitle_("J.A.R.V.I.S.")

                menu = AppKit.NSMenu.alloc().init()
                toggle_item = AppKit.NSMenuItem.alloc().initWithTitle_action_keyEquivalent_(
                    "Toggle Wake Listening", "toggleListening:", ""
                )
                brief_item = AppKit.NSMenuItem.alloc().initWithTitle_action_keyEquivalent_(
                    "Run Briefing", "runBriefing:", ""
                )
                quit_item = AppKit.NSMenuItem.alloc().initWithTitle_action_keyEquivalent_(
                    "Quit J.A.R.V.I.S. Companion", "terminate:", "q"
                )
                menu.addItem_(toggle_item)
                menu.addItem_(brief_item)
                menu.addItem_(AppKit.NSMenuItem.separatorItem())
                menu.addItem_(quit_item)
                self._item.setMenu_(menu)

            def toggleListening_(self, _sender):
                companion.set_listening(not companion.listening)

            def runBriefing_(self, _sender):
                if companion.engine is not None:
                    companion.engine.process_input("/briefing", channel="desktop")

        app = AppKit.NSApplication.sharedApplication()
        app.setActivationPolicy_(AppKit.NSApplicationActivationPolicyAccessory)
        delegate = _AppDelegate.alloc().init()
        app.setDelegate_(delegate)
        app.run()
        return 0

    def _run_headless_loop(self) -> int:
        print("J.A.R.V.I.S. Desktop Companion (headless state-machine mode; no WindowServer detected).")
        print("Type a wake phrase (e.g., 'Hey Jarvis /time') or Ctrl+D to exit.")
        while True:
            try:
                line = input("companion> ").strip()
            except (EOFError, KeyboardInterrupt):
                break
            if not line:
                continue
            res = self.process_transcript(line, require_wake=True)
            if res["wake_detected"]:
                print(res["response"] or "")
            else:
                print("(ignored: wake word 'Jarvis' not detected)")
        return 0


__all__ = [
    "DesktopCompanion",
    "clean_wake_name",
    "detect_wake_word",
    "has_window_server",
    "is_stop_phrase",
]
