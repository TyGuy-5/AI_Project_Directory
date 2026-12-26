"""Skill dependency graph: cycle detection, topological sort, capability union."""

from __future__ import annotations

from collections import deque
from typing import Dict, List, Optional, Set

from .types import SkillManifest


class DependencyCycleError(Exception):
    """Raised when a cycle is detected in the skill dependency graph."""

    def __init__(self, message: str, skills: Optional[Set[str]] = None) -> None:
        super().__init__(message)
        self.skills: Set[str] = skills if skills is not None else set()


class DepthExceededError(Exception):
    """Raised when dependency chain depth exceeds max_depth."""


def build_dependency_graph(skills: Dict[str, SkillManifest]) -> Dict[str, Set[str]]:
    """Map each skill name to its direct dependencies present in *skills*."""
    graph: Dict[str, Set[str]] = {name: set() for name in skills}
    for name, manifest in skills.items():
        for dep in manifest.depends:
            if dep in skills:
                graph[name].add(dep)
        for step in manifest.steps:
            if step.skill_name and step.skill_name in skills:
                graph[name].add(step.skill_name)
    return graph


def validate_dependencies(
    skills: Dict[str, SkillManifest],
    *,
    max_depth: int = 5,
) -> List[str]:
    """Validate acyclic dependencies and max depth, returning topological order."""
    graph = build_dependency_graph(skills)

    reverse: Dict[str, Set[str]] = {name: set() for name in graph}
    for name, deps in graph.items():
        for dep in deps:
            reverse[dep].add(name)

    in_degree = {name: len(deps) for name, deps in graph.items()}
    queue: deque[str] = deque(name for name, deg in in_degree.items() if deg == 0)
    order: List[str] = []

    while queue:
        node = queue.popleft()
        order.append(node)
        for dependent in reverse[node]:
            in_degree[dependent] -= 1
            if in_degree[dependent] == 0:
                queue.append(dependent)

    if len(order) != len(graph):
        cyclic = set(graph) - set(order)
        raise DependencyCycleError(
            f"Cycle detected in skill dependency graph. Skills involved: {cyclic}",
            skills=cyclic,
        )

    depth_cache: Dict[str, int] = {}

    def _depth(name: str) -> int:
        if name in depth_cache:
            return depth_cache[name]
        deps = graph.get(name, set())
        if not deps:
            depth_cache[name] = 1
            return 1
        result = max(_depth(d) for d in deps) + 1
        depth_cache[name] = result
        return result

    for name in graph:
        d = _depth(name)
        if d > max_depth:
            raise DepthExceededError(
                f"Skill '{name}' depth {d} exceeds max_depth={max_depth}"
            )

    return order


def compute_capability_union(
    skill_name: str,
    skills: Dict[str, SkillManifest],
) -> List[str]:
    """Collect transitive ``required_capabilities`` for *skill_name*."""
    if skill_name not in skills:
        return []
    graph = build_dependency_graph(skills)
    seen_skills: Set[str] = set()
    seen_caps: Set[str] = set()
    ordered: List[str] = []

    def _dfs(name: str) -> None:
        if name in seen_skills:
            return
        seen_skills.add(name)
        manifest = skills.get(name)
        if manifest is None:
            return
        for cap in manifest.required_capabilities:
            if cap not in seen_caps:
                seen_caps.add(cap)
                ordered.append(cap)
        for dep in graph.get(name, set()):
            _dfs(dep)

    _dfs(skill_name)
    return ordered


__all__ = [
    "DependencyCycleError",
    "DepthExceededError",
    "build_dependency_graph",
    "compute_capability_union",
    "validate_dependencies",
]
