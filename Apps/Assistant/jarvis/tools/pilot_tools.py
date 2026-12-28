"""macOS UI Automation Pilot Tool for J.A.R.V.I.S.

Adapts OpenUltron's single-line command protocol (`open`, `click`, `type`,
`press`, `scroll`, `wait`, `done`) to macOS AppleScript / `System Events`.

Safety guards:
- Blocks sensitive credential & banking applications (`Keychain Access`,
  `Passwords`, `1Password`, banking sites/apps).
- Blocks secret/credential input via `looks_secret()`.
- Verifies macOS Accessibility permission cleanly before live UI actions.
- Supports `dry_run=True` / `--dry-run` for deterministic testing and previewing.
- Live execution is confirmation-gated by `safety.needs_tool_confirmation()`.
"""

from __future__ import annotations

import platform
import re
import shlex
import subprocess
import time
from dataclasses import dataclass
from typing import Any

from ..security.safety import looks_secret, risky_kind
from .base import Tool, ToolResult

BLOCKED_SENSITIVE_APPS = (
    "keychain access",
    "passwords",
    "1password",
    "bitwarden",
    "lastpass",
    "dashlane",
    "keepass",
    "bank",
    "chase",
    "wells fargo",
    "bank of america",
    "citibank",
    "capital one",
    "american express",
    "amex",
    "paypal",
    "venmo",
    "coinbase",
    "schwab",
    "fidelity",
)

_CMD_RE = re.compile(
    r"^(?P<cmd>open|click|type|press|scroll|wait|done)\b\s*(?P<rest>.*)$",
    re.I,
)
_QUOTED_RE = re.compile(r'"((?:[^"\\]|\\.)*)"')

_KEY_CODES: dict[str, int] = {
    "return": 36,
    "enter": 36,
    "tab": 48,
    "space": 49,
    "delete": 51,
    "backspace": 51,
    "escape": 53,
    "esc": 53,
    "left": 123,
    "right": 124,
    "down": 125,
    "up": 126,
    "pageup": 116,
    "pagedown": 121,
    "home": 115,
    "end": 119,
}

_MODIFIER_MAP: dict[str, str] = {
    "cmd": "command down",
    "command": "command down",
    "ctrl": "control down",
    "control": "control down",
    "alt": "option down",
    "opt": "option down",
    "option": "option down",
    "shift": "shift down",
}


@dataclass(slots=True)
class PilotCommand:
    verb: str
    params: dict[str, Any]


def is_blocked_sensitive_app(target: str) -> str | None:
    """Return a block reason if *target* references a sensitive app/domain."""
    lower = (target or "").strip().lower()
    if not lower:
        return None
    for blocked in BLOCKED_SENSITIVE_APPS:
        if blocked in lower:
            return f"Blocked sensitive application or domain: '{blocked}'"
    return None


def parse_pilot_line(line: str) -> PilotCommand | None:
    """Parse a single Pilot protocol line into a `PilotCommand`."""
    cleaned = line.strip().strip("`").strip()
    if not cleaned:
        return None
    m = _CMD_RE.match(cleaned)
    if not m:
        return None
    verb = m.group("cmd").lower()
    rest = m.group("rest").strip()
    q = _QUOTED_RE.search(rest)
    quoted_text = q.group(1).replace('\\"', '"') if q else ""

    if verb == "open":
        target = quoted_text or rest
        return PilotCommand("open", {"target": target}) if target else None

    if verb == "click":
        name = quoted_text or re.sub(r"\b(?:double|right)\b", "", rest, flags=re.I).strip()
        if not name:
            return None
        return PilotCommand(
            "click",
            {
                "name": name,
                "double": "double" in rest.lower(),
                "right": "right" in rest.lower(),
            },
        )

    if verb == "type":
        text = quoted_text or rest
        return PilotCommand("type", {"text": text}) if text else None

    if verb == "press":
        keys = (quoted_text or rest).strip().lower().replace(" ", "")
        return PilotCommand("press", {"keys": keys}) if keys else None

    if verb == "scroll":
        direction = "up" if "up" in rest.lower() else "down"
        return PilotCommand("scroll", {"direction": direction})

    if verb == "wait":
        ms_match = re.search(r"\d+", rest)
        ms = min(max(int(ms_match.group(0)) if ms_match else 500, 0), 3000)
        return PilotCommand("wait", {"ms": ms})

    if verb == "done":
        summary = quoted_text or rest or "Completed."
        return PilotCommand("done", {"summary": summary})

    return None


def parse_pilot_script(raw: str) -> tuple[list[PilotCommand], list[str]]:
    """Parse one or more Pilot command lines (separated by newline or `;`)."""
    commands: list[PilotCommand] = []
    errors: list[str] = []
    for chunk in re.split(r"[\r\n]+", raw.strip()):
        stripped = chunk.strip()
        if not stripped:
            continue
        cmd = parse_pilot_line(stripped)
        if cmd is None:
            errors.append(f"Unrecognized pilot command: {stripped}")
        else:
            commands.append(cmd)
    return commands, errors


def check_accessibility() -> tuple[bool, str]:
    """Check whether macOS Accessibility automation is permitted for System Events."""
    if platform.system() != "Darwin":
        return False, "Pilot UI automation requires macOS."
    try:
        proc = subprocess.run(
            [
                "osascript",
                "-e",
                'tell application "System Events" to get name of first application process whose frontmost is true',
            ],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if proc.returncode == 0:
            return True, proc.stdout.strip()
        err = (proc.stderr or proc.stdout or "").strip()
        if "not allowed assistive access" in err.lower() or "-1719" in err or "-25211" in err:
            return (
                False,
                "macOS Accessibility permission is required. Enable it in "
                "System Settings -> Privacy & Security -> Accessibility.",
            )
        return False, f"System Events unavailable: {err or 'unknown error'}"
    except Exception as exc:
        return False, f"Accessibility check failed: {exc}"


def _escape_applescript(text: str) -> str:
    return text.replace("\\", "\\\\").replace('"', '\\"')


class PilotTool(Tool):
    """Execute or dry-run macOS UI automation commands via AppleScript System Events."""

    name = "pilot"
    description = (
        "macOS UI automation via System Events "
        "(open, click, type, press, scroll, wait, done; add --dry-run to preview)"
    )
    usage = '/pilot [--dry-run] <open "App"|click "Button"|type "text"|press enter|scroll down|wait 500|done "msg">'

    def execute(self, args: str, *, dry_run: bool = False) -> ToolResult:
        raw = args.strip()
        if not raw:
            return ToolResult(False, "", f"Usage: {self.usage}")

        # Detect --dry-run flag anywhere in arguments
        if re.search(r"(?:^|\s)--dry-run(?:\s|$)", raw):
            dry_run = True
            raw = re.sub(r"(?:^|\s)--dry-run(?=\s|$)", " ", raw).strip()

        if not raw:
            return ToolResult(False, "", f"Usage: {self.usage}")

        commands, errors = parse_pilot_script(raw)
        if errors or not commands:
            msg = "; ".join(errors) if errors else f"Usage: {self.usage}"
            return ToolResult(False, "", msg)

        # Security validation across all parsed commands
        for cmd in commands:
            if cmd.verb == "open":
                blocked = is_blocked_sensitive_app(cmd.params["target"])
                if blocked:
                    return ToolResult(False, "", blocked)
            elif cmd.verb == "type":
                text = cmd.params["text"]
                if looks_secret(text):
                    return ToolResult(False, "", "Blocked: Pilot will not type credentials, OTPs, or secrets.")

        if dry_run:
            plan = [f"  {i}. {c.verb} {c.params}" for i, c in enumerate(commands, 1)]
            return ToolResult(
                True,
                "── Pilot Dry-Run Plan (no UI actions executed) ──\n" + "\n".join(plan),
            )

        ok, detail = check_accessibility()
        if not ok:
            return ToolResult(False, "", detail)

        # Also check frontmost app isn't a blocked sensitive app
        blocked_front = is_blocked_sensitive_app(detail)
        if blocked_front:
            return ToolResult(False, "", f"{blocked_front} (currently frontmost)")

        executed_log: list[str] = []
        for cmd in commands:
            ok_step, step_msg = self._run_command(cmd)
            if not ok_step:
                return ToolResult(False, "\n".join(executed_log), step_msg)
            executed_log.append(step_msg)
            if cmd.verb == "done":
                break

        return ToolResult(True, "\n".join(executed_log))

    def _run_command(self, cmd: PilotCommand) -> tuple[bool, str]:
        verb = cmd.verb
        p = cmd.params

        if verb == "open":
            target = p["target"]
            try:
                if target.startswith(("http://", "https://")):
                    subprocess.run(["open", target], check=True, capture_output=True, timeout=10)
                else:
                    res = subprocess.run(["open", "-a", target], capture_output=True, text=True, timeout=10)
                    if res.returncode != 0:
                        subprocess.run(["open", target], check=True, capture_output=True, timeout=10)
                return True, f"open: {target}"
            except Exception as exc:
                return False, f"Pilot failed to open '{target}': {exc}"

        if verb == "wait":
            ms = int(p["ms"])
            time.sleep(ms / 1000.0)
            return True, f"wait: {ms}ms"

        if verb == "done":
            return True, f"done: {p['summary']}"

        if verb == "type":
            safe = _escape_applescript(p["text"])
            script = f'tell application "System Events" to keystroke "{safe}"'
            return self._osascript(script, f"type: {len(p['text'])} chars")

        if verb == "press":
            keys = p["keys"]
            parts = [k for k in keys.split("+") if k]
            if not parts:
                return False, "No keys provided for press"
            key_token = parts[-1]
            mods = [_MODIFIER_MAP[m] for m in parts[:-1] if m in _MODIFIER_MAP]
            using_clause = f" using {{{', '.join(mods)}}}" if mods else ""
            if key_token in _KEY_CODES:
                script = f'tell application "System Events" to key code {_KEY_CODES[key_token]}{using_clause}'
            else:
                safe_key = _escape_applescript(key_token)
                script = f'tell application "System Events" to keystroke "{safe_key}"{using_clause}'
            return self._osascript(script, f"press: {keys}")

        if verb == "scroll":
            code = _KEY_CODES["pageup"] if p["direction"] == "up" else _KEY_CODES["pagedown"]
            script = f'tell application "System Events" to key code {code}'
            return self._osascript(script, f"scroll: {p['direction']}")

        if verb == "click":
            risk = risky_kind(p["name"])
            if risk:
                summary_prefix = f"click [RISKY:{risk}]: "
            else:
                summary_prefix = "click: "
            safe_name = _escape_applescript(p["name"])
            script = (
                'tell application "System Events"\n'
                '  set frontProc to first application process whose frontmost is true\n'
                '  tell frontProc\n'
                '    tell window 1\n'
                f'      if exists button "{safe_name}" then\n'
                f'        click button "{safe_name}"\n'
                '      else\n'
                f'        click (first UI element whose name is "{safe_name}")\n'
                '      end if\n'
                '    end tell\n'
                '  end tell\n'
                'end tell'
            )
            return self._osascript(script, f"{summary_prefix}{p['name']}")

        return False, f"Unsupported pilot verb: {verb}"

    @staticmethod
    def _osascript(script: str, summary: str) -> tuple[bool, str]:
        try:
            proc = subprocess.run(
                ["osascript", "-e", script],
                capture_output=True,
                text=True,
                timeout=10,
            )
            if proc.returncode != 0:
                err = (proc.stderr or proc.stdout or "").strip()
                return False, f"AppleScript error ({summary}): {err}"
            return True, summary
        except Exception as exc:
            return False, f"AppleScript execution failed ({summary}): {exc}"


__all__ = [
    "BLOCKED_SENSITIVE_APPS",
    "PilotCommand",
    "PilotTool",
    "check_accessibility",
    "is_blocked_sensitive_app",
    "parse_pilot_line",
    "parse_pilot_script",
]
