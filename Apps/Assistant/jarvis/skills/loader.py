"""Skill loader for SKILL.md manifests."""

from __future__ import annotations

import logging
from pathlib import Path

import yaml

from .parser import SkillParseError, SkillParser
from .types import SkillManifest

LOGGER = logging.getLogger(__name__)


def load_skill_markdown(path: str | Path) -> SkillManifest:
    """Parse a ``SKILL.md`` file into a normalized :class:`SkillManifest`."""
    file_path = Path(path)
    raw = file_path.read_text(encoding="utf-8")

    frontmatter: dict = {}
    markdown_content = raw

    if raw.startswith("---"):
        rest = raw[3:]
        if rest.startswith("\n"):
            rest = rest[1:]
        elif rest.startswith("\r\n"):
            rest = rest[2:]
        end_idx = rest.find("\n---")
        if end_idx != -1:
            yaml_block = rest[:end_idx]
            try:
                loaded = yaml.safe_load(yaml_block)
                if isinstance(loaded, dict):
                    frontmatter = loaded
            except yaml.YAMLError as exc:
                LOGGER.warning("Malformed YAML frontmatter in %s: %s", file_path, exc)
                frontmatter = {}
            after = rest[end_idx + 4 :]
            if after.startswith("\n"):
                after = after[1:]
            markdown_content = after.strip()

    default_name = (
        file_path.parent.name if file_path.name.upper() == "SKILL.MD" else file_path.stem
    ).lower().replace("_", "-")
    if "name" not in frontmatter:
        frontmatter["name"] = default_name
    if "description" not in frontmatter:
        frontmatter["description"] = str(frontmatter.get("name", default_name))

    parser = SkillParser()
    try:
        manifest = parser.parse_frontmatter(frontmatter, markdown_content=markdown_content)
    except SkillParseError as exc:
        LOGGER.warning("Skill frontmatter validation warning for %s: %s", file_path, exc)
        manifest = SkillManifest(
            name=str(frontmatter.get("name", default_name)).lower(),
            description=str(frontmatter.get("description", "")),
            version=str(frontmatter.get("version", "0.1.0")),
            author=str(frontmatter.get("author", "")),
            tags=list(frontmatter.get("tags", []) or []),
            depends=list(frontmatter.get("depends", []) or []),
            required_capabilities=list(
                frontmatter.get("required_capabilities", [])
                or (frontmatter.get("requires", []) if isinstance(frontmatter.get("requires"), list) else [])
            ),
            user_invocable=bool(frontmatter.get("user_invocable", True)),
            disable_model_invocation=bool(
                frontmatter.get("disable_model_invocation", False)
            ),
            markdown_content=markdown_content,
        )
    manifest.source_path = file_path
    return manifest


def discover_skills(directory: str | Path) -> list[SkillManifest]:
    """Scan *directory* for ``SKILL.md`` files (direct, ``<name>/SKILL.md``, or ``<source>/<name>/SKILL.md``)."""
    root = Path(directory).expanduser()
    if not root.exists():
        return []

    manifests: list[SkillManifest] = []

    direct_md = root / "SKILL.md"
    if direct_md.is_file():
        try:
            manifests.append(load_skill_markdown(direct_md))
        except Exception as exc:
            LOGGER.warning("Failed to load skill from %s: %s", direct_md, exc)

    for child in sorted(root.iterdir()):
        if not child.is_dir():
            continue
        skill_md = child / "SKILL.md"
        if skill_md.is_file():
            try:
                manifests.append(load_skill_markdown(skill_md))
            except Exception as exc:
                LOGGER.warning("Failed to load skill from %s: %s", skill_md, exc)
            continue

        for grandchild in sorted(child.iterdir()):
            if not grandchild.is_dir():
                continue
            nested_md = grandchild / "SKILL.md"
            if nested_md.is_file():
                try:
                    manifests.append(load_skill_markdown(nested_md))
                except Exception as exc:
                    LOGGER.warning("Failed to load skill from %s: %s", nested_md, exc)

    return manifests


__all__ = ["discover_skills", "load_skill_markdown"]
