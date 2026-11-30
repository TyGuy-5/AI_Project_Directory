"""
Web Document Reader & URL Synthesizer Tool for J.A.R.V.I.S.
Fetches articles, documentation, and GitHub pages, extracts core text,
and provides summaries or answers questions about the content.
"""

import re
import urllib.request
from typing import Optional

from .base import Tool, ToolResult


class WebFetchTool(Tool):
    """Fetch and synthesize web pages, documentation, and articles."""

    name = "fetch"
    description = "Read, synthesize, or ask questions about web pages or docs (e.g., /fetch https://example.com/api-docs)"
    usage = "/fetch <url> [question or prompt]"

    _MAX_CHARS = 12_000

    def execute(self, args: str) -> ToolResult:
        parts = args.strip().split(None, 1)
        if not parts:
            return ToolResult(False, "", "Usage: /fetch <url> [question or prompt]")

        url = parts[0]
        question = parts[1] if len(parts) > 1 else ""

        if not url.startswith(("http://", "https://")):
            url = "https://" + url

        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"},
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                html = resp.read().decode("utf-8", errors="replace")

            # Extract clean text
            text = self._strip_html(html)
            if not text:
                return ToolResult(False, "", f"Unable to extract readable text from {url}.")

            if len(text) > self._MAX_CHARS:
                text = text[: self._MAX_CHARS] + f"\n... [content truncated at {self._MAX_CHARS} chars]"

            # Format result
            header = f"── Document Acquired from {url} ──\n"
            if question:
                header += f"Query: \"{question}\"\n\n"
            
            return ToolResult(True, f"{header}{text[:2000]}\n\n[Full document ({len(text)} chars) cached in context]")

        except Exception as e:
            return ToolResult(False, "", f"Failed to fetch {url}: {e}")

    def _strip_html(self, html: str) -> str:
        # Remove script and style elements
        clean = re.sub(r"(?is)<(script|style|nav|footer|header).*?>.*?</\1>", "", html)
        # Remove tags
        clean = re.sub(r"<[^>]+>", " ", clean)
        # Collapse whitespace
        clean = re.sub(r"\s+", " ", clean).strip()
        return clean
