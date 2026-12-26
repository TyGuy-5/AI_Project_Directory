"""WorkflowGraph — DAG with validation, topological sort, and execution stages."""

from __future__ import annotations

from collections import defaultdict, deque
from typing import Dict, List, Optional, Set, Tuple

from .types import WorkflowEdge, WorkflowNode


class WorkflowGraph:
    """Directed acyclic graph of workflow nodes."""

    def __init__(self, name: str = "", description: str = "") -> None:
        self.name = name
        self.description = description
        self._nodes: Dict[str, WorkflowNode] = {}
        self._edges: List[WorkflowEdge] = []
        self._adjacency: Dict[str, List[str]] = defaultdict(list)
        self._reverse: Dict[str, List[str]] = defaultdict(list)

    def add_node(self, node: WorkflowNode) -> None:
        if node.id in self._nodes:
            raise ValueError(f"Duplicate node id: {node.id}")
        self._nodes[node.id] = node

    def add_edge(self, edge: WorkflowEdge) -> None:
        if edge.source not in self._nodes:
            raise ValueError(f"Source node '{edge.source}' not found")
        if edge.target not in self._nodes:
            raise ValueError(f"Target node '{edge.target}' not found")
        if edge.target not in self._adjacency[edge.source]:
            self._edges.append(edge)
            self._adjacency[edge.source].append(edge.target)
            self._reverse[edge.target].append(edge.source)

    def get_node(self, node_id: str) -> Optional[WorkflowNode]:
        return self._nodes.get(node_id)

    @property
    def nodes(self) -> List[WorkflowNode]:
        return list(self._nodes.values())

    @property
    def edges(self) -> List[WorkflowEdge]:
        return list(self._edges)

    def validate(self) -> Tuple[bool, str]:
        visited: Set[str] = set()
        in_stack: Set[str] = set()

        def _dfs(node_id: str) -> bool:
            visited.add(node_id)
            in_stack.add(node_id)
            for neighbor in self._adjacency.get(node_id, []):
                if neighbor in in_stack:
                    return True
                if neighbor not in visited and _dfs(neighbor):
                    return True
            in_stack.discard(node_id)
            return False

        for nid in self._nodes:
            if nid not in visited and _dfs(nid):
                return False, f"Cycle detected involving node '{nid}'"
        return True, ""

    def topological_sort(self) -> List[str]:
        in_degree: Dict[str, int] = {nid: 0 for nid in self._nodes}
        for edge in self._edges:
            in_degree[edge.target] = in_degree.get(edge.target, 0) + 1

        queue = deque(nid for nid, deg in in_degree.items() if deg == 0)
        order: List[str] = []
        while queue:
            nid = queue.popleft()
            order.append(nid)
            for neighbor in self._adjacency.get(nid, []):
                in_degree[neighbor] -= 1
                if in_degree[neighbor] == 0:
                    queue.append(neighbor)

        if len(order) != len(self._nodes):
            raise ValueError("Graph contains a cycle; topological sort is impossible")
        return order

    def execution_stages(self) -> List[List[str]]:
        in_degree: Dict[str, int] = {nid: 0 for nid in self._nodes}
        for edge in self._edges:
            in_degree[edge.target] = in_degree.get(edge.target, 0) + 1

        stages: List[List[str]] = []
        ready = [nid for nid, deg in in_degree.items() if deg == 0]
        while ready:
            stages.append(ready)
            next_ready: List[str] = []
            for nid in ready:
                for neighbor in self._adjacency.get(nid, []):
                    in_degree[neighbor] -= 1
                    if in_degree[neighbor] == 0:
                        next_ready.append(neighbor)
            ready = next_ready

        if sum(len(s) for s in stages) != len(self._nodes):
            raise ValueError("Graph contains a cycle")
        return stages

    def predecessors(self, node_id: str) -> List[str]:
        return list(self._reverse.get(node_id, []))

    def successors(self, node_id: str) -> List[str]:
        return list(self._adjacency.get(node_id, []))


__all__ = ["WorkflowGraph"]
