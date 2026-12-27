"""
God's Eye View integration tool for J.A.R.V.I.S.

Provides local lifecycle management and status inspection for the
`bilawalsidhu/gods-eye-view` 3D globe console installed alongside Jarvis
at `Apps/Assistant/gods-eye-view`.

API keys are never read, printed, or passed through chat — users configure
optional keys locally through the app's POWER UP panel (`?setup=1`).
"""

from __future__ import annotations

import os
import shutil
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

from ..core.paths import get_cache_dir
from .base import Tool, ToolResult

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 4173
DEFAULT_URL = f"http://{DEFAULT_HOST}:{DEFAULT_PORT}"
DEFAULT_SETUP_URL = f"{DEFAULT_URL}/?setup=1"

# Key names only — values are never loaded or exposed.
KNOWN_PROVIDER_KEYS = (
    ("CESIUM_ION_TOKEN", "Photorealistic 3D & world terrain (free personal tier)"),
    ("GOOGLE_MAPS_API_KEY", "Direct Google 3D tiles, place search & Street View (metered)"),
    ("OPENAI_API_KEY", "Realtime voice & AI HUD summary (API-key mode)"),
    ("GEMINI_API_KEY", "Gemini Live voice & chat alternative"),
    ("FIRMS_MAP_KEY", "NASA FIRMS live active fires (free key)"),
    ("OPENAQ_API_KEY", "OpenAQ air quality stations (free key)"),
    ("TOMTOM_API_KEY", "Live traffic congestion speeds (free key)"),
    ("AISSTREAM_API_KEY", "Live maritime vessels (existing key)"),
    ("WORLDNEWSAPI_KEY", "Local news layer (free key)"),
    ("MAPILLARY_ACCESS_TOKEN", "Mapillary street-level imagery (free key)"),
    ("OPENSKY_CLIENT_ID", "OpenSky OAuth client ID (higher flight rate limits)"),
    ("OPENSKY_CLIENT_SECRET", "OpenSky OAuth client secret"),
)


def default_godseye_dir() -> Path:
    """Resolve the local `gods-eye-view` checkout directory."""
    env_override = os.environ.get("GODSEYE_DIR", "").strip()
    if env_override:
        return Path(env_override).expanduser().resolve()
    # Apps/Assistant/jarvis/tools/godseye_tools.py -> Apps/Assistant/gods-eye-view
    return Path(__file__).resolve().parent.parent.parent / "gods-eye-view"


def _pid_file() -> Path:
    return get_cache_dir() / "gods-eye-view.pid"


def _log_file() -> Path:
    return get_cache_dir() / "gods-eye-view.log"


def is_port_open(host: str = DEFAULT_HOST, port: int = DEFAULT_PORT, timeout: float = 0.5) -> bool:
    """Return True if a server is accepting TCP connections at host:port."""
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def _read_pid() -> int | None:
    pf = _pid_file()
    if not pf.exists():
        return None
    try:
        pid = int(pf.read_text(encoding="utf-8").strip())
        if pid <= 0:
            return None
        os.kill(pid, 0)
        return pid
    except (ValueError, OSError):
        return None


def configured_key_names(repo_dir: Path) -> list[str]:
    """Return the names (never values) of known keys set in `.env` or environment."""
    present: set[str] = set()
    for name, _desc in KNOWN_PROVIDER_KEYS:
        if os.environ.get(name, "").strip():
            present.add(name)

    env_file = repo_dir / ".env"
    if env_file.is_file():
        try:
            for raw in env_file.read_text(encoding="utf-8", errors="replace").splitlines():
                line = raw.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k = k.strip()
                v = v.strip().strip("\"'")
                if v and any(k == known for known, _ in KNOWN_PROVIDER_KEYS):
                    present.add(k)
        except OSError:
            pass
    return sorted(present)


def get_godseye_status(
    repo_dir: Path | None = None,
    *,
    host: str = DEFAULT_HOST,
    port: int = DEFAULT_PORT,
) -> dict[str, Any]:
    """Return a structured status snapshot for God's Eye View."""
    root = (repo_dir or default_godseye_dir()).resolve()
    installed = (root / "package.json").is_file()
    deps_ready = (root / "node_modules").is_dir()
    running = is_port_open(host, port)
    pid = _read_pid()
    keys = configured_key_names(root) if installed else []
    node_bin = shutil.which("node")
    npm_bin = shutil.which("npm")
    return {
        "installed": installed,
        "dependencies_installed": deps_ready,
        "path": str(root),
        "running": running,
        "managed_pid": pid,
        "url": f"http://{host}:{port}",
        "setup_url": f"http://{host}:{port}/?setup=1",
        "node_available": node_bin is not None,
        "npm_available": npm_bin is not None,
        "configured_keys": keys,
        "keyless_ready": installed and deps_ready and node_bin is not None,
        "log_file": str(_log_file()),
    }


def _open_url_in_browser(url: str) -> tuple[bool, str]:
    if sys.platform == "darwin":
        cmd = ["open", url]
    elif sys.platform.startswith("linux"):
        cmd = ["xdg-open", url]
    else:
        return False, f"Open this URL in your browser: {url}"
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        if proc.returncode == 0:
            return True, f"Opened {url} in your default browser."
        return False, f"Could not auto-open browser ({proc.stderr.strip() or 'error'}). Open: {url}"
    except Exception as exc:
        return False, f"Could not auto-open browser ({exc}). Open: {url}"


class GodsEyeTool(Tool):
    """Manage and launch the local God's Eye View 3D globe console."""

    def __init__(self, repo_dir: Path | None = None):
        self._repo_dir = repo_dir

    @property
    def name(self) -> str:
        return "godseye"

    @property
    def description(self) -> str:
        return "Manage God's Eye View 3D globe (status | start | stop | open | setup | doctor | url)"

    @property
    def usage(self) -> str:
        return "/godseye [status | start | stop | open | setup | doctor | url]"

    def _root(self) -> Path:
        return (self._repo_dir or default_godseye_dir()).resolve()

    def execute(self, args: str) -> ToolResult:
        raw = (args or "").strip()
        verb = raw.split()[0].lower() if raw else "status"

        if verb == "status":
            return self._status()
        if verb == "url":
            return ToolResult(success=True, output=DEFAULT_URL)
        if verb == "start":
            return self._start()
        if verb == "stop":
            return self._stop()
        if verb == "open":
            return self._open(DEFAULT_URL)
        if verb == "setup":
            return self._setup()
        if verb == "doctor":
            return self._doctor()
        return ToolResult(
            success=False,
            output="",
            error=f"Unknown /godseye subcommand '{verb}'. Use: status, start, stop, open, setup, doctor, url.",
        )

    def _status(self) -> ToolResult:
        st = get_godseye_status(self._root())
        keys_line = ", ".join(st["configured_keys"]) if st["configured_keys"] else "none (keyless mode)"
        lines = [
            "God's Eye View Status:",
            f"  Path:         {st['path']}",
            f"  Installed:    {'yes' if st['installed'] else 'no'}",
            f"  Dependencies: {'ready' if st['dependencies_installed'] else 'missing (run npm ci)'}",
            f"  Running:      {'yes' if st['running'] else 'no'} ({st['url']})",
            f"  Managed PID:  {st['managed_pid'] or 'none'}",
            f"  Keys set:     {keys_line}",
            f"  POWER UP UI:  {st['setup_url']}",
        ]
        return ToolResult(success=True, output="\n".join(lines))

    def _start(self) -> ToolResult:
        root = self._root()
        st = get_godseye_status(root)
        if not st["installed"]:
            return ToolResult(
                success=False,
                output="",
                error=f"God's Eye View not found at {root}. Clone bilawalsidhu/gods-eye-view first.",
            )
        if not st["dependencies_installed"]:
            return ToolResult(
                success=False,
                output="",
                error=f"Dependencies missing in {root}. Run `npm ci` inside that directory.",
            )
        if not st["npm_available"]:
            return ToolResult(success=False, output="", error="npm not found on PATH.")
        if st["running"]:
            return ToolResult(
                success=True,
                output=f"God's Eye View is already running at {st['url']} (POWER UP: {st['setup_url']}).",
            )

        log_path = _log_file()
        log_path.parent.mkdir(parents=True, exist_ok=True)
        try:
            with log_path.open("ab") as log_fp:
                proc = subprocess.Popen(
                    ["npm", "run", "dev", "--", "--host", DEFAULT_HOST, "--port", str(DEFAULT_PORT)],
                    cwd=str(root),
                    stdout=log_fp,
                    stderr=subprocess.STDOUT,
                    stdin=subprocess.DEVNULL,
                    start_new_session=True,
                )
        except OSError as exc:
            return ToolResult(success=False, output="", error=f"Failed to launch God's Eye View: {exc}")

        _pid_file().write_text(str(proc.pid), encoding="utf-8")

        deadline = time.time() + 12.0
        while time.time() < deadline:
            if proc.poll() is not None:
                return ToolResult(
                    success=False,
                    output="",
                    error=f"God's Eye View exited early (code {proc.returncode}). See log: {log_path}",
                )
            if is_port_open(DEFAULT_HOST, DEFAULT_PORT):
                return ToolResult(
                    success=True,
                    output=(
                        f"God's Eye View started (PID {proc.pid}) at {DEFAULT_URL}\n"
                        f"POWER UP panel: {DEFAULT_SETUP_URL}\n"
                        f"Log: {log_path}"
                    ),
                )
            time.sleep(0.4)

        return ToolResult(
            success=True,
            output=(
                f"God's Eye View launching (PID {proc.pid}). Check {DEFAULT_URL} shortly.\n"
                f"Log: {log_path}"
            ),
        )

    def _stop(self) -> ToolResult:
        pid = _read_pid()
        if pid is None:
            _pid_file().unlink(missing_ok=True)
            return ToolResult(success=True, output="No managed God's Eye View process is running.")
        try:
            os.killpg(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        except PermissionError:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError as exc:
                return ToolResult(success=False, output="", error=f"Could not stop PID {pid}: {exc}")
        _pid_file().unlink(missing_ok=True)
        return ToolResult(success=True, output=f"Stopped God's Eye View (PID {pid}).")

    def _open(self, url: str) -> ToolResult:
        ok, msg = _open_url_in_browser(url)
        return ToolResult(success=ok, output=msg if ok else "", error=None if ok else msg)

    def _setup(self) -> ToolResult:
        st = get_godseye_status(self._root())
        lines = [
            "God's Eye View — POWER UP Key Setup (keep keys local, never paste into chat):",
            f"  Panel URL: {st['setup_url']}",
            "  Keys are saved locally by the app to:",
            f"    {st['path']}/.env",
            "",
            "Optional keys & what they unlock:",
        ]
        for key_name, desc in KNOWN_PROVIDER_KEYS:
            mark = "✓" if key_name in st["configured_keys"] else "·"
            lines.append(f"  {mark} {key_name:24s} — {desc}")
        if st["running"]:
            _open_url_in_browser(st["setup_url"])
        return ToolResult(success=True, output="\n".join(lines))

    def _doctor(self) -> ToolResult:
        root = self._root()
        if not (root / "package.json").is_file():
            return ToolResult(success=False, output="", error=f"God's Eye View not found at {root}.")
        if not shutil.which("npm"):
            return ToolResult(success=False, output="", error="npm not found on PATH.")
        try:
            proc = subprocess.run(
                ["npm", "run", "doctor"],
                cwd=str(root),
                capture_output=True,
                text=True,
                timeout=30,
            )
            combined = "\n".join(p for p in (proc.stdout.strip(), proc.stderr.strip()) if p)
            if proc.returncode == 0:
                return ToolResult(success=True, output=combined or "God's Eye View doctor passed.")
            return ToolResult(success=False, output=combined, error=f"doctor exited with code {proc.returncode}")
        except Exception as exc:
            return ToolResult(success=False, output="", error=f"Failed to run doctor: {exc}")


__all__ = [
    "DEFAULT_HOST",
    "DEFAULT_PORT",
    "DEFAULT_SETUP_URL",
    "DEFAULT_URL",
    "GodsEyeTool",
    "KNOWN_PROVIDER_KEYS",
    "configured_key_names",
    "default_godseye_dir",
    "get_godseye_status",
    "is_port_open",
]
