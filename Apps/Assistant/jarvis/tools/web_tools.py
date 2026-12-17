"""
DuckDuckGo Web Search Tool for J.A.R.V.I.S.
Retrieves live internet search results, news, and instant answers.
"""

import json
import urllib.parse
import urllib.request
from typing import Any

from .base import Tool, ToolResult


class DuckDuckGoSearchTool(Tool):
    """Search the web using DuckDuckGo."""

    name = "web"
    description = "Search the live web via DuckDuckGo (/web <query> or /search <query>)"
    usage = "/web <query>"

    def __init__(self, max_results: int = 4):
        self.max_results = max_results

    def execute(self, args: str) -> ToolResult:
        query = args.strip()
        if not query:
            return ToolResult(False, "", "Please provide a search query, Sir. (e.g. /web quantum computing)")

        results = self._search_ddgs(query)
        if not results:
            results = self._search_instant_api(query)

        if not results:
            return ToolResult(
                False,
                "",
                f"I was unable to retrieve search results for '{query}'. The network may be unreachable.",
            )

        lines = [f"── DuckDuckGo Search Telemetry: \"{query}\" ──\n"]
        for idx, item in enumerate(results, 1):
            title = item.get("title", "Untitled")
            body = item.get("body") or item.get("snippet", "")
            href = item.get("href") or item.get("url", "")

            lines.append(f"{idx}. {title}")
            if body:
                lines.append(f"   {body}")
            if href:
                lines.append(f"   🔗 {href}")
            lines.append("")

        return ToolResult(True, "\n".join(lines).strip())

    def _search_ddgs(self, query: str) -> list[dict[str, str]]:
        """Query via ddgs library."""
        try:
            from ddgs import DDGS
            with DDGS() as ddgs:
                raw_results = list(ddgs.text(query, max_results=self.max_results))
                return [
                    {
                        "title": r.get("title", ""),
                        "body": r.get("body", ""),
                        "href": r.get("href", ""),
                    }
                    for r in raw_results
                ]
        except Exception:
            return []

    def _search_instant_api(self, query: str) -> list[dict[str, str]]:
        """Fallback to DuckDuckGo Instant Answer API."""
        try:
            encoded = urllib.parse.quote(query)
            url = f"https://api.duckduckgo.com/?q={encoded}&format=json&no_html=1"
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=6) as response:
                data = json.loads(response.read().decode("utf-8"))
                results = []

                # Abstract / direct answer
                abstract = data.get("AbstractText")
                if abstract:
                    results.append({
                        "title": data.get("Heading") or query,
                        "body": abstract,
                        "href": data.get("AbstractURL") or "",
                    })

                # Related topics
                for topic in data.get("RelatedTopics", [])[:self.max_results]:
                    if isinstance(topic, dict) and "Text" in topic:
                        results.append({
                            "title": topic.get("FirstURL", "").split("/")[-1].replace("_", " "),
                            "body": topic.get("Text", ""),
                            "href": topic.get("FirstURL", ""),
                        })

                return results
        except Exception:
            return []
