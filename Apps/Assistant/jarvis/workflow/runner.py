"""WorkflowRunner — executes sequential/DAG workflows with ``{{prev}}`` substitution and ``unattended=True`` enforcement."""

from __future__ import annotations

import inspect
import re
import time
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Union

from ..security.safety import is_hard_blocked_shell, needs_tool_confirmation
from .graph import WorkflowGraph
from .loader import load_workflow, parse_workflow
from .types import NodeType, WorkflowNode, WorkflowResult, WorkflowStepResult

_VAR_PATTERN = re.compile(r"\{\{\s*([a-zA-Z0-9_.-]+)\s*\}\}")


def _substitute_vars(
    template: str,
    *,
    prev: str,
    initial_input: str,
    outputs: Dict[str, str],
) -> str:
    if not template or "{{" not in template:
        return template

    def _replace(match: re.Match[str]) -> str:
        key = match.group(1)
        if key == "prev":
            return prev
        if key == "input":
            return initial_input
        if key.startswith("steps.") or key.startswith("outputs."):
            node_id = key.split(".", 1)[1]
            return outputs.get(node_id, "")
        if key in outputs:
            return outputs[key]
        return match.group(0)

    return _VAR_PATTERN.sub(_replace, template)


class WorkflowRunner:
    """Execute sequential or DAG YAML/JSON workflows safely with ``unattended=True``."""

    def __init__(
        self,
        *,
        engine: Any = None,
        tool_executor: Optional[Callable[..., Any]] = None,
        prompt_executor: Optional[Callable[..., str]] = None,
    ) -> None:
        self._engine = engine
        self._tool_executor = tool_executor
        self._prompt_executor = prompt_executor

    def run(
        self,
        workflow: Union[WorkflowGraph, Dict[str, Any], str, Path],
        *,
        initial_input: str = "",
        unattended: bool = True,
    ) -> WorkflowResult:
        """Execute *workflow* in topological order, enforcing ``unattended=True`` policy."""
        if isinstance(workflow, (str, Path)):
            graph = load_workflow(workflow)
        elif isinstance(workflow, dict):
            graph = parse_workflow(workflow)
        elif isinstance(workflow, WorkflowGraph):
            graph = workflow
        else:
            raise TypeError(f"Unsupported workflow type: {type(workflow)}")

        valid, msg = graph.validate()
        if not valid:
            return WorkflowResult(
                workflow_name=graph.name,
                success=False,
                final_output=f"Invalid workflow: {msg}",
                unattended=unattended,
            )

        t0 = time.time()
        order = graph.topological_sort()
        outputs: Dict[str, str] = {}
        prev_output = initial_input
        step_results: List[WorkflowStepResult] = []
        overall_success = True

        for nid in order:
            node = graph.get_node(nid)
            if node is None:
                continue

            preds = graph.predecessors(nid)
            if preds:
                pred_vals = [outputs[p] for p in preds if p in outputs]
                node_prev = "\n\n".join(pred_vals) if len(pred_vals) > 1 else (pred_vals[0] if pred_vals else prev_output)
            else:
                node_prev = prev_output

            step_res = self._execute_node(
                node,
                prev=node_prev,
                initial_input=initial_input,
                outputs=outputs,
                unattended=unattended,
            )
            step_results.append(step_res)
            outputs[nid] = step_res.output
            prev_output = step_res.output
            if not step_res.success:
                overall_success = False
                break

        final_output = step_results[-1].output if step_results else ""
        return WorkflowResult(
            workflow_name=graph.name,
            success=overall_success,
            steps=step_results,
            final_output=final_output,
            total_duration_seconds=time.time() - t0,
            unattended=unattended,
        )

    def _execute_node(
        self,
        node: WorkflowNode,
        *,
        prev: str,
        initial_input: str,
        outputs: Dict[str, str],
        unattended: bool,
    ) -> WorkflowStepResult:
        t0 = time.time()
        try:
            if node.node_type == NodeType.TOOL:
                args = _substitute_vars(
                    node.args,
                    prev=prev,
                    initial_input=initial_input,
                    outputs=outputs,
                )
                return self._run_tool(node, args, unattended=unattended, t0=t0)

            if node.node_type in (NodeType.PROMPT, NodeType.AGENT):
                prompt = _substitute_vars(
                    node.prompt or prev,
                    prev=prev,
                    initial_input=initial_input,
                    outputs=outputs,
                )
                return self._run_prompt(node, prompt, unattended=unattended, t0=t0)

            if node.node_type == NodeType.TRANSFORM:
                mode = (node.transform or "passthrough").strip().lower()
                text = prev
                if mode == "first_line":
                    text = prev.splitlines()[0] if prev else ""
                elif mode == "upper":
                    text = prev.upper()
                elif mode == "lower":
                    text = prev.lower()
                return WorkflowStepResult(
                    node_id=node.id,
                    success=True,
                    output=text,
                    duration_seconds=time.time() - t0,
                )

            return WorkflowStepResult(
                node_id=node.id,
                success=False,
                error=f"Unsupported node type: {node.node_type}",
                duration_seconds=time.time() - t0,
            )
        except Exception as exc:
            return WorkflowStepResult(
                node_id=node.id,
                success=False,
                error=str(exc),
                duration_seconds=time.time() - t0,
            )

    def _run_tool(
        self,
        node: WorkflowNode,
        args: str,
        *,
        unattended: bool,
        t0: float,
    ) -> WorkflowStepResult:
        tool_name = node.tool.strip()
        if not tool_name:
            return WorkflowStepResult(
                node_id=node.id,
                success=False,
                error="Tool step missing 'tool' name",
                duration_seconds=time.time() - t0,
            )

        if tool_name.lower() == "shell":
            hard_block = is_hard_blocked_shell(args)
            if hard_block:
                return WorkflowStepResult(
                    node_id=node.id,
                    success=False,
                    error=f"Blocked hard-restricted shell command: {hard_block}",
                    duration_seconds=time.time() - t0,
                )

        if unattended:
            needs_confirm, summary = needs_tool_confirmation(tool_name, args)
            if needs_confirm:
                return WorkflowStepResult(
                    node_id=node.id,
                    success=False,
                    error=f"Blocked: confirmation required in unattended mode ({summary})",
                    duration_seconds=time.time() - t0,
                )

        if self._tool_executor is not None:
            sig = inspect.signature(self._tool_executor)
            if "unattended" in sig.parameters:
                res = self._tool_executor(tool_name, args, unattended=unattended)
            else:
                res = self._tool_executor(tool_name, args)
            if hasattr(res, "success"):
                return WorkflowStepResult(
                    node_id=node.id,
                    success=bool(res.success),
                    output=str(getattr(res, "output", "") or ""),
                    error=str(getattr(res, "error", "") or ""),
                    duration_seconds=time.time() - t0,
                )
            return WorkflowStepResult(
                node_id=node.id,
                success=True,
                output=str(res or ""),
                duration_seconds=time.time() - t0,
            )

        if self._engine is not None:
            if hasattr(self._engine, "execute_tool"):
                res = self._engine.execute_tool(tool_name, args, unattended=unattended)
                return WorkflowStepResult(
                    node_id=node.id,
                    success=bool(res.success),
                    output=str(res.output or ""),
                    error=str(res.error or ""),
                    duration_seconds=time.time() - t0,
                )
            tool = self._engine.tools.get(tool_name)
            if tool is None:
                return WorkflowStepResult(
                    node_id=node.id,
                    success=False,
                    error=f"Unknown tool: {tool_name}",
                    duration_seconds=time.time() - t0,
                )
            res = tool.execute(args)
            return WorkflowStepResult(
                node_id=node.id,
                success=bool(res.success),
                output=str(res.output or ""),
                error=str(res.error or ""),
                duration_seconds=time.time() - t0,
            )

        return WorkflowStepResult(
            node_id=node.id,
            success=False,
            error="No tool executor or engine configured for WorkflowRunner",
            duration_seconds=time.time() - t0,
        )

    def _run_prompt(
        self,
        node: WorkflowNode,
        prompt: str,
        *,
        unattended: bool,
        t0: float,
    ) -> WorkflowStepResult:
        if self._prompt_executor is not None:
            sig = inspect.signature(self._prompt_executor)
            if "unattended" in sig.parameters:
                out = self._prompt_executor(prompt, unattended=unattended)
            else:
                out = self._prompt_executor(prompt)
            return WorkflowStepResult(
                node_id=node.id,
                success=True,
                output=str(out or ""),
                duration_seconds=time.time() - t0,
            )

        if self._engine is not None:
            sig = inspect.signature(self._engine.process_input)
            if "unattended" in sig.parameters:
                out = self._engine.process_input(prompt, unattended=unattended)
            else:
                out = self._engine.process_input(prompt)
            output_text = str(out or "")
            if output_text.startswith(
                "⚠ Blocked: confirmation required in unattended mode"
            ) or output_text.startswith("⚠ Blocked dangerous command:"):
                return WorkflowStepResult(
                    node_id=node.id,
                    success=False,
                    output=output_text,
                    error=output_text,
                    duration_seconds=time.time() - t0,
                )
            return WorkflowStepResult(
                node_id=node.id,
                success=True,
                output=output_text,
                duration_seconds=time.time() - t0,
            )

        return WorkflowStepResult(
            node_id=node.id,
            success=False,
            error="No prompt executor or engine configured for WorkflowRunner",
            duration_seconds=time.time() - t0,
        )


__all__ = ["WorkflowRunner"]
