"""
Apple Music Control Tool for J.A.R.V.I.S.
Controls native macOS Music.app via AppleScript (osascript).
"""

import platform
import subprocess
from typing import Any

from .base import Tool, ToolResult


class AppleMusicTool(Tool):
    """Control Apple Music playback and telemetry."""

    name = "music"
    description = "Control Apple Music (/music [play | pause | next | prev | status | vol <0-100> | play <song>])"
    usage = "/music [play | pause | next | prev | status | vol <0-100> | play <song>]"

    def execute(self, args: str) -> ToolResult:
        if platform.system() != "Darwin":
            return ToolResult(False, "", "Apple Music automation is only available on macOS systems.")

        subcmd = args.strip()

        # Default or status
        if not subcmd or subcmd in ("status", "state", "now", "current"):
            return self._get_status()

        # Play / Resume
        if subcmd == "play":
            return self._play_or_resume()

        # Play specific song or artist
        if subcmd.startswith("play "):
            song_query = subcmd[5:].strip()
            return self._play_track(song_query)

        # Pause
        if subcmd in ("pause", "stop"):
            return self._pause()

        # Next / Skip
        if subcmd in ("next", "skip"):
            return self._next_track()

        # Previous
        if subcmd in ("prev", "previous", "back"):
            return self._previous_track()

        # Volume
        if subcmd.startswith("vol ") or subcmd.startswith("volume "):
            val_str = subcmd.split(None, 1)[1].strip()
            return self._set_volume(val_str)

        # Playlist
        if subcmd.startswith("playlist "):
            playlist_name = subcmd[9:].strip()
            return self._play_playlist(playlist_name)

        return ToolResult(
            False,
            "",
            f"Unrecognised music directive '{subcmd}'. Usage: /music [play | pause | next | prev | status | vol <0-100> | play <track>]",
        )

    # ── Command Implementations ──────────────────────────────

    def _get_status(self) -> ToolResult:
        """Query currently playing track, artist, album, and volume."""
        script = """
        tell application "Music"
            try
                set pState to player state as string
                set sVol to sound volume as string
                if pState is "playing" or pState is "paused" then
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & sVol
                else
                    return pState & "|||||||||" & sVol
                end if
            on error errText
                return "ERROR|||" & errText
            end try
        end tell
        """
        out = self._run_applescript(script)
        if out.startswith("ERROR"):
            return ToolResult(False, "", f"Unable to interface with Music.app: {out}")

        parts = out.split("|||")
        state = parts[0] if len(parts) > 0 else "unknown"
        vol = parts[4] if len(parts) > 4 else "?"

        if state in ("playing", "paused") and len(parts) >= 4:
            track = parts[1]
            artist = parts[2]
            album = parts[3]
            state_icon = "▶" if state == "playing" else "⏸"
            msg = (
                f"── Apple Music Telemetry ──\n"
                f"{state_icon} Status:  {state.upper()}\n"
                f"🎵 Track:   {track}\n"
                f"👤 Artist:  {artist}\n"
                f"💿 Album:   {album}\n"
                f"🔊 Volume:  {vol}%"
            )
            return ToolResult(True, msg)
        else:
            return ToolResult(True, f"Apple Music is currently {state.upper()} (Volume: {vol}%).")

    def _play_or_resume(self) -> ToolResult:
        script = 'tell application "Music" to play'
        self._run_applescript(script)
        return self._get_status()

    def _pause(self) -> ToolResult:
        script = 'tell application "Music" to pause'
        self._run_applescript(script)
        return ToolResult(True, "Apple Music playback paused, Sir.")

    def _next_track(self) -> ToolResult:
        script = """
        tell application "Music"
            next track
            delay 0.3
        end tell
        """
        self._run_applescript(script)
        return self._get_status()

    def _previous_track(self) -> ToolResult:
        script = """
        tell application "Music"
            previous track
            delay 0.3
        end tell
        """
        self._run_applescript(script)
        return self._get_status()

    def _set_volume(self, val_str: str) -> ToolResult:
        try:
            val = int(val_str)
            val = max(0, min(100, val))
        except ValueError:
            return ToolResult(False, "", "Please specify volume as an integer between 0 and 100.")

        script = f'tell application "Music" to set sound volume to {val}'
        self._run_applescript(script)
        return ToolResult(True, f"Apple Music volume set to {val}%, Sir.")

    def _play_track(self, song_query: str) -> ToolResult:
        """Search tracks in the library and play the first match."""
        # Sanitize double quotes for AppleScript
        sanitized = song_query.replace('"', '\\"')
        script = f'''
        tell application "Music"
            try
                set matched to (every track whose name contains "{sanitized}")
                if (count of matched) > 0 then
                    play item 1 of matched
                    delay 0.2
                    return "PLAYING|||" & (name of item 1 of matched) & "|||" & (artist of item 1 of matched)
                else
                    return "NOT_FOUND"
                end if
            on error err
                return "ERROR|||" & err
            end try
        end tell
        '''
        res = self._run_applescript(script)
        if res.startswith("PLAYING"):
            parts = res.split("|||")
            name = parts[1] if len(parts) > 1 else song_query
            artist = parts[2] if len(parts) > 2 else ""
            return ToolResult(True, f"Now playing: '{name}' by {artist}, Sir.")
        elif res == "NOT_FOUND":
            return ToolResult(True, f"No tracks matching '{song_query}' found in your local library, Sir.")
        else:
            return ToolResult(False, "", f"Music execution difficulty: {res}")

    def _play_playlist(self, playlist_name: str) -> ToolResult:
        sanitized = playlist_name.replace('"', '\\"')
        script = f'''
        tell application "Music"
            try
                if exists user playlist "{sanitized}" then
                    play user playlist "{sanitized}"
                    return "OK"
                else
                    return "NOT_FOUND"
                end if
            on error err
                return "ERROR|||" & err
            end try
        end tell
        '''
        res = self._run_applescript(script)
        if res == "OK":
            return ToolResult(True, f"Initiated playback for playlist '{playlist_name}', Sir.")
        elif res == "NOT_FOUND":
            return ToolResult(True, f"Playlist '{playlist_name}' was not found in Apple Music, Sir.")
        else:
            return ToolResult(False, "", f"Music execution difficulty: {res}")

    @staticmethod
    def _run_applescript(script: str) -> str:
        try:
            res = subprocess.run(
                ["osascript", "-e", script],
                capture_output=True,
                text=True,
                timeout=5,
            )
            return res.stdout.strip()
        except Exception as e:
            return f"ERROR: {e}"
