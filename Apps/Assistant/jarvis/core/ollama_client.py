"""
Ollama API client for J.A.R.V.I.S.
Handles model communication, streaming, and fallback logic.
"""

import json
import httpx
from typing import Generator


class OllamaError(Exception):
    """Raised when the Ollama API returns an error or is unreachable."""
    pass


class OllamaClient:
    """
    Lightweight HTTP client for the Ollama REST API.
    Supports both streaming and non-streaming chat completions.
    """

    def __init__(
        self,
        host: str = "http://localhost:11434",
        model: str = "llama3.2",
        fallback_model: str | None = None,
        temperature: float = 0.7,
        top_p: float = 0.9,
        max_tokens: int = -1,
        context_window: int = 4096,
    ):
        self.host = host.rstrip("/")
        self.model = model
        self.fallback_model = fallback_model
        self.temperature = temperature
        self.top_p = top_p
        self.max_tokens = max_tokens
        self.context_window = context_window
        self._active_model = model

    # ── Health & Model Checks ──────────────────────────────────

    def is_server_running(self) -> bool:
        """Check if the Ollama server is reachable."""
        try:
            r = httpx.get(f"{self.host}/api/tags", timeout=5)
            return r.status_code == 200
        except (httpx.ConnectError, httpx.TimeoutException):
            return False

    def list_models(self) -> list[str]:
        """Return names of locally available models."""
        try:
            r = httpx.get(f"{self.host}/api/tags", timeout=10)
            r.raise_for_status()
            data = r.json()
            return [m["name"] for m in data.get("models", [])]
        except Exception:
            return []

    def ensure_model(self) -> str:
        """
        Verify the primary model is available; fall back if not.
        Returns the name of the model that will be used.
        Raises OllamaError if no model is available.
        """
        if not self.is_server_running():
            raise OllamaError(
                "Cannot reach Ollama server. Is it running? "
                "Start it with: ollama serve"
            )

        available = self.list_models()
        # Normalize names for comparison (strip :latest, etc.)
        available_base = {m.split(":")[0]: m for m in available}

        primary_base = self.model.split(":")[0]
        if primary_base in available_base or self.model in available:
            self._active_model = self.model
            return self._active_model

        if self.fallback_model:
            fallback_base = self.fallback_model.split(":")[0]
            if fallback_base in available_base or self.fallback_model in available:
                self._active_model = self.fallback_model
                return self._active_model

        raise OllamaError(
            f"Model '{self.model}' not found locally. "
            f"Available models: {', '.join(available) or 'none'}. "
            f"Pull it with: ollama pull {self.model}"
        )

    # ── Chat Completions ───────────────────────────────────────

    def chat(self, messages: list[dict[str, str]]) -> str:
        """Send a chat request and return the full response text."""
        payload = self._build_payload(messages, stream=False)
        try:
            r = httpx.post(
                f"{self.host}/api/chat",
                json=payload,
                timeout=120,
            )
            r.raise_for_status()
            return r.json().get("message", {}).get("content", "")
        except httpx.TimeoutException:
            raise OllamaError("Request timed out. The model may be loading.")
        except httpx.HTTPStatusError as e:
            raise OllamaError(f"Ollama API error: {e.response.status_code}")
        except httpx.ConnectError:
            raise OllamaError("Lost connection to Ollama server.")
        except httpx.HTTPError as e:
            raise OllamaError(f"Ollama HTTP error: {e}")

    def chat_stream(self, messages: list[dict[str, str]]) -> Generator[str, None, None]:
        """
        Send a chat request and yield response tokens as they arrive.
        """
        payload = self._build_payload(messages, stream=True)
        try:
            with httpx.stream(
                "POST",
                f"{self.host}/api/chat",
                json=payload,
                timeout=120,
            ) as response:
                response.raise_for_status()
                for line in response.iter_lines():
                    if not line:
                        continue
                    try:
                        chunk = json.loads(line)
                        token = chunk.get("message", {}).get("content", "")
                        if token:
                            yield token
                        if chunk.get("done", False):
                            return
                    except json.JSONDecodeError:
                        continue
        except httpx.TimeoutException:
            raise OllamaError("Streaming timed out. The model may be loading.")
        except httpx.HTTPStatusError as e:
            raise OllamaError(f"Ollama streaming API error: {e.response.status_code}")
        except httpx.ConnectError:
            raise OllamaError("Lost connection to Ollama server.")
        except httpx.HTTPError as e:
            raise OllamaError(f"Ollama streaming HTTP error: {e}")

    # ── Internal ───────────────────────────────────────────────

    def _build_payload(self, messages: list[dict[str, str]], stream: bool) -> dict:
        payload: dict = {
            "model": self._active_model,
            "messages": messages,
            "stream": stream,
            "options": {
                "temperature": self.temperature,
                "top_p": self.top_p,
            },
        }
        if self.context_window > 0:
            payload["options"]["num_ctx"] = self.context_window
        if self.max_tokens > 0:
            payload["options"]["num_predict"] = self.max_tokens
        return payload

    def __repr__(self):
        return (
            f"OllamaClient(model={self._active_model!r}, "
            f"host={self.host!r})"
        )
