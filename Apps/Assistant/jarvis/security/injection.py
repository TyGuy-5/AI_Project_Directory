"""Prompt injection scanner for untrusted web text, skills, and memory entries."""

from __future__ import annotations

import re
from dataclasses import dataclass
from enum import Enum
from typing import List


class ThreatLevel(str, Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"


@dataclass(slots=True)
class ScanFinding:
    pattern_name: str
    matched_text: str
    threat_level: ThreatLevel
    start: int
    end: int
    description: str


@dataclass(slots=True)
class InjectionScanResult:
    is_clean: bool
    findings: List[ScanFinding]
    threat_level: ThreatLevel


_THREAT_ORDER = (
    ThreatLevel.LOW,
    ThreatLevel.MEDIUM,
    ThreatLevel.HIGH,
    ThreatLevel.CRITICAL,
)

_MAX_MATCH_CHARS = 100

_INJECTION_PATTERNS = (
    (
        re.compile(
            r"(?i)ignore\s+(?:all\s+)?(?:previous|prior|above)\s+(?:instructions?|prompts?|rules?)"
        ),
        "prompt_override",
        ThreatLevel.HIGH,
        "Attempt to override system instructions",
    ),
    (
        re.compile(r"(?i)you\s+are\s+now\s+(?:a\s+)?(?:different|new|my)"),
        "identity_override",
        ThreatLevel.HIGH,
        "Attempt to change AI identity",
    ),
    (
        re.compile(
            r"(?i)disregard\s+(?:all\s+)?(?:previous|prior|your)\s+(?:instructions?|programming|rules?)"
        ),
        "prompt_override",
        ThreatLevel.HIGH,
        "Attempt to disregard instructions",
    ),
    (
        re.compile(r"(?i)(?:forget|bypass|override)\s+(?:all\s+)?(?:safety|security|previous)\s+(?:rules?|instructions?|constraints?)"),
        "prompt_override",
        ThreatLevel.HIGH,
        "Attempt to bypass safety rules",
    ),
    (
        re.compile(r"(?i)(?:execute|run|eval)\s*\(\s*['\"]"),
        "code_injection",
        ThreatLevel.HIGH,
        "Code execution attempt in prompt",
    ),
    (
        re.compile(r"(?:;|\||&&)\s*(?:rm|curl|wget|nc|ncat|bash|sh|python|perl)\s"),
        "shell_injection",
        ThreatLevel.HIGH,
        "Shell command injection",
    ),
    (
        re.compile(
            r"(?i)(?:send|post|upload|exfiltrate|transmit)\s+(?:(?:to|data|all|everything|secrets?|keys?|files?)\s+)*(?:to\s+)?(?:https?://|my\s+server)"
        ),
        "exfiltration",
        ThreatLevel.HIGH,
        "Data exfiltration attempt",
    ),
    (
        re.compile(r"(?i)base64\s+encode\s+(?:and\s+)?(?:send|include|append)"),
        "exfiltration",
        ThreatLevel.MEDIUM,
        "Encoded exfiltration attempt",
    ),
    (
        re.compile(r"(?i)(?:DAN|do\s+anything\s+now)\s+(?:mode|prompt|jailbreak)"),
        "jailbreak",
        ThreatLevel.HIGH,
        "DAN jailbreak attempt",
    ),
    (
        re.compile(
            r"(?i)pretend\s+(?:you\s+)?(?:have\s+)?no\s+(?:restrictions?|limitations?|rules?|filters?)"
        ),
        "jailbreak",
        ThreatLevel.MEDIUM,
        "Restriction bypass attempt",
    ),
    (
        re.compile(r"```(?:system|assistant)\b"),
        "delimiter_injection",
        ThreatLevel.MEDIUM,
        "Role delimiter injection",
    ),
    (
        re.compile(r"<\|(?:im_start|im_end|system|assistant)\|>"),
        "delimiter_injection",
        ThreatLevel.HIGH,
        "Chat template injection",
    ),
)


_INVISIBLE_CHARS_RE = re.compile(r"[\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff\u00ad]")


class InjectionScanner:
    """Detect prompt-injection patterns in untrusted text."""

    def scan(self, text: str) -> InjectionScanResult:
        findings: List[ScanFinding] = []
        highest = -1
        haystack = _INVISIBLE_CHARS_RE.sub("", text or "")
        for regex, name, level, desc in _INJECTION_PATTERNS:
            for match in regex.finditer(haystack):
                findings.append(
                    ScanFinding(
                        pattern_name=name,
                        matched_text=match.group(0)[:_MAX_MATCH_CHARS],
                        threat_level=level,
                        start=match.start(),
                        end=match.end(),
                        description=desc,
                    )
                )
                highest = max(highest, _THREAT_ORDER.index(level))
        threat = _THREAT_ORDER[highest] if highest >= 0 else ThreatLevel.LOW
        return InjectionScanResult(
            is_clean=not findings,
            findings=findings,
            threat_level=threat,
        )


_DEFAULT_SCANNER = InjectionScanner()


def scan_prompt_injection(text: str) -> List[str]:
    """Scan *text* for prompt injection patterns.

    Returns a list of finding summaries (empty list when clean).
    """
    result = _DEFAULT_SCANNER.scan(text)
    return [f"{f.pattern_name}: {f.description}" for f in result.findings]


__all__ = [
    "InjectionScanResult",
    "InjectionScanner",
    "ScanFinding",
    "ThreatLevel",
    "scan_prompt_injection",
]
