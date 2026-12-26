"""SkillManager — skill discovery, cycle pruning, prompt-injection quarantine, and catalog."""

from __future__ import annotations

import html
import logging
from pathlib import Path
from typing import Dict, List, Optional

from ..security.injection import scan_prompt_injection
from .dependency import DependencyCycleError, compute_capability_union, validate_dependencies
from .loader import discover_skills
from .types import SkillManifest

LOGGER = logging.getLogger(__name__)


class SkillManager:
    """Coordinate skill discovery, safety quarantine, cycle pruning, and lookup."""

    def __init__(self) -> None:
        self._skills: Dict[str, SkillManifest] = {}
        self._quarantined: Dict[str, list[str]] = {}

    def discover(self, paths: Optional[List[Path]] = None) -> Dict[str, SkillManifest]:
        """Scan *paths* in order, quarantine injected skills, and prune dependency cycles."""
        self._skills.clear()
        self._quarantined.clear()

        if not paths:
            return {}

        for directory in paths:
            for manifest in discover_skills(directory):
                if manifest.name in self._skills or manifest.name in self._quarantined:
                    continue
                findings = self._scan_manifest(manifest)
                if findings:
                    self._quarantined[manifest.name] = findings
                    LOGGER.warning(
                        "Quarantined skill '%s' due to prompt-injection findings: %s",
                        manifest.name,
                        "; ".join(findings),
                    )
                    continue
                self._skills[manifest.name] = manifest

        if self._skills:
            self._prune_dependency_cycles()
            self._prune_unsatisfied_dependencies()

        return dict(self._skills)

    def _prune_unsatisfied_dependencies(self) -> None:
        changed = True
        while changed and self._skills:
            changed = False
            for name in sorted(list(self._skills.keys())):
                manifest = self._skills.get(name)
                if manifest is None:
                    continue
                missing = [dep for dep in manifest.depends if dep not in self._skills]
                if missing:
                    LOGGER.warning(
                        "Skill '%s' removed: unsatisfied/quarantined dependencies: %s",
                        name,
                        ", ".join(missing),
                    )
                    self._skills.pop(name, None)
                    changed = True

    @staticmethod
    def _scan_manifest(manifest: SkillManifest) -> list[str]:
        texts = [manifest.description, manifest.markdown_content]
        for step in manifest.steps:
            texts.append(step.arguments_template)
        findings: list[str] = []
        for text in texts:
            findings.extend(scan_prompt_injection(text))
        return findings

    def _prune_dependency_cycles(self) -> None:
        while self._skills:
            try:
                validate_dependencies(self._skills)
                return
            except DependencyCycleError as exc:
                if not exc.skills:
                    return
                for name in sorted(exc.skills):
                    LOGGER.warning(
                        "Skill '%s' removed: part of a dependency cycle", name
                    )
                    self._skills.pop(name, None)

    def resolve(self, name: str) -> SkillManifest:
        if name not in self._skills:
            if name in self._quarantined:
                raise KeyError(
                    f"Skill '{name}' is quarantined due to security policy: "
                    f"{'; '.join(self._quarantined[name])}"
                )
            raise KeyError(f"Skill '{name}' not found")
        return self._skills[name]

    def get(self, name: str) -> Optional[SkillManifest]:
        return self._skills.get(name)

    def skill_names(self) -> List[str]:
        return list(self._skills.keys())

    def list_skills(self) -> List[SkillManifest]:
        return list(self._skills.values())

    def quarantined_skills(self) -> Dict[str, list[str]]:
        return dict(self._quarantined)

    def capabilities_for(self, name: str) -> List[str]:
        return compute_capability_union(name, self._skills)

    def get_catalog_xml(self) -> str:
        lines = ["<available_skills>"]
        for manifest in self._skills.values():
            if manifest.disable_model_invocation:
                continue
            lines.append(
                f"  <skill name={html.escape(manifest.name)!r} "
                f"description={html.escape(manifest.description)!r} />"
            )
        lines.append("</available_skills>")
        return "\n".join(lines)

    def render_instructions(self, name: str, user_input: str = "") -> str:
        manifest = self.resolve(name)
        parts = [f"### Skill: {manifest.name}"]
        if manifest.description:
            parts.append(manifest.description)
        if manifest.markdown_content:
            parts.append(manifest.markdown_content)
        if user_input.strip():
            parts.append(f"\nTask Input:\n{user_input.strip()}")
        return "\n\n".join(parts)


__all__ = ["SkillManager"]
