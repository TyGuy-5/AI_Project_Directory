"""SKILL.md frontmatter parser supporting ``depends``, ``requires``, and ``required_capabilities``."""

from __future__ import annotations

import logging
from typing import Any, Dict, List

from .types import SkillManifest, SkillStep

LOGGER = logging.getLogger(__name__)

MAX_NAME_LENGTH = 64
MAX_DESCRIPTION_LENGTH = 1024
MAX_COMPATIBILITY_LENGTH = 500

SPEC_FIELDS = frozenset(
    {"name", "description", "license", "compatibility", "metadata", "allowed-tools"}
)

FIELD_MAPPING: Dict[str, tuple[str, str]] = {
    "version": ("field", "version"),
    "author": ("field", "author"),
    "tags": ("field", "tags"),
    "depends": ("field", "depends"),
    "requires": ("field", "requires"),
    "required_capabilities": ("field", "required_capabilities"),
    "user_invocable": ("field", "user_invocable"),
    "disable_model_invocation": ("field", "disable_model_invocation"),
    "platforms": ("jarvis_meta", "platforms"),
    "prerequisites": ("jarvis_meta", "prerequisites"),
}


class SkillParseError(ValueError):
    """Raised when a SKILL.md frontmatter block is invalid."""


def _as_str_list(value: Any) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value.strip()] if value.strip() else []
    if isinstance(value, (list, tuple, set)):
        return [str(v).strip() for v in value if str(v).strip()]
    return []


class SkillParser:
    """Two-pass SKILL.md parser (strict spec validation + tolerant mapping)."""

    def parse_frontmatter(
        self,
        frontmatter: Dict[str, Any],
        *,
        markdown_content: str = "",
    ) -> SkillManifest:
        self._validate_strict(frontmatter)
        return self._build_manifest(frontmatter, markdown_content)

    def _validate_strict(self, frontmatter: Dict[str, Any]) -> None:
        if "name" not in frontmatter:
            raise SkillParseError("Missing required field in frontmatter: name")
        if "description" not in frontmatter:
            raise SkillParseError("Missing required field in frontmatter: description")

        name = frontmatter["name"]
        description = frontmatter["description"]
        if not isinstance(name, str):
            raise SkillParseError(f"Field 'name' must be a string, got {type(name)}")
        if not isinstance(description, str):
            raise SkillParseError(
                f"Field 'description' must be a string, got {type(description)}"
            )
        if not (1 <= len(name) <= MAX_NAME_LENGTH):
            raise SkillParseError(
                f"Field 'name' must be 1-{MAX_NAME_LENGTH} chars, got {len(name)}"
            )
        if not (1 <= len(description) <= MAX_DESCRIPTION_LENGTH):
            raise SkillParseError(
                f"Field 'description' must be 1-{MAX_DESCRIPTION_LENGTH} chars, got {len(description)}"
            )
        self._validate_name(name)

        compat = frontmatter.get("compatibility")
        if compat is not None:
            if not isinstance(compat, str):
                raise SkillParseError("Field 'compatibility' must be a string")
            if len(compat) > MAX_COMPATIBILITY_LENGTH:
                raise SkillParseError(
                    f"Field 'compatibility' exceeds {MAX_COMPATIBILITY_LENGTH} chars"
                )

    @staticmethod
    def _validate_name(name: str) -> None:
        if name != name.lower():
            raise SkillParseError(f"Skill name '{name}' must be lowercase")
        if name.startswith("-") or name.endswith("-"):
            raise SkillParseError(
                f"Skill name '{name}' must not start or end with a hyphen"
            )
        if "--" in name:
            raise SkillParseError(
                f"Skill name '{name}' must not contain consecutive hyphens"
            )
        for ch in name:
            if not (ch.isalnum() or ch == "-"):
                raise SkillParseError(
                    f"Skill name '{name}' contains invalid character '{ch}'; "
                    "only lowercase alphanumeric and hyphens are allowed"
                )

    def _build_manifest(
        self,
        frontmatter: Dict[str, Any],
        markdown_content: str,
    ) -> SkillManifest:
        manifest = SkillManifest(
            name=frontmatter["name"],
            description=frontmatter["description"],
            markdown_content=markdown_content,
        )

        raw_metadata = frontmatter.get("metadata") or {}
        if not isinstance(raw_metadata, dict):
            raw_metadata = {}
        jarvis_meta = dict(raw_metadata.get("jarvis") or raw_metadata.get("openjarvis") or {})

        unmapped: Dict[str, Any] = {}
        raw_requires: Any = None
        for key, value in frontmatter.items():
            if key in SPEC_FIELDS:
                continue
            if key == "steps" and isinstance(value, list):
                steps: List[SkillStep] = []
                for item in value:
                    if isinstance(item, dict):
                        steps.append(
                            SkillStep(
                                tool_name=str(item.get("tool_name", item.get("tool", ""))),
                                skill_name=str(item.get("skill_name", item.get("skill", ""))),
                                arguments_template=str(item.get("arguments_template", item.get("args", "{}"))),
                                output_key=str(item.get("output_key", "")),
                            )
                        )
                manifest.steps = steps
                continue
            if key == "requires":
                raw_requires = value
                continue
            if key in FIELD_MAPPING:
                target, attr = FIELD_MAPPING[key]
                if target == "field":
                    if attr in ("tags", "depends", "required_capabilities"):
                        setattr(manifest, attr, _as_str_list(value))
                    else:
                        setattr(manifest, attr, value)
                else:
                    jarvis_meta[attr] = value
            else:
                unmapped[key] = value
                LOGGER.debug("Preserving unmapped skill frontmatter field '%s'", key)

        # Normalize `requires` (list of capabilities or dict with bins/env/skills/capabilities)
        if raw_requires is not None:
            req_caps: List[str] = []
            if isinstance(raw_requires, dict):
                for dep_skill in _as_str_list(raw_requires.get("skills")):
                    if dep_skill not in manifest.depends:
                        manifest.depends.append(dep_skill)
                for cap_key in ("capabilities", "bins", "env", "tools"):
                    for item in _as_str_list(raw_requires.get(cap_key)):
                        if item not in req_caps:
                            req_caps.append(item)
                jarvis_meta["requires_detail"] = raw_requires
            else:
                req_caps = _as_str_list(raw_requires)

            manifest.requires = list(req_caps)
            for cap in req_caps:
                if cap not in manifest.required_capabilities:
                    manifest.required_capabilities.append(cap)
        elif manifest.required_capabilities:
            manifest.requires = list(manifest.required_capabilities)

        if unmapped:
            jarvis_meta["original_frontmatter"] = unmapped

        if jarvis_meta:
            new_meta = dict(raw_metadata)
            new_meta["jarvis"] = jarvis_meta
            manifest.metadata = new_meta
        else:
            manifest.metadata = raw_metadata

        return manifest


__all__ = ["FIELD_MAPPING", "SPEC_FIELDS", "SkillParseError", "SkillParser"]
