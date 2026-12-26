"""Workflow loader — supports YAML and JSON sequential/DAG workflows."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, List

import yaml

from .graph import WorkflowGraph
from .types import NodeType, WorkflowEdge, WorkflowNode


def _parse_node(raw: Dict[str, Any], idx: int) -> WorkflowNode:
    node_id = str(raw.get("id") or raw.get("name") or f"step_{idx + 1}")
    raw_type = raw.get("type")
    if raw_type is None:
        if raw.get("tool"):
            raw_type = "tool"
        elif raw.get("prompt"):
            raw_type = "prompt"
        elif raw.get("transform"):
            raw_type = "transform"
        else:
            raw_type = "prompt"
    node_type = NodeType(str(raw_type).lower())
    deps = raw.get("depends_on") or raw.get("depends") or []
    if isinstance(deps, str):
        deps = [deps]
    return WorkflowNode(
        id=node_id,
        node_type=node_type,
        tool=str(raw.get("tool", raw.get("tool_name", ""))),
        args=str(raw.get("args", raw.get("arguments", ""))),
        prompt=str(raw.get("prompt", "")),
        transform=str(raw.get("transform", "")),
        depends_on=[str(d) for d in deps],
        config=dict(raw.get("config") or {}),
    )


def parse_workflow(data: Dict[str, Any], *, name: str = "workflow") -> WorkflowGraph:
    """Parse a workflow dictionary (either ``steps`` list or ``nodes``/``edges`` DAG)."""
    wf = data.get("workflow", data) if isinstance(data, dict) else {}
    wf_name = str(wf.get("name") or name)
    wf_desc = str(wf.get("description") or "")
    graph = WorkflowGraph(name=wf_name, description=wf_desc)

    if "nodes" in wf:
        raw_nodes = wf.get("nodes") or []
        for idx, item in enumerate(raw_nodes):
            graph.add_node(_parse_node(item, idx))
        for edge_data in wf.get("edges") or []:
            graph.add_edge(
                WorkflowEdge(
                    source=str(edge_data["source"]),
                    target=str(edge_data["target"]),
                )
            )
        for node in graph.nodes:
            for dep in node.depends_on:
                graph.add_edge(WorkflowEdge(source=dep, target=node.id))
    else:
        raw_steps = wf.get("steps") or []
        prev_id: str | None = None
        has_explicit_deps = any(
            isinstance(s, dict) and (s.get("depends_on") or s.get("depends"))
            for s in raw_steps
        )
        nodes: List[WorkflowNode] = []
        for idx, item in enumerate(raw_steps):
            node = _parse_node(item, idx)
            graph.add_node(node)
            nodes.append(node)
            if not has_explicit_deps and prev_id is not None:
                graph.add_edge(WorkflowEdge(source=prev_id, target=node.id))
            prev_id = node.id
        if has_explicit_deps:
            for node in nodes:
                for dep in node.depends_on:
                    graph.add_edge(WorkflowEdge(source=dep, target=node.id))

    valid, msg = graph.validate()
    if not valid:
        raise ValueError(f"Invalid workflow '{wf_name}': {msg}")
    return graph


def load_workflow(path: str | Path) -> WorkflowGraph:
    """Load a workflow definition from a YAML or JSON file."""
    file_path = Path(path).expanduser()
    text = file_path.read_text(encoding="utf-8")
    if file_path.suffix.lower() == ".json":
        data = json.loads(text)
    else:
        data = yaml.safe_load(text) or {}
    return parse_workflow(data, name=file_path.stem)


def discover_workflows(paths: List[Path]) -> Dict[str, Path]:
    """Return mapping of workflow name -> file path across *paths*."""
    found: Dict[str, Path] = {}
    for root in paths:
        directory = Path(root).expanduser()
        if not directory.exists():
            continue
        for ext in ("*.yaml", "*.yml", "*.json"):
            for file_path in sorted(directory.glob(ext)):
                stem = file_path.stem
                if stem not in found:
                    found[stem] = file_path
    return found


__all__ = ["discover_workflows", "load_workflow", "parse_workflow"]
