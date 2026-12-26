"""
Comprehensive File & Permission Management Tools for J.A.R.V.I.S.
Supports reading, creating, moving, renaming, changing permissions (chmod),
and organizing files of any type across the user's workspace.
"""

import os
import shutil
import stat
from pathlib import Path

from .base import Tool, ToolResult


class ReadFileTool(Tool):
    """Read the contents of a file."""

    name = "read"
    description = "Read a file's contents (e.g., /read ~/notes.txt)"
    usage = "/read <filepath>"

    _MAX_SIZE = 50_000  # characters

    def execute(self, args: str) -> ToolResult:
        if not args.strip():
            return ToolResult(False, "", "Please specify a file path to inspect.")

        path = Path(os.path.expanduser(args.strip()))
        if not path.exists():
            return ToolResult(False, "", f"File does not exist: {path}")
        if not path.is_file():
            return ToolResult(False, "", f"Target is a directory, not a file: {path}")

        try:
            content = path.read_text(errors="replace")
            if len(content) > self._MAX_SIZE:
                content = content[: self._MAX_SIZE] + f"\n... [truncated at {self._MAX_SIZE} chars]"
            return ToolResult(True, f"── {path.name} ──\n{content}")
        except Exception as e:
            return ToolResult(False, "", f"Error reading file: {e}")


class WriteFileTool(Tool):
    """Create or overwrite a file with specified content."""

    name = "write"
    description = "Create or write to a file of any type (e.g., /write script.py print('hello'))"
    usage = "/write <filepath> <content>"

    def execute(self, args: str) -> ToolResult:
        raw = args.strip()
        if not raw:
            return ToolResult(False, "", "Usage: /write <filepath> [content]")

        parts = raw.split(None, 1)
        if parts[0] == "--force":
            if len(parts) < 2 or not parts[1].strip():
                return ToolResult(False, "", "Usage: /write [--force] <filepath> [content]")
            parts = parts[1].strip().split(None, 1)

        filepath = parts[0].strip("\"'")
        content = parts[1] if len(parts) > 1 else ""
        if content == "--force":
            content = ""
        elif content.startswith("--force "):
            content = content[len("--force "):]
        elif content.endswith(" --force"):
            content = content[:-len(" --force")]

        path = Path(os.path.expanduser(filepath))
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
            size = path.stat().st_size
            return ToolResult(True, f"Successfully written to {path} ({size} bytes).")
        except Exception as e:
            return ToolResult(False, "", f"Unable to write file {path}: {e}")


class MoveFileTool(Tool):
    """Move or rename a file or directory."""

    name = "mv"
    description = "Move or rename files or directories (e.g., /mv old.txt new.txt)"
    usage = "/mv <source> <destination>"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split()
        if len(parts) < 2:
            return ToolResult(False, "", "Usage: /mv <source> <destination>")

        src = Path(os.path.expanduser(parts[0]))
        dst = Path(os.path.expanduser(parts[1]))

        if not src.exists():
            return ToolResult(False, "", f"Source path does not exist: {src}")

        try:
            if dst.is_dir():
                target = dst / src.name
            else:
                dst.parent.mkdir(parents=True, exist_ok=True)
                target = dst

            shutil.move(str(src), str(target))
            return ToolResult(True, f"Successfully moved: {src} ➔ {target}")
        except Exception as e:
            return ToolResult(False, "", f"Failed to move file: {e}")


class ChmodTool(Tool):
    """Change permissions on a file or directory."""

    name = "chmod"
    description = "Adjust file/directory permissions (e.g., /chmod +x run.sh or /chmod 755 app.py)"
    usage = "/chmod <mode> <filepath>"

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(None, 1)
        if len(parts) < 2:
            return ToolResult(False, "", "Usage: /chmod <mode> <filepath> (e.g., /chmod +x script.sh or /chmod 644 file.txt)")

        mode_str, target_str = parts[0], parts[1].strip()
        path = Path(os.path.expanduser(target_str))

        if not path.exists():
            return ToolResult(False, "", f"Target path does not exist: {path}")

        try:
            current_mode = path.stat().st_mode
            if mode_str in ("+x", "u+x"):
                new_mode = current_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH
                path.chmod(new_mode)
            elif mode_str in ("-x", "u-x"):
                new_mode = current_mode & ~(stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
                path.chmod(new_mode)
            elif mode_str.isdigit() and len(mode_str) in (3, 4):
                octal_mode = int(mode_str, 8)
                path.chmod(octal_mode)
            else:
                return ToolResult(False, "", f"Unsupported permission format: '{mode_str}'. Use +x, -x, or octal (e.g., 755, 644).")

            perms = stat.filemode(path.stat().st_mode)
            return ToolResult(True, f"Updated permissions for {path.name}: {perms} ({oct(path.stat().st_mode)[-3:]})")
        except Exception as e:
            return ToolResult(False, "", f"Permission modification error: {e}")


class MakeDirTool(Tool):
    """Create a new directory tree."""

    name = "mkdir"
    description = "Create a directory or hierarchy (e.g., /mkdir ~/Projects/demo)"
    usage = "/mkdir <path>"

    def execute(self, args: str) -> ToolResult:
        target_str = args.strip()
        if not target_str:
            return ToolResult(False, "", "Usage: /mkdir <path>")

        path = Path(os.path.expanduser(target_str))
        try:
            path.mkdir(parents=True, exist_ok=True)
            return ToolResult(True, f"Directory ready: {path}")
        except Exception as e:
            return ToolResult(False, "", f"Directory creation failed: {e}")


class ListDirTool(Tool):
    """List directory contents with metadata and file permissions."""

    name = "ls"
    description = "List files in a directory (e.g., /ls ~/Documents)"
    usage = "/ls [directory]"

    def execute(self, args: str) -> ToolResult:
        target = Path(os.path.expanduser(args.strip() or "."))
        if not target.exists():
            return ToolResult(False, "", f"Directory not found: {target}")
        if not target.is_dir():
            return ToolResult(False, "", f"Not a directory: {target}")

        try:
            entries = sorted(target.iterdir(), key=lambda e: (not e.is_dir(), e.name.lower()))
            lines = [f"Contents of {target}:"]
            for entry in entries:
                if entry.name.startswith("."):
                    continue  # skip hidden
                prefix = "📁" if entry.is_dir() else "📄"
                perms = stat.filemode(entry.stat().st_mode)
                size = ""
                if entry.is_file():
                    s = entry.stat().st_size
                    if s < 1024:
                        size = f"  {s} B"
                    elif s < 1024 * 1024:
                        size = f"  {s/1024:.1f} KB"
                    else:
                        size = f"  {s/1024/1024:.1f} MB"
                lines.append(f"  {prefix} {perms} {entry.name:<24} {size}")
            if len(lines) == 1:
                lines.append("  (empty directory)")
            return ToolResult(True, "\n".join(lines))
        except PermissionError:
            return ToolResult(False, "", f"Permission denied accessing: {target}")
