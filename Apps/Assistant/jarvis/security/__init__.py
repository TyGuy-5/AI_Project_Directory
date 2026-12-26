"""Security & safety primitives for J.A.R.V.I.S."""

from .file_utils import secure_create, secure_mkdir, secure_write_json, secure_write_text
from .injection import InjectionScanner, InjectionScanResult, ScanFinding, ThreatLevel, scan_prompt_injection
from .phone_link import HEADER, LOCAL_HOSTS, extract_phone_token, host_of, is_local, pair, paired, unpair, verify
from .safety import (
    HIDDEN,
    ActionAuditLog,
    ConfirmationManager,
    PendingConfirmation,
    is_hard_blocked_shell,
    looks_secret,
    needs_shell_confirmation,
    needs_tool_confirmation,
    redact,
)
from .ssrf import check_ssrf, is_private_ip

__all__ = [
    "ActionAuditLog",
    "ConfirmationManager",
    "HEADER",
    "HIDDEN",
    "InjectionScanResult",
    "InjectionScanner",
    "LOCAL_HOSTS",
    "PendingConfirmation",
    "ScanFinding",
    "ThreatLevel",
    "check_ssrf",
    "extract_phone_token",
    "host_of",
    "is_hard_blocked_shell",
    "is_local",
    "is_private_ip",
    "looks_secret",
    "needs_shell_confirmation",
    "needs_tool_confirmation",
    "pair",
    "paired",
    "redact",
    "scan_prompt_injection",
    "secure_create",
    "secure_mkdir",
    "secure_write_json",
    "secure_write_text",
    "unpair",
    "verify",
]
