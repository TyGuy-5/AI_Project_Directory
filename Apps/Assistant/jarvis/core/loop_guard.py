"""Pure-Python agent loop guard for J.A.R.V.I.S.

Detects and breaks degenerate tool-calling loops:
1. SHA-256 identical-call cap
2. Per-tool poll budget
3. Sliding-window ping-pong detection (A-B-A-B and A-B-C-A-B-C)
4. 4-stage context overflow compression
"""

from __future__ import annotations

import hashlib
import json
from collections import deque
from dataclasses import dataclass, field
from typing import Any


@dataclass(slots=True)
class LoopGuardConfig:
    enabled: bool = True
    max_identical_calls: int = 3
    ping_pong_window: int = 6
    poll_tool_budget: int = 5
    max_context_messages: int = 100
    warn_before_block: bool = True


@dataclass(slots=True)
class LoopVerdict:
    blocked: bool = False
    reason: str = ""
    warned: bool = False
    _warn_key: str = field(default="", repr=False, compare=False)


class LoopGuard:
    """Detect and prevent degenerate multi-step tool-calling loops."""

    def __init__(self, config: LoopGuardConfig | None = None):
        self._config = config or LoopGuardConfig()
        self._call_counts: dict[str, int] = {}
        self._tool_sequence: deque[str] = deque(
            maxlen=max(4, self._config.ping_pong_window * 2)
        )
        self._per_tool_counts: dict[str, int] = {}
        self._warned_cycles: set[str] = set()

    @staticmethod
    def _serialize_args(arguments: Any) -> str:
        if isinstance(arguments, str):
            return arguments
        try:
            return json.dumps(arguments, sort_keys=True, default=str)
        except Exception:
            return str(arguments)

    def check_call(self, tool_name: str, arguments: Any = "") -> LoopVerdict:
        """Check whether a tool call should proceed, warn, or be blocked."""
        if not self._config.enabled:
            return LoopVerdict()

        serialized = self._serialize_args(arguments)
        call_hash = hashlib.sha256(f"{tool_name}:{serialized}".encode()).hexdigest()[:16]
        self._call_counts[call_hash] = self._call_counts.get(call_hash, 0) + 1

        verdict = LoopVerdict()
        if self._call_counts[call_hash] > self._config.max_identical_calls:
            verdict = LoopVerdict(
                blocked=True,
                reason=(
                    f"Identical call to '{tool_name}' repeated "
                    f"{self._call_counts[call_hash]} times "
                    f"(max {self._config.max_identical_calls})."
                ),
            )
            verdict._warn_key = f"identical:{call_hash}"
        else:
            self._per_tool_counts[tool_name] = (
                self._per_tool_counts.get(tool_name, 0) + 1
            )
            if self._per_tool_counts[tool_name] > self._config.poll_tool_budget:
                verdict = LoopVerdict(
                    blocked=True,
                    reason=(
                        f"Tool '{tool_name}' exceeded poll budget "
                        f"({self._config.poll_tool_budget})."
                    ),
                )
                verdict._warn_key = f"poll:{tool_name}"
            else:
                self._tool_sequence.append(tool_name)
                if (
                    len(self._tool_sequence) >= self._config.ping_pong_window
                    and self._detect_ping_pong()
                ):
                    verdict = LoopVerdict(
                        blocked=True,
                        reason="Repetitive tool-calling pattern detected (ping-pong).",
                    )
                    verdict._warn_key = "ping_pong"

        if verdict.blocked and self._config.warn_before_block:
            key = verdict._warn_key or verdict.reason
            if key not in self._warned_cycles:
                self._warned_cycles.add(key)
                return LoopVerdict(blocked=False, warned=True, reason=verdict.reason)

        return verdict

    def _detect_ping_pong(self) -> bool:
        seq = list(self._tool_sequence)
        n = len(seq)
        for period in (2, 3):
            if n >= period * 2:
                tail = seq[-period * 2 :]
                pattern = tail[:period]
                if len(set(pattern)) > 1 and all(
                    tail[i] == pattern[i % period] for i in range(len(tail))
                ):
                    return True
        return False

    @staticmethod
    def _msg_role(msg: Any) -> str | None:
        if isinstance(msg, dict):
            return msg.get("role")
        return getattr(msg, "role", None)

    @staticmethod
    def _truncate_tool_msg(msg: Any) -> Any:
        if isinstance(msg, dict):
            copy = dict(msg)
            copy["content"] = "[Tool result truncated]"
            return copy
        return msg

    def compress_context(self, messages: list[Any]) -> list[Any]:
        """Apply 4-stage overflow recovery while preserving system messages."""
        limit = self._config.max_context_messages
        if len(messages) <= limit:
            return list(messages)

        # Stage 1: Truncate old tool messages in the first half
        threshold = len(messages) // 2
        compressed = [
            self._truncate_tool_msg(m)
            if i < threshold and self._msg_role(m) == "tool"
            else m
            for i, m in enumerate(messages)
        ]
        if len(compressed) <= limit:
            return compressed

        # Stage 2: Sliding window preserving system messages
        system_msgs = [m for m in compressed if self._msg_role(m) == "system"]
        non_system = [m for m in compressed if self._msg_role(m) != "system"]
        window_size = max(1, limit - len(system_msgs))
        if len(non_system) > window_size:
            non_system = non_system[-window_size:]
        compressed = system_msgs + non_system
        if len(compressed) <= limit:
            return compressed

        # Stage 3: Drop middle entries
        keep_start = max(len(system_msgs), len(compressed) // 10)
        keep_end = max(1, len(compressed) // 2)
        compressed = compressed[:keep_start] + compressed[-keep_end:]
        if len(compressed) <= limit:
            return compressed

        # Stage 4: Extreme fallback — system + last 4 non-system entries
        sys_final = [m for m in compressed if self._msg_role(m) == "system"]
        tail = [m for m in compressed if self._msg_role(m) != "system"]
        return sys_final + tail[-4:]

    def reset(self) -> None:
        self._call_counts.clear()
        self._tool_sequence.clear()
        self._per_tool_counts.clear()
        self._warned_cycles.clear()


__all__ = ["LoopGuard", "LoopGuardConfig", "LoopVerdict"]
