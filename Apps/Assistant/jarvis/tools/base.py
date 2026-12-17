"""
Tool framework for J.A.R.V.I.S.
Defines the base tool interface and a registry for discovering tools.
"""

from abc import ABC, abstractmethod
from dataclasses import dataclass


@dataclass
class ToolResult:
    """Standardized result from a tool execution."""
    success: bool
    output: str
    error: str | None = None


class Tool(ABC):
    """Base class for all J.A.R.V.I.S. tools."""

    @property
    @abstractmethod
    def name(self) -> str:
        """Short identifier, e.g. 'shell'."""
        ...

    @property
    @abstractmethod
    def description(self) -> str:
        """One-line description shown to the LLM."""
        ...

    @property
    def usage(self) -> str:
        """Usage hint shown when the user asks for help."""
        return f"/{self.name} <args>"

    @abstractmethod
    def execute(self, args: str) -> ToolResult:
        """Run the tool with the given argument string."""
        ...


class ToolRegistry:
    """Discovers and stores available tools."""

    def __init__(self):
        self._tools: dict[str, Tool] = {}

    def register(self, tool: Tool):
        self._tools[tool.name] = tool

    def get(self, name: str) -> Tool | None:
        return self._tools.get(name)

    def list_tools(self) -> list[Tool]:
        return list(self._tools.values())

    def help_text(self) -> str:
        lines = ["Available subsystems and commands:"]
        for t in self._tools.values():
            lines.append(f"  /{t.name:16s} — {t.description}")
        lines.append(f"  /{'help':16s} — Show this command directory")
        lines.append(f"  /{'clear':16s} — Clear conversation history")
        lines.append(f"  /{'exit':16s} — Power down J.A.R.V.I.S.")
        return "\n".join(lines)

    def tool_descriptions_for_prompt(self) -> str:
        """Generate a tool summary to inject into the system prompt."""
        if not self._tools:
            return ""
        lines = ["\nThe following integrated subsystems are at your disposal via slash commands:"]
        lines.append("When a slash-command is invoked, execute the corresponding directive with precision.")
        lines.append("Do not invent or assume commands not catalogued below.\n")
        for t in self._tools.values():
            lines.append(f"  /{t.name} — {t.description}")
        return "\n".join(lines)
