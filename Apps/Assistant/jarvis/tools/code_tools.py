"""
Code Debugging & Project Assistant Tools for J.A.R.V.I.S.
Provides syntax analysis, AST inspection, exception debugging,
code searching, and diagnostics across project files.
"""

import ast
import os
import subprocess
import traceback
from pathlib import Path

from .base import Tool, ToolResult


class CodeDebugTool(Tool):
    """Analyze code syntax, inspect tracebacks, and detect runtime/static errors."""

    name = "debug"
    description = "Analyze syntax and debug errors in project files (e.g., /debug script.py)"
    usage = "/debug <filepath or error message>"

    def execute(self, args: str) -> ToolResult:
        query = args.strip()
        if not query:
            return ToolResult(False, "", "Usage: /debug <filepath or code snippet>")

        path = Path(os.path.expanduser(query))

        # Case 1: Target is an existing file
        if path.is_file():
            return self._debug_file(path)

        # Case 2: Code snippet or error text provided directly
        return self._debug_snippet(query)

    def _debug_file(self, path: Path) -> ToolResult:
        ext = path.suffix.lower()
        try:
            content = path.read_text(errors="replace")
        except Exception as e:
            return ToolResult(False, "", f"Failed to read {path.name}: {e}")

        # Python file static AST inspection
        if ext == ".py":
            try:
                tree = ast.parse(content, filename=str(path))
                num_classes = sum(1 for node in ast.walk(tree) if isinstance(node, ast.ClassDef))
                num_funcs = sum(1 for node in ast.walk(tree) if isinstance(node, ast.FunctionDef))
                
                # Check with py_compile
                compile_res = subprocess.run(
                    ["python3", "-m", "py_compile", str(path)],
                    capture_output=True,
                    text=True,
                )
                if compile_res.returncode != 0:
                    return ToolResult(
                        False,
                        f"── Python Syntax Error in {path.name} ──\n{compile_res.stderr.strip()}",
                        "Syntax compilation failed."
                    )

                return ToolResult(
                    True,
                    f"── Code Inspection Nominal: {path.name} ──\n"
                    f"• Syntax: Valid Python AST\n"
                    f"• Functions defined: {num_funcs}\n"
                    f"• Classes defined: {num_classes}\n"
                    f"• Total lines: {len(content.splitlines())}\n"
                    f"No static syntax anomalies detected, Sir."
                )
            except SyntaxError as e:
                err_line = e.lineno or 0
                lines = content.splitlines()
                context = ""
                if 0 < err_line <= len(lines):
                    start = max(0, err_line - 3)
                    end = min(len(lines), err_line + 2)
                    context = "\n".join(
                        f"  {'▶' if i + 1 == err_line else ' '} {i + 1:3d} | {lines[i]}"
                        for i in range(start, end)
                    )

                return ToolResult(
                    False,
                    f"── Syntax Fault Detected in {path.name} ──\n"
                    f"Line {e.lineno}, Col {e.offset}: {e.msg}\n\n"
                    f"Context:\n{context}",
                    f"SyntaxError: {e.msg} at line {e.lineno}"
                )

        # Shell script syntax check
        elif ext in (".sh", ".zsh", ".bash"):
            res = subprocess.run(["bash", "-n", str(path)], capture_output=True, text=True)
            if res.returncode == 0:
                return ToolResult(True, f"Shell script syntax nominal for {path.name}.")
            return ToolResult(False, f"Shell Syntax Error in {path.name}:\n{res.stderr.strip()}", "Shell syntax check failed.")

        # Generic file
        return ToolResult(True, f"File {path.name} loaded ({len(content.splitlines())} lines). Extension '{ext}' has no dedicated linter; syntax appears coherent.")

    def _debug_snippet(self, code: str) -> ToolResult:
        # Try python parse
        try:
            ast.parse(code)
            return ToolResult(True, "Snippet parsed successfully with valid Python syntax.")
        except SyntaxError as e:
            return ToolResult(
                False,
                f"Syntax Error: {e.msg} (Line {e.lineno}, Col {e.offset})\n  {e.text or ''}",
                f"SyntaxError: {e.msg}"
            )


class CodeSearchTool(Tool):
    """Search for symbols, function definitions, or patterns across project files."""

    name = "findcode"
    description = "Search codebase for functions, classes, or patterns (e.g., /findcode def startup)"
    usage = "/findcode <query> [directory]"

    def execute(self, args: str) -> ToolResult:
        import shlex
        clean_args = args.strip()
        if not clean_args:
            return ToolResult(False, "", "Usage: /findcode <query> [directory]")

        try:
            tokens = shlex.split(clean_args)
        except Exception:
            tokens = clean_args.split()

        if len(tokens) > 1 and Path(os.path.expanduser(tokens[-1])).is_dir():
            query = " ".join(tokens[:-1])
            root_dir = Path(os.path.expanduser(tokens[-1]))
        else:
            query = " ".join(tokens)
            root_dir = Path(".")

        if not root_dir.exists():
            return ToolResult(False, "", f"Directory not found: {root_dir}")

        matches = []
        skip_dirs = {".git", "__pycache__", "node_modules", ".venv", "venv", ".idea"}

        for p in root_dir.rglob("*"):
            if any(part in skip_dirs for part in p.parts):
                continue
            if p.is_file() and p.suffix in (".py", ".js", ".ts", ".html", ".css", ".yaml", ".json", ".md", ".sh"):
                try:
                    text = p.read_text(errors="replace")
                    for idx, line in enumerate(text.splitlines(), start=1):
                        if query.lower() in line.lower():
                            matches.append(f"{p.name}:{idx} | {line.strip()[:100]}")
                            if len(matches) >= 20:
                                break
                except Exception:
                    continue
            if len(matches) >= 20:
                break

        if not matches:
            return ToolResult(True, f"No matches found for '{query}' in {root_dir.name}.")

        return ToolResult(True, f"── Code Search Results for '{query}' ──\n" + "\n".join(matches))
