"""Governance, automation, and observability tools for J.A.R.V.I.S.

Provides:
- `ScheduleTool` (`/schedule`)
- `SkillTool` (`/skill`)
- `TraceTool` (`/traces`)
- `WorkflowTool` (`/workflow`)
- `AuditTool` (`/audit`)
- `ConfirmTool` (`/confirm`)
- `CancelTool` (`/cancel`)
"""

from __future__ import annotations

import shlex
from datetime import datetime
from pathlib import Path
from typing import Any

from ..core.paths import get_config_dir
from ..workflow import discover_workflows, load_workflow
from .base import Tool, ToolResult

_BUILTIN_WORKFLOWS_DIR = Path(__file__).resolve().parent.parent / "workflow" / "builtin"


def _resolve(ref: Any) -> Any:
    return ref() if callable(ref) else ref


class ScheduleTool(Tool):
    """Manage persistent scheduled tasks (cron, interval, once)."""

    name = "schedule"
    description = "Manage scheduled tasks (/schedule [list|add <type> <expr> <prompt>|remove <id>|pause <id>|resume <id>|run <id>])"
    usage = '/schedule [list|add <cron|interval|once> "<expr>" <prompt>|remove <id>|run <id>]'

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        scheduler = engine.scheduler
        raw = args.strip()
        if not raw or raw.lower() == "list":
            tasks = scheduler.list_tasks()
            if not tasks:
                return ToolResult(True, "No scheduled tasks configured.")
            lines = [f"── Scheduled Tasks ({len(tasks)}) ──"]
            for t in tasks:
                lines.append(
                    f"  [{t.id}] ({t.status}) {t.schedule_type}:{t.schedule_value} "
                    f"| next={t.next_run or '-'} | {t.prompt}"
                )
            return ToolResult(True, "\n".join(lines))

        try:
            tokens = shlex.split(raw)
        except ValueError:
            tokens = raw.split()

        sub = tokens[0].lower()
        if sub == "add":
            if len(tokens) < 4:
                return ToolResult(
                    False,
                    "",
                    'Usage: /schedule add <cron|interval|once> "<expr>" <prompt>',
                )
            stype = tokens[1].lower()
            expr = tokens[2]
            prompt = " ".join(tokens[3:])
            try:
                task = scheduler.create_task(prompt, stype, expr)
                return ToolResult(
                    True,
                    f"Scheduled task [{task.id}] ({task.schedule_type}: {task.schedule_value})\n"
                    f"  Prompt:   {task.prompt}\n"
                    f"  Next Run: {task.next_run}",
                )
            except Exception as exc:
                return ToolResult(False, "", f"Failed to create task: {exc}")

        if sub in ("remove", "delete", "rm") and len(tokens) >= 2:
            tid = tokens[1]
            if scheduler.delete_task(tid):
                return ToolResult(True, f"Removed scheduled task '{tid}'.")
            return ToolResult(False, "", f"Scheduled task '{tid}' not found.")

        if sub == "pause" and len(tokens) >= 2:
            try:
                scheduler.pause_task(tokens[1])
                return ToolResult(True, f"Paused scheduled task '{tokens[1]}'.")
            except KeyError as exc:
                return ToolResult(False, "", str(exc))

        if sub == "resume" and len(tokens) >= 2:
            try:
                scheduler.resume_task(tokens[1])
                return ToolResult(True, f"Resumed scheduled task '{tokens[1]}'.")
            except KeyError as exc:
                return ToolResult(False, "", str(exc))

        if sub == "run" and len(tokens) >= 2:
            try:
                res = scheduler.run_task_now(tokens[1])
                if res["success"]:
                    return ToolResult(True, f"Task [{tokens[1]}] executed:\n{res['result']}")
                return ToolResult(False, res["result"], res["error"] or "Task failed.")
            except KeyError as exc:
                return ToolResult(False, "", str(exc))

        return ToolResult(False, "", f"Usage: {self.usage}")


class SkillTool(Tool):
    """Inspect and execute discovered SKILL.md skills."""

    name = "skill"
    description = "List, inspect, or run skills (/skill [list|show <name>|run <name> [input]|quarantined])"
    usage = "/skill [list|show <name>|run <name> [input]|quarantined]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        manager = engine.skills
        raw = args.strip()
        if not raw or raw.lower() == "list":
            skills = manager.list_skills()
            quarantined = manager.quarantined_skills()
            if not skills and not quarantined:
                return ToolResult(True, "No skills discovered.")
            lines = [f"── Available Skills ({len(skills)}) ──"]
            for s in skills:
                tags = f" [{', '.join(s.tags)}]" if s.tags else ""
                lines.append(f"  • {s.name:<22} — {s.description}{tags}")
            if quarantined:
                lines.append(f"\n⚠ Quarantined Skills ({len(quarantined)}): {', '.join(quarantined)}")
            return ToolResult(True, "\n".join(lines))

        parts = raw.split(None, 2)
        sub = parts[0].lower()

        if sub == "quarantined":
            q = manager.quarantined_skills()
            if not q:
                return ToolResult(True, "No quarantined skills.")
            lines = ["── Quarantined Skills ──"]
            for name, reasons in q.items():
                lines.append(f"  • {name}: {'; '.join(reasons)}")
            return ToolResult(True, "\n".join(lines))

        if sub == "show" and len(parts) >= 2:
            name = parts[1]
            try:
                manifest = manager.resolve(name)
                lines = [
                    f"── Skill: {manifest.name} (v{manifest.version}) ──",
                    f"Description: {manifest.description}",
                ]
                if manifest.depends:
                    lines.append(f"Depends: {', '.join(manifest.depends)}")
                if manifest.required_capabilities or manifest.requires:
                    caps = manager.capabilities_for(manifest.name)
                    lines.append(f"Capabilities: {', '.join(caps)}")
                lines.append("")
                lines.append(manifest.markdown_content)
                return ToolResult(True, "\n".join(lines))
            except KeyError as exc:
                return ToolResult(False, "", str(exc))

        if sub == "run" and len(parts) >= 2:
            name = parts[1]
            user_input = parts[2] if len(parts) > 2 else ""
            try:
                rendered = manager.render_instructions(name, user_input=user_input)
            except KeyError as exc:
                return ToolResult(False, "", str(exc))
            out = engine.process_input(rendered, channel="skill")
            return ToolResult(True, out or rendered)

        return ToolResult(False, "", f"Usage: {self.usage}")


class TraceTool(Tool):
    """Query SQLite FTS5 interaction traces."""

    name = "traces"
    description = "Inspect or search execution traces (/traces [recent [n]|search <query>|show <id>|feedback <id> <score>])"
    usage = "/traces [recent [n]|search <query>|show <id>|feedback <id> <score>]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        store = engine.traces
        raw = args.strip()

        if not raw or raw.lower().startswith("recent"):
            parts = raw.split()
            limit = int(parts[1]) if len(parts) > 1 and parts[1].isdigit() else 10
            items = store.recent(limit=limit)
            if not items:
                return ToolResult(True, "No traces recorded yet.")
            lines = [f"── Recent Traces ({len(items)}) ──"]
            for t in items:
                q_prev = (t["query"] or "").replace("\n", " ")[:60]
                lines.append(
                    f"  [{t['trace_id']}] ({t['outcome']}, {t['total_latency_seconds']:.2f}s) {q_prev}"
                )
            return ToolResult(True, "\n".join(lines))

        parts = raw.split(None, 2)
        sub = parts[0].lower()

        if sub == "search" and len(parts) >= 2:
            query = raw.split(None, 1)[1].strip()
            items = store.search(query, limit=15)
            if not items:
                return ToolResult(True, f"No traces matching '{query}'.")
            lines = [f"── Trace Search: '{query}' ({len(items)}) ──"]
            for t in items:
                q_prev = (t["query"] or "").replace("\n", " ")[:60]
                lines.append(f"  [{t['trace_id']}] ({t['outcome']}) {q_prev}")
            return ToolResult(True, "\n".join(lines))

        if sub == "show" and len(parts) >= 2:
            rec = store.get(parts[1])
            if rec is None:
                return ToolResult(False, "", f"Trace '{parts[1]}' not found.")
            lines = [
                f"── Trace {rec['trace_id']} ──",
                f"Agent: {rec['agent']} | Model: {rec['model']} | Outcome: {rec['outcome']} | Feedback: {rec['feedback']}",
                f"Query: {rec['query']}",
                f"Result: {rec['result'][:600]}",
                f"Steps: {len(rec['steps'])}",
            ]
            return ToolResult(True, "\n".join(lines))

        if sub == "feedback" and len(parts) >= 3:
            tid = parts[1]
            try:
                score = float(parts[2])
            except ValueError:
                return ToolResult(False, "", "Feedback score must be a number (e.g. 1.0 or -1.0).")
            if store.set_feedback(tid, score):
                return ToolResult(True, f"Updated feedback for {tid} to {score}.")
            return ToolResult(False, "", f"Trace '{tid}' not found.")

        return ToolResult(False, "", f"Usage: {self.usage}")


class WorkflowTool(Tool):
    """Discover and execute YAML/JSON workflows under `unattended=True`."""

    name = "workflow"
    description = "List or run DAG/sequential workflows (/workflow [list|show <name>|run <name> [input]])"
    usage = "/workflow [list|show <name>|run <name> [input]]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    @staticmethod
    def _workflow_dirs() -> list[Path]:
        return [_BUILTIN_WORKFLOWS_DIR, get_config_dir() / "workflows"]

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        workflows = discover_workflows(self._workflow_dirs())
        raw = args.strip()

        if not raw or raw.lower() == "list":
            if not workflows:
                return ToolResult(True, "No workflows discovered.")
            lines = [f"── Available Workflows ({len(workflows)}) ──"]
            for name, path in workflows.items():
                lines.append(f"  • {name:<22} ({path.name})")
            return ToolResult(True, "\n".join(lines))

        parts = raw.split(None, 2)
        sub = parts[0].lower()

        if sub == "show" and len(parts) >= 2:
            name = parts[1]
            path = workflows.get(name)
            if path is None:
                return ToolResult(False, "", f"Workflow '{name}' not found.")
            graph = load_workflow(path)
            lines = [f"── Workflow: {graph.name} ──"]
            if graph.description:
                lines.append(graph.description)
            for nid in graph.topological_sort():
                node = graph.get_node(nid)
                if node:
                    detail = node.tool or node.prompt or node.transform
                    lines.append(f"  [{node.id}] ({node.node_type.value}) {detail[:80]}")
            return ToolResult(True, "\n".join(lines))

        if sub == "run" and len(parts) >= 2:
            name = parts[1]
            initial_input = parts[2] if len(parts) > 2 else ""
            path = workflows.get(name)
            if path is None:
                # Allow direct path as well
                candidate = Path(name).expanduser()
                if candidate.is_file():
                    path = candidate
                else:
                    return ToolResult(False, "", f"Workflow '{name}' not found.")
            res = engine.workflow_runner.run(
                path,
                initial_input=initial_input,
                unattended=True,
            )
            if res.success:
                return ToolResult(
                    True,
                    f"── Workflow '{res.workflow_name}' Completed ({len(res.steps)} steps, {res.total_duration_seconds:.2f}s) ──\n"
                    f"{res.final_output}",
                )
            failed = next((s for s in res.steps if not s.success), None)
            err = failed.error if failed else res.final_output
            return ToolResult(False, res.final_output, f"Workflow '{res.workflow_name}' failed: {err}")

        return ToolResult(False, "", f"Usage: {self.usage}")


class AuditTool(Tool):
    """Inspect recent security action audit log entries."""

    name = "audit"
    description = "Show recent redacted security audit log entries (/audit [limit])"
    usage = "/audit [limit]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        limit = int(args.strip()) if args.strip().isdigit() else 20
        rows = engine.audit_log.recent(limit=limit)
        if not rows:
            return ToolResult(True, "Audit log is empty.")
        lines = [f"── Security Action Audit Log (latest {len(rows)}) ──"]
        for r in rows:
            ts = datetime.fromtimestamp(r["ts"]).strftime("%H:%M:%S")
            lines.append(f"  [{ts}] ({r['channel']}) /{r['tool']} {r['args']} -> {r['result'][:80]}")
        return ToolResult(True, "\n".join(lines))


class ConfirmTool(Tool):
    """Approve a pending gated action."""

    name = "confirm"
    description = "Approve a pending confirmation prompt (/confirm [token_id])"
    usage = "/confirm [token_id]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        token_id = args.strip() or None
        outcome = engine.resolve_confirmation("yes", token_id=token_id)
        if not outcome["resolved"]:
            return ToolResult(False, "", outcome.get("message", "No pending confirmation."))
        return ToolResult(bool(outcome.get("success", True)), outcome.get("output", ""), outcome.get("error"))


class CancelTool(Tool):
    """Cancel a pending gated action."""

    name = "cancel"
    description = "Cancel a pending confirmation prompt (/cancel [token_id])"
    usage = "/cancel [token_id]"

    def __init__(self, engine_ref: Any):
        self._engine_ref = engine_ref

    def execute(self, args: str) -> ToolResult:
        engine = _resolve(self._engine_ref)
        token_id = args.strip() or None
        outcome = engine.resolve_confirmation("no", token_id=token_id)
        if not outcome["resolved"]:
            return ToolResult(False, "", outcome.get("message", "No pending confirmation."))
        return ToolResult(True, outcome.get("output", "Action cancelled."))


__all__ = [
    "AuditTool",
    "CancelTool",
    "ConfirmTool",
    "ScheduleTool",
    "SkillTool",
    "TraceTool",
    "WorkflowTool",
]
