"""
Vorssaint-inspired utility suite for J.A.R.V.I.S. (macOS CLI & Web HUD).
Provides clipboard history, text snippets, URL cleaning, file shelf, scratchpad,
unit/color conversion, mic/audio output controls, port manager, Homebrew manager,
app cleaner/uninstaller, keep-awake, quick toggles, app quitter, alerts, media tools,
and local AI agent session monitoring.
"""

from __future__ import annotations

import atexit
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path
from typing import Any, Callable, Iterator
from urllib.parse import parse_qsl, urlencode, urlparse, urlunparse

from ..core.paths import get_config_dir
from .base import Tool, ToolResult

if sys.platform != "win32":
    import fcntl


def _vorssaint_dir() -> Path:
    return get_config_dir() / "vorssaint"


@contextmanager
def _vorssaint_lock(base_dir: Path | None = None) -> Iterator[None]:
    root = base_dir or _vorssaint_dir()
    root.mkdir(parents=True, exist_ok=True)
    lock_path = root / ".vorssaint.lock"
    handle = open(lock_path, "a+b")
    try:
        if sys.platform != "win32":
            fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            if sys.platform != "win32":
                fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
    finally:
        handle.close()


def _run_cmd(cmd: list[str], timeout: int = 15) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except FileNotFoundError:
        return 127, "", f"Command not found: {cmd[0]}"
    except subprocess.TimeoutExpired:
        return 124, "", f"Command timed out after {timeout}s"
    except Exception as exc:
        return 1, "", str(exc)


def _pbpaste() -> str:
    _, out, _ = _run_cmd(["pbpaste"], timeout=5)
    return out


def _pbcopy(text: str) -> bool:
    try:
        proc = subprocess.run(["pbcopy"], input=text, text=True, timeout=5)
        return proc.returncode == 0
    except Exception:
        return False


def _load_json(path: Path, default: Any) -> Any:
    if not path.exists():
        return default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return default


def _write_atomic_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{path.name}.",
        suffix=".tmp",
        dir=str(path.parent),
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp_path, path)
    except Exception:
        try:
            os.close(fd)
        except OSError:
            pass
        tmp_path.unlink(missing_ok=True)
        raise


def _save_json(path: Path, data: Any) -> None:
    _write_atomic_text(path, json.dumps(data, indent=2, ensure_ascii=False))


def _mutate_json(path: Path, default: Any, mutator: Callable[[Any], tuple[Any, Any]]) -> Any:
    """Lock, reload JSON from disk, apply *mutator(data) -> (new_data, return_val)*, and write atomically."""
    with _vorssaint_lock(path.parent):
        current = _load_json(path, default)
        new_data, result = mutator(current)
        if new_data is not None:
            _save_json(path, new_data)
        return result


# ── 1. Clipboard History & Auto-Clear (/cliphist) ───────────────────────────

class ClipHistoryTool(Tool):
    _clear_timer: threading.Timer | None = None

    @staticmethod
    def _file() -> Path:
        return _vorssaint_dir() / "clipboard_history.json"

    @property
    def name(self) -> str:
        return "cliphist"

    @property
    def description(self) -> str:
        return "Local clipboard history: save, search, pin favorites, paste, or auto-clear"

    @property
    def usage(self) -> str:
        return "/cliphist [list|save|search <q>|pin <idx>|paste <idx>|clear|autoclear <sec>]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(maxsplit=1)
        sub = parts[0].lower() if parts else "list"
        rest = parts[1].strip() if len(parts) > 1 else ""
        file_path = self._file()

        if sub == "save":
            text = rest or _pbpaste()
            if not text:
                return ToolResult(False, "", "Clipboard is empty.")

            def _do_save(entries: list[dict]):
                updated = [e for e in entries if e.get("text") != text]
                updated.insert(
                    0,
                    {"text": text, "pinned": False, "ts": datetime.now().isoformat(timespec="seconds")},
                )
                return updated[:100], len(text)

            char_len = _mutate_json(file_path, [], _do_save)
            return ToolResult(True, f"Saved to clipboard history ({char_len} chars).")

        if sub == "pin":
            if not rest.isdigit():
                return ToolResult(False, "", "Invalid entry index.")
            idx = int(rest) - 1

            def _do_pin(entries: list[dict]):
                if not (0 <= idx < len(entries)):
                    return None, None
                entries[idx]["pinned"] = not entries[idx].get("pinned", False)
                return entries, entries[idx]["pinned"]

            pinned = _mutate_json(file_path, [], _do_pin)
            if pinned is None:
                return ToolResult(False, "", "Invalid entry index.")
            state = "pinned" if pinned else "unpinned"
            return ToolResult(True, f"Entry [{rest}] {state}.")

        if sub == "clear":
            def _do_clear(entries: list[dict]):
                pinned = [e for e in entries if e.get("pinned")]
                return pinned, len(pinned)

            kept = _mutate_json(file_path, [], _do_clear)
            _pbcopy("")
            return ToolResult(True, f"Cleared system clipboard and unpinned history ({kept} pinned kept).")

        if sub == "autoclear":
            if not rest.isdigit() or int(rest) <= 0:
                return ToolResult(False, "", "Usage: /cliphist autoclear <seconds>")
            sec = int(rest)
            if ClipHistoryTool._clear_timer:
                ClipHistoryTool._clear_timer.cancel()
            t = threading.Timer(sec, lambda: _pbcopy(""))
            t.daemon = True
            t.start()
            ClipHistoryTool._clear_timer = t
            return ToolResult(True, f"System clipboard will auto-clear in {sec}s (saved history preserved).")

        with _vorssaint_lock(file_path.parent):
            entries: list[dict] = _load_json(file_path, [])

        if sub == "search":
            if not rest:
                return ToolResult(False, "", "Usage: /cliphist search <query>")
            matches = [(i, e) for i, e in enumerate(entries, 1) if rest.lower() in e.get("text", "").lower()]
            if not matches:
                return ToolResult(True, f"No clipboard entries matching '{rest}'.")
            lines = [f"Clipboard matches for '{rest}':"]
            for idx, e in matches[:15]:
                pin = "📌 " if e.get("pinned") else ""
                preview = e["text"].replace("\n", " ")[:80]
                lines.append(f"  [{idx}] {pin}{preview}")
            return ToolResult(True, "\n".join(lines))

        if sub == "paste":
            if not rest.isdigit() or not (1 <= int(rest) <= len(entries)):
                return ToolResult(False, "", "Invalid entry index.")
            text = entries[int(rest) - 1]["text"]
            _pbcopy(text)
            return ToolResult(True, f"Copied entry [{rest}] to system clipboard:\n{text[:200]}")

        if not entries:
            return ToolResult(True, "Clipboard history is empty. Use `/cliphist save` to capture current clipboard.")
        lines = [f"Clipboard History ({len(entries)} entries):"]
        for i, e in enumerate(entries[:15], 1):
            pin = "📌 " if e.get("pinned") else ""
            preview = e.get("text", "").replace("\n", " ")[:75]
            lines.append(f"  [{i}] {pin}{preview}")
        return ToolResult(True, "\n".join(lines))


# ── 2. Text Snippets (/snippet) ─────────────────────────────────────────────

class SnippetTool(Tool):
    @staticmethod
    def _file() -> Path:
        return _vorssaint_dir() / "snippets.json"

    @property
    def name(self) -> str:
        return "snippet"

    @property
    def description(self) -> str:
        return "Text snippets with {{date}}, {{time}}, and {{clipboard}} expansion"

    @property
    def usage(self) -> str:
        return "/snippet [list|add <trigger>=<text>|del <trigger>|expand <trigger>|search <q>]"

    def _expand_vars(self, text: str) -> str:
        now = datetime.now()
        return (
            text.replace("{{date}}", now.strftime("%Y-%m-%d"))
            .replace("{{time}}", now.strftime("%H:%M:%S"))
            .replace("{{datetime}}", now.strftime("%Y-%m-%d %H:%M:%S"))
            .replace("{{clipboard}}", _pbpaste())
        )

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(maxsplit=1)
        sub = parts[0].lower() if parts else "list"
        rest = parts[1].strip() if len(parts) > 1 else ""
        file_path = self._file()

        if sub == "add":
            if "=" not in rest:
                return ToolResult(False, "", "Usage: /snippet add <trigger>=<expansion>")
            trig, val = rest.split("=", 1)
            trig = trig.strip()
            val = val.strip()

            def _do_add(snippets: dict[str, str]):
                snippets[trig] = val
                return snippets, True

            _mutate_json(file_path, {}, _do_add)
            return ToolResult(True, f"Snippet '{trig}' saved.")

        if sub == "del":
            def _do_del(snippets: dict[str, str]):
                if rest not in snippets:
                    return None, False
                del snippets[rest]
                return snippets, True

            removed = _mutate_json(file_path, {}, _do_del)
            if not removed:
                return ToolResult(False, "", f"Snippet '{rest}' not found.")
            return ToolResult(True, f"Snippet '{rest}' deleted.")

        with _vorssaint_lock(file_path.parent):
            snippets: dict[str, str] = _load_json(file_path, {})

        if sub == "expand":
            if rest not in snippets:
                return ToolResult(False, "", f"Snippet '{rest}' not found.")
            expanded = self._expand_vars(snippets[rest])
            _pbcopy(expanded)
            return ToolResult(True, f"Expanded '{rest}' (copied to clipboard):\n{expanded}")

        if sub == "search":
            matches = {k: v for k, v in snippets.items() if rest.lower() in k.lower() or rest.lower() in v.lower()}
            if not matches:
                return ToolResult(True, f"No snippets matching '{rest}'.")
            return ToolResult(True, "\n".join(f"• {k} → {v[:70]}" for k, v in matches.items()))

        if not snippets:
            return ToolResult(True, "No snippets saved. Add one with `/snippet add sig=Best, Tyler ({{date}})`.")
        return ToolResult(True, "Saved Snippets:\n" + "\n".join(f"• {k} → {v[:70]}" for k, v in snippets.items()))


# ── 3. Clean URL (/cleanurl) ────────────────────────────────────────────────

_TRACKING_PARAMS = {
    "fbclid", "gclid", "dclid", "msclkid", "mc_cid", "mc_eid", "igshid",
    "igsh", "si", "ref", "ref_src", "ref_url", "yclid", "_hsenc", "_hsmi",
    "mkt_tok", "vero_id", "oly_anon_id", "oly_enc_id", "spm", "wickedid",
}


class CleanURLTool(Tool):
    @property
    def name(self) -> str:
        return "cleanurl"

    @property
    def description(self) -> str:
        return "Strip tracking parameters (utm_*, fbclid, gclid, si, etc.) from URLs"

    @property
    def usage(self) -> str:
        return "/cleanurl <url>"

    def execute(self, args: str) -> ToolResult:
        raw = args.strip() or _pbpaste().strip()
        if not raw.startswith(("http://", "https://")):
            return ToolResult(False, "", "Provide a valid http/https URL (or copy one to clipboard).")
        parsed = urlparse(raw)
        kept = [
            (k, v) for k, v in parse_qsl(parsed.query, keep_blank_values=True)
            if not k.lower().startswith("utm_") and k.lower() not in _TRACKING_PARAMS
        ]
        cleaned = urlunparse(parsed._replace(query=urlencode(kept)))
        _pbcopy(cleaned)
        removed_count = len(parse_qsl(parsed.query, keep_blank_values=True)) - len(kept)
        return ToolResult(True, f"Cleaned URL (removed {removed_count} tracking params, copied to clipboard):\n{cleaned}")


# ── 4. File & Link Shelf (/shelf) ───────────────────────────────────────────

class ShelfTool(Tool):
    @staticmethod
    def _file() -> Path:
        return _vorssaint_dir() / "shelf.json"

    @property
    def name(self) -> str:
        return "shelf"

    @property
    def description(self) -> str:
        return "Park files, text, and links on a persistent staging shelf"

    @property
    def usage(self) -> str:
        return "/shelf [list|add <item>|remove <idx>|clear]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(maxsplit=1)
        sub = parts[0].lower() if parts else "list"
        rest = parts[1].strip() if len(parts) > 1 else ""
        file_path = self._file()

        if sub == "add":
            if not rest:
                return ToolResult(False, "", "Usage: /shelf add <file_path_or_text>")
            kind = "file" if Path(os.path.expanduser(rest)).exists() else ("link" if rest.startswith(("http://", "https://")) else "text")

            def _do_add(items: list[dict]):
                items.append({"item": rest, "kind": kind, "ts": datetime.now().isoformat(timespec="seconds")})
                return items, len(items)

            idx = _mutate_json(file_path, [], _do_add)
            return ToolResult(True, f"Parked {kind} on shelf (#{idx}).")

        if sub == "remove":
            if not rest.isdigit():
                return ToolResult(False, "", "Invalid shelf index.")
            pos = int(rest) - 1

            def _do_remove(items: list[dict]):
                if not (0 <= pos < len(items)):
                    return None, None
                removed = items.pop(pos)
                return items, removed

            removed = _mutate_json(file_path, [], _do_remove)
            if removed is None:
                return ToolResult(False, "", "Invalid shelf index.")
            return ToolResult(True, f"Removed from shelf: {removed['item']}")

        if sub == "clear":
            _mutate_json(file_path, [], lambda _items: ([], True))
            return ToolResult(True, "Shelf cleared.")

        with _vorssaint_lock(file_path.parent):
            items: list[dict] = _load_json(file_path, [])

        if not items:
            return ToolResult(True, "Shelf is empty. Park items with `/shelf add <path|url|text>`.")
        lines = [f"Staging Shelf ({len(items)} items):"]
        for i, entry in enumerate(items, 1):
            lines.append(f"  [{i}] ({entry['kind']}) {entry['item']}")
        return ToolResult(True, "\n".join(lines))


# ── 5. Scratchpad (/scratch) ────────────────────────────────────────────────

class ScratchpadTool(Tool):
    @staticmethod
    def _dir() -> Path:
        return _vorssaint_dir() / "scratchpad"

    @property
    def name(self) -> str:
        return "scratch"

    @property
    def description(self) -> str:
        return "Multi-tab autosaved Markdown scratchpad with export"

    @property
    def usage(self) -> str:
        return "/scratch [list|read <tab>|write <tab> <text>|del <tab>]"

    def execute(self, args: str) -> ToolResult:
        scratch_dir = self._dir()
        scratch_dir.mkdir(parents=True, exist_ok=True)
        parts = args.strip().split(maxsplit=2)
        sub = parts[0].lower() if parts else "list"

        if sub == "list":
            tabs = sorted(p.stem for p in scratch_dir.glob("*.md"))
            if not tabs:
                return ToolResult(True, "No scratchpad tabs yet. Create one with `/scratch write main Hello`.")
            return ToolResult(True, "Scratchpad Tabs:\n" + "\n".join(f"• {t}" for t in tabs))

        if len(parts) < 2:
            return ToolResult(False, "", f"Usage: {self.usage}")
        tab = re.sub(r"[^a-zA-Z0-9_-]", "_", parts[1])
        path = scratch_dir / f"{tab}.md"

        if sub == "read":
            with _vorssaint_lock(scratch_dir):
                if not path.exists():
                    return ToolResult(False, "", f"Tab '{tab}' not found.")
                content = path.read_text(encoding="utf-8")
            return ToolResult(True, f"── Scratchpad: {tab} ──\n{content}")

        if sub == "write":
            if len(parts) < 3:
                return ToolResult(False, "", "Usage: /scratch write <tab> <text>")
            with _vorssaint_lock(scratch_dir):
                existing = path.read_text(encoding="utf-8") + "\n" if path.exists() else ""
                _write_atomic_text(path, existing + parts[2])
            return ToolResult(True, f"Saved to scratchpad tab '{tab}'.")

        if sub == "del":
            with _vorssaint_lock(scratch_dir):
                if path.exists():
                    path.unlink()
                    return ToolResult(True, f"Deleted scratchpad tab '{tab}'.")
            return ToolResult(False, "", f"Tab '{tab}' not found.")

        return ToolResult(False, "", f"Usage: {self.usage}")


# ── 6. Unit Converter (/convert) ────────────────────────────────────────────

_UNIT_FACTORS = {
    "m": ("len", 1.0), "km": ("len", 1000.0), "cm": ("len", 0.01), "mm": ("len", 0.001),
    "mi": ("len", 1609.344), "yd": ("len", 0.9144), "ft": ("len", 0.3048), "in": ("len", 0.0254),
    "kg": ("mass", 1.0), "g": ("mass", 0.001), "mg": ("mass", 1e-6),
    "lb": ("mass", 0.45359237), "oz": ("mass", 0.0283495231),
    "b": ("data", 1.0), "kb": ("data", 1024.0), "mb": ("data", 1024.0**2),
    "gb": ("data", 1024.0**3), "tb": ("data", 1024.0**4),
    "s": ("time", 1.0), "ms": ("time", 0.001), "min": ("time", 60.0),
    "h": ("time", 3600.0), "hr": ("time", 3600.0), "d": ("time", 86400.0),
}


class UnitConvertTool(Tool):
    @property
    def name(self) -> str:
        return "convert"

    @property
    def description(self) -> str:
        return "Convert units (length, mass, temperature, data, time)"

    @property
    def usage(self) -> str:
        return "/convert <value> <from> to <to>  (e.g. /convert 100 km to mi)"

    def execute(self, args: str) -> ToolResult:
        m = re.match(r"^\s*(-?\d+(?:\.\d+)?)\s*([a-zA-Z]+)\s+(?:to|in)\s+([a-zA-Z]+)\s*$", args.strip())
        if not m:
            return ToolResult(False, "", f"Usage: {self.usage}")
        val = float(m.group(1))
        src, dst = m.group(2).lower(), m.group(3).lower()

        if src in ("c", "f", "k") and dst in ("c", "f", "k"):
            c = val if src == "c" else ((val - 32) * 5 / 9 if src == "f" else val - 273.15)
            out = c if dst == "c" else (c * 9 / 5 + 32 if dst == "f" else c + 273.15)
            return ToolResult(True, f"{val:g} °{src.upper()} = {out:.4g} °{dst.upper()}")

        if src not in _UNIT_FACTORS or dst not in _UNIT_FACTORS:
            return ToolResult(False, "", f"Unsupported unit pair: {src} → {dst}")
        cat_s, fac_s = _UNIT_FACTORS[src]
        cat_d, fac_d = _UNIT_FACTORS[dst]
        if cat_s != cat_d:
            return ToolResult(False, "", f"Cannot convert {cat_s} ({src}) to {cat_d} ({dst}).")
        out = val * fac_s / fac_d
        return ToolResult(True, f"{val:g} {src} = {out:.6g} {dst}")


# ── 7. Color Picker / Converter (/color) ────────────────────────────────────

class ColorTool(Tool):
    @property
    def name(self) -> str:
        return "color"

    @property
    def description(self) -> str:
        return "Convert colors between HEX, RGB, HSL, and SwiftUI Color"

    @property
    def usage(self) -> str:
        return "/color <#RRGGBB | r,g,b>"

    def execute(self, args: str) -> ToolResult:
        raw = args.strip()
        if not raw:
            return ToolResult(False, "", f"Usage: {self.usage}")
        if raw.startswith("#") or re.fullmatch(r"[0-9a-fA-F]{6}", raw):
            h = raw.lstrip("#")
            if len(h) != 6:
                return ToolResult(False, "", "Invalid hex color.")
            r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
        else:
            parts = [p.strip() for p in raw.split(",")]
            if len(parts) != 3 or not all(p.isdigit() for p in parts):
                return ToolResult(False, "", f"Usage: {self.usage}")
            r, g, b = [max(0, min(255, int(p))) for p in parts]

        rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
        mx, mn = max(rf, gf, bf), min(rf, gf, bf)
        l = (mx + mn) / 2.0
        if mx == mn:
            hue = sat = 0.0
        else:
            d = mx - mn
            sat = d / (2.0 - mx - mn) if l > 0.5 else d / (mx + mn)
            if mx == rf:
                hue = (gf - bf) / d + (6 if gf < bf else 0)
            elif mx == gf:
                hue = (bf - rf) / d + 2
            else:
                hue = (rf - gf) / d + 4
            hue /= 6.0

        hex_str = f"#{r:02X}{g:02X}{b:02X}"
        return ToolResult(True, "\n".join([
            f"── Color: {hex_str} ──",
            f"• HEX:     {hex_str}",
            f"• RGB:     rgb({r}, {g}, {b})",
            f"• HSL:     hsl({round(hue*360)}, {round(sat*100)}%, {round(l*100)}%)",
            f"• SwiftUI: Color(red: {rf:.3f}, green: {gf:.3f}, blue: {bf:.3f})",
        ]))


# ── 8. Mic Mute & Input Controls (/mic) ─────────────────────────────────────

class MicControlTool(Tool):
    @property
    def name(self) -> str:
        return "mic"

    @property
    def description(self) -> str:
        return "Inspect macOS microphone input level, mute, unmute, or set input gain"

    @property
    def usage(self) -> str:
        return "/mic [status|mute|unmute|level <0-100>]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().lower().split()
        sub = parts[0] if parts else "status"

        if sub == "mute":
            rc, _, err = _run_cmd(["osascript", "-e", "set volume input volume 0"])
            return ToolResult(rc == 0, "Microphone input volume set to 0% (Muted).", err or None)
        if sub == "unmute":
            rc, _, err = _run_cmd(["osascript", "-e", "set volume input volume 75"])
            return ToolResult(rc == 0, "Microphone input volume restored to 75%.", err or None)
        if sub == "level" and len(parts) > 1 and parts[1].isdigit():
            lvl = max(0, min(100, int(parts[1])))
            rc, _, err = _run_cmd(["osascript", "-e", f"set volume input volume {lvl}"])
            return ToolResult(rc == 0, f"Microphone input volume set to {lvl}%.", err or None)

        rc, out, err = _run_cmd(["osascript", "-e", "input volume of (get volume settings)"])
        if rc != 0:
            return ToolResult(False, "", err or "Could not query microphone input volume.")
        return ToolResult(True, f"Microphone input level: {out}%")


# ── 9. Audio Output Switcher (/output) ──────────────────────────────────────

class OutputAudioTool(Tool):
    @property
    def name(self) -> str:
        return "output"

    @property
    def description(self) -> str:
        return "List audio output devices or switch output (uses SwitchAudioSource if installed)"

    @property
    def usage(self) -> str:
        return "/output [list|switch <device>]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(maxsplit=1)
        sub = parts[0].lower() if parts else "list"
        rest = parts[1].strip() if len(parts) > 1 else ""

        if shutil.which("SwitchAudioSource"):
            if sub == "switch" and rest:
                rc, out, err = _run_cmd(["SwitchAudioSource", "-s", rest])
                return ToolResult(rc == 0, out or f"Switched audio output to {rest}.", err or None)
            _, cur, _ = _run_cmd(["SwitchAudioSource", "-c"])
            _, all_out, _ = _run_cmd(["SwitchAudioSource", "-a", "-t", "output"])
            return ToolResult(True, f"Current Output: {cur}\nAvailable Outputs:\n{all_out}")

        rc, out, err = _run_cmd(["system_profiler", "SPAudioDataType"], timeout=15)
        if rc != 0:
            return ToolResult(False, "", err or "Failed to query audio devices.")
        lines = [ln.strip() for ln in out.splitlines() if ":" in ln and any(k in ln for k in ("Output", "Default Output Device", "Devices", "Built-in", "AirPods", "Headphones", "Speakers"))][:25]
        return ToolResult(True, "Audio Devices (install `switchaudio-osx` for instant CLI switching):\n" + "\n".join(lines))


# ── 10. Port Manager (/ports) ───────────────────────────────────────────────

class PortManagerTool(Tool):
    @property
    def name(self) -> str:
        return "ports"

    @property
    def description(self) -> str:
        return "List processes listening on network ports or stop a process by PID"

    @property
    def usage(self) -> str:
        return "/ports [list|kill <pid>]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split()
        sub = parts[0].lower() if parts else "list"
        if sub == "kill" and len(parts) > 1 and parts[1].isdigit():
            pid = int(parts[1])
            rc, _, err = _run_cmd(["kill", "-TERM", str(pid)])
            return ToolResult(rc == 0, f"Sent SIGTERM to PID {pid}.", err or None)

        rc, out, err = _run_cmd(["lsof", "-iTCP", "-sTCP:LISTEN", "-n", "-P"])
        if rc != 0 and not out:
            return ToolResult(False, "", err or "No listening TCP ports found.")
        lines = out.splitlines()[:25]
        return ToolResult(True, "\n".join(lines))


# ── 11. Homebrew Manager (/brew) ────────────────────────────────────────────

class HomebrewTool(Tool):
    @property
    def name(self) -> str:
        return "brew"

    @property
    def description(self) -> str:
        return "Manage Homebrew formulae and casks (list, outdated, search, install, uninstall)"

    @property
    def usage(self) -> str:
        return "/brew [list|outdated|search <q>|install <pkg>|uninstall <pkg>]"

    def execute(self, args: str) -> ToolResult:
        if not shutil.which("brew"):
            return ToolResult(False, "", "Homebrew (`brew`) is not installed on this Mac.")
        parts = args.strip().split()
        if not parts:
            parts = ["outdated"]
        sub = parts[0].lower()
        allowed = {"list", "outdated", "search", "install", "uninstall", "info"}
        if sub not in allowed:
            return ToolResult(False, "", f"Allowed subcommands: {', '.join(sorted(allowed))}")
        rc, out, err = _run_cmd(["brew", *parts], timeout=45)
        if rc != 0:
            return ToolResult(False, out, err or "Homebrew command failed.")
        return ToolResult(True, out or "Done (no output).")


# ── 12. System Cleaner (/clean) ─────────────────────────────────────────────

class CleanerTool(Tool):
    @property
    def name(self) -> str:
        return "clean"

    @property
    def description(self) -> str:
        return "Scan user caches/logs/Trash sizes or empty Trash"

    @property
    def usage(self) -> str:
        return "/clean [scan|empty-trash]"

    def execute(self, args: str) -> ToolResult:
        sub = args.strip().lower() or "scan"
        if sub == "empty-trash":
            rc, _, err = _run_cmd(["osascript", "-e", 'tell application "Finder" to empty the trash'], timeout=30)
            return ToolResult(rc == 0, "Finder Trash emptied.", err or None)

        targets = [
            ("User Caches", Path.home() / "Library" / "Caches"),
            ("User Logs", Path.home() / "Library" / "Logs"),
            ("Trash", Path.home() / ".Trash"),
            ("Downloads", Path.home() / "Downloads"),
        ]
        lines = ["── Storage & Leftovers Scan ──"]
        for label, path in targets:
            if path.exists():
                _, out, _ = _run_cmd(["du", "-sh", str(path)], timeout=10)
                size = out.split()[0] if out else "?"
                lines.append(f"• {label:14s}: {size} ({path})")
        return ToolResult(True, "\n".join(lines))


# ── 13. App Uninstaller (/uninstall) ────────────────────────────────────────

class UninstallerTool(Tool):
    @property
    def name(self) -> str:
        return "uninstall"

    @property
    def description(self) -> str:
        return "Inspect an app's related caches, preferences, and support files (add --trash to remove)"

    @property
    def usage(self) -> str:
        return "/uninstall <AppName> [--trash]"

    def execute(self, args: str) -> ToolResult:
        tokens = args.strip().split()
        if not tokens:
            return ToolResult(False, "", f"Usage: {self.usage}")
        do_trash = "--trash" in tokens
        app_name = " ".join(t for t in tokens if t != "--trash").removesuffix(".app")

        candidates = [
            Path("/Applications") / f"{app_name}.app",
            Path.home() / "Applications" / f"{app_name}.app",
        ]
        lib = Path.home() / "Library"
        search_dirs = [lib / "Caches", lib / "Preferences", lib / "Application Support", lib / "Logs"]
        found = [p for p in candidates if p.exists()]
        for d in search_dirs:
            if d.exists():
                try:
                    for child in d.iterdir():
                        if app_name.lower() in child.name.lower():
                            found.append(child)
                except OSError:
                    pass

        if not found:
            return ToolResult(True, f"No app or leftovers found matching '{app_name}'.")
        if do_trash:
            trash_dir = Path.home() / ".Trash"
            moved = []
            for p in found:
                dest = trash_dir / f"{p.name}.{int(time.time())}"
                shutil.move(str(p), str(dest))
                moved.append(str(p))
            return ToolResult(True, "Moved to Trash:\n" + "\n".join(f"• {m}" for m in moved))

        return ToolResult(
            True,
            f"Found {len(found)} items for '{app_name}' (re-run with `--trash` to move to Trash):\n"
            + "\n".join(f"• {p}" for p in found[:25]),
        )


# ── 14. Keep Awake (/awake) ─────────────────────────────────────────────────

class KeepAwakeTool(Tool):
    _proc: subprocess.Popen | None = None
    _lock = threading.Lock()

    @classmethod
    def cleanup(cls) -> None:
        with cls._lock:
            proc = cls._proc
            cls._proc = None
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=2)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass

    @property
    def name(self) -> str:
        return "awake"

    @property
    def description(self) -> str:
        return "Keep Mac awake using caffeinate (indefinitely or for N minutes)"

    @property
    def usage(self) -> str:
        return "/awake [on [minutes]|off|status]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().lower().split()
        sub = parts[0] if parts else "status"

        if sub == "off":
            with KeepAwakeTool._lock:
                proc = KeepAwakeTool._proc
                was_active = proc is not None and proc.poll() is None
            if was_active:
                KeepAwakeTool.cleanup()
                return ToolResult(True, "Keep-awake disabled (caffeinate stopped).")
            return ToolResult(True, "Keep-awake is not active.")

        if sub == "on":
            if not shutil.which("caffeinate"):
                return ToolResult(False, "", "`caffeinate` is not available on this system.")
            KeepAwakeTool.cleanup()
            cmd = ["caffeinate", "-dims"]
            if len(parts) > 1 and parts[1].isdigit():
                secs = int(parts[1]) * 60
                cmd.extend(["-t", str(secs)])
                msg = f"Keep-awake enabled for {parts[1]} minutes."
            else:
                msg = "Keep-awake enabled indefinitely. Use `/awake off` to stop."
            with KeepAwakeTool._lock:
                KeepAwakeTool._proc = subprocess.Popen(
                    cmd,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            return ToolResult(True, msg)

        with KeepAwakeTool._lock:
            active = KeepAwakeTool._proc is not None and KeepAwakeTool._proc.poll() is None
        return ToolResult(True, f"Keep-awake status: {'ACTIVE' if active else 'INACTIVE'}")


atexit.register(KeepAwakeTool.cleanup)


# ── 15. Quick Toggles (/toggle) ─────────────────────────────────────────────

class QuickTogglesTool(Tool):
    @property
    def name(self) -> str:
        return "toggle"

    @property
    def description(self) -> str:
        return "macOS quick toggles: darkmode, desktop, trash, lock, eject"

    @property
    def usage(self) -> str:
        return "/toggle [darkmode|desktop|trash|lock|eject]"

    def execute(self, args: str) -> ToolResult:
        sub = args.strip().lower()
        if sub == "darkmode":
            rc, _, err = _run_cmd(["osascript", "-e", 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'])
            return ToolResult(rc == 0, "Toggled macOS Dark Mode.", err or None)
        if sub == "desktop":
            _, cur, _ = _run_cmd(["defaults", "read", "com.apple.finder", "CreateDesktop"])
            new_val = "false" if cur.strip() in ("1", "true", "YES") else "true"
            _run_cmd(["defaults", "write", "com.apple.finder", "CreateDesktop", "-bool", new_val])
            _run_cmd(["killall", "Finder"])
            return ToolResult(True, f"Desktop icons {'shown' if new_val == 'true' else 'hidden'}.")
        if sub == "trash":
            rc, _, err = _run_cmd(["osascript", "-e", 'tell application "Finder" to empty the trash'], timeout=30)
            return ToolResult(rc == 0, "Emptied Trash.", err or None)
        if sub == "lock":
            rc, _, err = _run_cmd(["pmset", "displaysleepnow"])
            return ToolResult(rc == 0, "Display slept / screen locked.", err or None)
        if sub == "eject":
            rc, out, err = _run_cmd(["osascript", "-e", 'tell application "Finder" to eject (every disk whose ejectable is true)'])
            return ToolResult(rc == 0, out or "Ejected all ejectable disks.", err or None)
        return ToolResult(False, "", f"Usage: {self.usage}")


# ── 16. Quit Apps (/quitapps) ───────────────────────────────────────────────

class QuitAppsTool(Tool):
    @property
    def name(self) -> str:
        return "quitapps"

    @property
    def description(self) -> str:
        return "List open GUI apps, quit a specific app, or quit all other apps"

    @property
    def usage(self) -> str:
        return "/quitapps [list|<AppName>|all-others]"

    def execute(self, args: str) -> ToolResult:
        arg = args.strip()
        if not arg or arg.lower() == "list":
            rc, out, err = _run_cmd(["osascript", "-e", 'tell application "System Events" to get name of (processes where background only is false)'])
            return ToolResult(rc == 0, f"Open Apps: {out}", err or None)
        if arg.lower() == "all-others":
            script = '''
            tell application "System Events"
                set frontApp to name of first application process whose frontmost is true
                set appList to name of (processes where background only is false)
            end tell
            repeat with appName in appList
                if (appName as text) is not frontApp and (appName as text) is not "Finder" then
                    try
                        tell application appName to quit
                    end try
                end if
            end repeat
            '''
            rc, _, err = _run_cmd(["osascript", "-e", script], timeout=20)
            return ToolResult(rc == 0, "Quit all other non-Finder applications.", err or None)

        safe_arg = arg.replace('"', '\\"')
        rc, _, err = _run_cmd(["osascript", "-e", f'tell application "{safe_arg}" to quit'])
        return ToolResult(rc == 0, f"Sent quit signal to {arg}.", err or None)


# ── 17. System Alerts & Energy Hogs (/alerts) ───────────────────────────────

class SystemAlertsTool(Tool):
    @property
    def name(self) -> str:
        return "alerts"

    @property
    def description(self) -> str:
        return "Check CPU load, memory, disk space, battery, and top energy/CPU processes"

    @property
    def usage(self) -> str:
        return "/alerts"

    def execute(self, args: str) -> ToolResult:
        alerts = []
        usage = shutil.disk_usage("/")
        free_gb = usage.free / (1024 ** 3)
        if free_gb < 15:
            alerts.append(f"⚠ Low disk space: {free_gb:.1f} GB free")

        load1, load5, _ = os.getloadavg() if hasattr(os, "getloadavg") else (0.0, 0.0, 0.0)
        cores = os.cpu_count() or 1
        if load1 > cores * 0.85:
            alerts.append(f"⚠ High CPU load average: {load1:.2f} ({cores} cores)")

        _, batt_out, _ = _run_cmd(["pmset", "-g", "batt"])
        _, top_procs, _ = _run_cmd(["ps", "-arcwwwxo", "pid,%cpu,%mem,comm"])
        proc_lines = top_procs.splitlines()[:8]

        lines = ["── System Health & Alerts ──"]
        lines.extend(alerts if alerts else ["✓ All thresholds nominal (CPU, Disk, Battery)."])
        lines.append(f"• Load Avg: {load1:.2f} (1m), {load5:.2f} (5m) | Free Disk: {free_gb:.1f} GB")
        if batt_out:
            lines.append(f"• Power: {batt_out.splitlines()[-1].strip()}")
        lines.append("• Top CPU/Energy Processes:\n" + "\n".join(f"  {ln}" for ln in proc_lines))
        return ToolResult(True, "\n".join(lines))


# ── 18. Media Tools (/media) ────────────────────────────────────────────────

class MediaTools(Tool):
    @property
    def name(self) -> str:
        return "media"

    @property
    def description(self) -> str:
        return "Local media tools via ffmpeg/sips: compress video, make GIF, convert image"

    @property
    def usage(self) -> str:
        return "/media [compress <in> <out>|gif <in> <out>|convert <in> <out>]"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split()
        if len(parts) < 3:
            return ToolResult(False, "", f"Usage: {self.usage}")
        sub, src, dst = parts[0].lower(), os.path.expanduser(parts[1]), os.path.expanduser(parts[2])
        if not Path(src).exists():
            return ToolResult(False, "", f"Input file not found: {src}")

        if sub == "convert" and shutil.which("sips"):
            fmt = Path(dst).suffix.lstrip(".").lower() or "png"
            rc, _out, err = _run_cmd(["sips", "-s", "format", fmt, src, "--out", dst], timeout=30)
            return ToolResult(rc == 0, f"Converted image to {dst}", err or None)

        if not shutil.which("ffmpeg"):
            return ToolResult(False, "", "`ffmpeg` is not installed (`brew install ffmpeg`).")

        if sub == "compress":
            rc, _, err = _run_cmd(["ffmpeg", "-y", "-i", src, "-vcodec", "libx264", "-crf", "26", dst], timeout=120)
            return ToolResult(rc == 0, f"Compressed video saved to {dst}", err or None)
        if sub == "gif":
            rc, _, err = _run_cmd(["ffmpeg", "-y", "-i", src, "-vf", "fps=12,scale=640:-1:flags=lanczos", dst], timeout=120)
            return ToolResult(rc == 0, f"Exported GIF to {dst}", err or None)

        return ToolResult(False, "", f"Usage: {self.usage}")


# ── 19. AI Agents Monitor (/agents) ─────────────────────────────────────────

class AIAgentsTool(Tool):
    @property
    def name(self) -> str:
        return "agents"

    @property
    def description(self) -> str:
        return "Inspect local Claude, Codex, and Cursor agent session logs"

    @property
    def usage(self) -> str:
        return "/agents"

    def execute(self, args: str) -> ToolResult:
        home = Path.home()
        lines = ["── Local AI Agent Activity ──"]

        claude_dir = home / ".claude"
        codex_dir = Path(os.environ.get("CODEX_HOME", str(home / ".codex")))
        cursor_projects = home / ".cursor" / "projects"

        if claude_dir.exists():
            count = sum(1 for _ in claude_dir.rglob("*.jsonl"))
            lines.append(f"• Claude Code (~/.claude): {count} session logs")
        else:
            lines.append("• Claude Code: not detected")

        if codex_dir.exists():
            count = sum(1 for _ in codex_dir.rglob("*.jsonl"))
            lines.append(f"• Codex ({codex_dir}): {count} session logs")
        else:
            lines.append("• Codex: not detected")

        if cursor_projects.exists():
            transcripts = list(cursor_projects.glob("*/agent-transcripts/*"))
            lines.append(f"• Cursor (~/.cursor/projects): {len(transcripts)} agent transcripts")
        else:
            lines.append("• Cursor: not detected")

        return ToolResult(True, "\n".join(lines))


ALL_VORSSAINT_TOOLS = (
    ClipHistoryTool,
    SnippetTool,
    CleanURLTool,
    ShelfTool,
    ScratchpadTool,
    UnitConvertTool,
    ColorTool,
    MicControlTool,
    OutputAudioTool,
    PortManagerTool,
    HomebrewTool,
    CleanerTool,
    UninstallerTool,
    KeepAwakeTool,
    QuickTogglesTool,
    QuitAppsTool,
    SystemAlertsTool,
    MediaTools,
    AIAgentsTool,
)
