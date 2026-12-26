"""Companion / Phone Link authentication middleware helpers.

Local requests (loopback remote_addr + local Host header + no proxy forwarding
headers) are permitted directly; remote or proxied requests must present a valid
``X-Jarvis-Phone`` token matching ``<config_dir>/phone.key`` via constant-time
comparison.
"""

from __future__ import annotations

import secrets
from pathlib import Path
from typing import Any, Mapping

from ..core.paths import get_config_dir
from .file_utils import secure_write_text

HEADER = "X-Jarvis-Phone"
HEADER_LOWER = "x-jarvis-phone"
LOCAL_HOSTS = frozenset({"127.0.0.1", "localhost", "[::1]"})
LOCAL_REMOTE_ADDRS = frozenset({"127.0.0.1", "::1", None})


def _key_path() -> Path:
    return get_config_dir() / "phone.key"


def paired() -> bool:
    """Return True if a companion pairing key exists."""
    return _key_path().exists()


def pair() -> str:
    """Return the existing pairing key or generate a new one (0600 permissions)."""
    path = _key_path()
    if not path.exists():
        token = secrets.token_urlsafe(24)
        secure_write_text(path, token, mode=0o600)
        return token
    return path.read_text(encoding="utf-8").strip()


def unpair() -> None:
    """Delete the pairing key, immediately revoking all paired devices."""
    _key_path().unlink(missing_ok=True)


def verify(token: str | None) -> bool:
    """Verify *token* against the stored pairing key using constant-time compare."""
    path = _key_path()
    if not token or not path.exists():
        return False
    expected = path.read_text(encoding="utf-8").strip()
    if not expected:
        return False
    return secrets.compare_digest(token.strip(), expected)


def host_of(header: str | None) -> str:
    """Extract hostname without port from a validated Host header value.

    Returns an empty string for malformed headers (userinfo ``@``, whitespace,
    path separators, extra colons, or invalid/out-of-range ports).
    """
    raw = (header or "").strip().lower()
    if not raw or any(ch in raw for ch in ("@", "/", "\\", "?", "#")) or any(ch.isspace() for ch in raw):
        return ""
    if raw.startswith("["):
        end = raw.find("]")
        if end == -1:
            return ""
        rest = raw[end + 1 :]
        if rest:
            if not rest.startswith(":"):
                return ""
            port_str = rest[1:]
            if not port_str.isdigit() or not (1 <= int(port_str) <= 65535):
                return ""
        return raw[: end + 1]
    parts = raw.split(":")
    if len(parts) > 2:
        return ""
    if len(parts) == 2:
        port_str = parts[1]
        if not port_str.isdigit() or not (1 <= int(port_str) <= 65535):
            return ""
    return parts[0]


def _header_get(headers: Mapping[str, Any] | Any, name: str) -> str | None:
    if headers is None:
        return None
    if hasattr(headers, "get"):
        val = headers.get(name)
        if val is not None:
            return str(val)
        lower_name = name.lower()
        for k, v in headers.items():
            if str(k).lower() == lower_name:
                return str(v) if v is not None else None
    return None


def is_local(remote_addr: str | None, headers: Mapping[str, Any] | Any) -> bool:
    """Return True iff the request originates locally without proxy forwarding.

    Requires:
    - ``remote_addr in ("127.0.0.1", "::1", None)``
    - ``host_of(Host) in LOCAL_HOSTS``
    - Neither ``X-Forwarded-For`` nor ``Tailscale-User-Login`` present
    """
    if remote_addr not in LOCAL_REMOTE_ADDRS:
        return False
    host = host_of(_header_get(headers, "Host"))
    if host not in LOCAL_HOSTS:
        return False
    if _header_get(headers, "X-Forwarded-For"):
        return False
    if _header_get(headers, "Tailscale-User-Login"):
        return False
    return True


def extract_phone_token(headers: Mapping[str, Any] | Any) -> str | None:
    """Read the companion token from request headers (case-insensitive)."""
    return _header_get(headers, HEADER)


__all__ = [
    "HEADER",
    "HEADER_LOWER",
    "LOCAL_HOSTS",
    "extract_phone_token",
    "host_of",
    "is_local",
    "pair",
    "paired",
    "unpair",
    "verify",
]
