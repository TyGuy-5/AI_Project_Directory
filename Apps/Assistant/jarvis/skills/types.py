"""Skill manifest and step definitions for J.A.R.V.I.S."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional


@dataclass(slots=True)
class SkillStep:
    """Optional structured step in a skill pipeline."""

    tool_name: str = ""
    skill_name: str = ""
    arguments_template: str = "{}"
    output_key: str = ""


@dataclass(slots=True)
class SkillManifest:
    """Normalized manifest parsed from ``SKILL.md``."""

    name: str
    version: str = "0.1.0"
    description: str = ""
    author: str = ""
    steps: List[SkillStep] = field(default_factory=list)
    required_capabilities: List[str] = field(default_factory=list)
    requires: List[str] = field(default_factory=list)
    metadata: Dict[str, Any] = field(default_factory=dict)
    tags: List[str] = field(default_factory=list)
    depends: List[str] = field(default_factory=list)
    user_invocable: bool = True
    disable_model_invocation: bool = False
    markdown_content: str = ""
    source_path: Optional[Path] = None


__all__ = ["SkillManifest", "SkillStep"]
