"""Workflow type definitions for J.A.R.V.I.S."""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Dict, List


class NodeType(str, Enum):
    AGENT = "agent"
    PROMPT = "prompt"
    TOOL = "tool"
    TRANSFORM = "transform"


@dataclass(slots=True)
class WorkflowNode:
    id: str
    node_type: NodeType = NodeType.TOOL
    tool: str = ""
    args: str = ""
    prompt: str = ""
    transform: str = ""
    depends_on: List[str] = field(default_factory=list)
    config: Dict[str, Any] = field(default_factory=dict)


@dataclass(slots=True)
class WorkflowEdge:
    source: str
    target: str


@dataclass(slots=True)
class WorkflowStepResult:
    node_id: str
    success: bool = True
    output: str = ""
    error: str = ""
    duration_seconds: float = 0.0


@dataclass(slots=True)
class WorkflowResult:
    workflow_name: str = ""
    success: bool = True
    steps: List[WorkflowStepResult] = field(default_factory=list)
    final_output: str = ""
    total_duration_seconds: float = 0.0
    unattended: bool = True


__all__ = [
    "NodeType",
    "WorkflowEdge",
    "WorkflowNode",
    "WorkflowResult",
    "WorkflowStepResult",
]
