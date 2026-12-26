"""Secure file and directory creation helpers for J.A.R.V.I.S.

All sensitive runtime files under the Jarvis home directory are created with
restrictive owner-only permissions (0700 directories, 0600 files).
"""

from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path
from typing import Any


def secure_mkdir(path: Path, mode: int = 0o700) -> Path:
    """Create a directory (and parents) and enforce *mode* permissions."""
    path = Path(path)
    path.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(path, mode)
    except OSError:
        pass
    return path


def secure_create(path: Path, mode: int = 0o600) -> Path:
    """Ensure *path* exists with restrictive permissions (0700 parent, 0600 file)."""
    path = Path(path)
    secure_mkdir(path.parent, mode=0o700)
    if not path.exists():
        fd = os.open(path, os.O_CREAT | os.O_WRONLY, mode)
        os.close(fd)
    try:
        os.chmod(path, mode)
    except OSError:
        pass
    return path


def secure_write_text(
    path: Path,
    content: str,
    *,
    mode: int = 0o600,
    encoding: str = "utf-8",
) -> Path:
    """Atomically write *content* to *path* with owner-only permissions."""
    path = Path(path)
    secure_mkdir(path.parent, mode=0o700)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{path.name}.",
        suffix=".tmp",
        dir=str(path.parent),
    )
    tmp_path = Path(tmp_name)
    try:
        if hasattr(os, "fchmod"):
            os.fchmod(fd, mode)
        with os.fdopen(fd, "w", encoding=encoding) as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_path, path)
        os.chmod(path, mode)
    except Exception:
        try:
            os.close(fd)
        except OSError:
            pass
        tmp_path.unlink(missing_ok=True)
        raise
    return path


def secure_write_json(path: Path, payload: Any, *, mode: int = 0o600) -> Path:
    """Atomically persist *payload* as JSON with owner-only permissions."""
    return secure_write_text(
        path,
        json.dumps(payload, indent=2, default=str),
        mode=mode,
        encoding="utf-8",
    )


__all__ = [
    "secure_create",
    "secure_mkdir",
    "secure_write_json",
    "secure_write_text",
]
