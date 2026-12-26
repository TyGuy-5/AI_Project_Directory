"""Pure-Python Multi-Provider LLM Router for J.A.R.V.I.S.

Supports local Ollama (default), OmniRoute, OpenAI, Google Gemini,
Anthropic Claude (native /v1/messages protocol), OpenRouter, NVIDIA,
DeepSeek, and custom OpenAI-compatible endpoints.

Security guarantees:
- Keys are loaded from process environment and ``<config_dir>/cloud-keys.env``.
- Secret keys are NEVER logged or included in error/status payloads.
- Outbound prompts targeting non-local providers are redacted via ``redact()``.
- Automatic fallback to local ``OllamaClient`` on cloud error or missing key.
"""

from __future__ import annotations

import json
import logging
import os
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Generator

import httpx

from ..security.safety import redact
from .config import Config
from .ollama_client import OllamaClient, OllamaError

logger = logging.getLogger(__name__)


class ProviderError(Exception):
    """Raised when a remote LLM provider call fails."""


@dataclass(frozen=True, slots=True)
class ProviderSpec:
    name: str
    base_url: str
    env_key: str
    default_model: str
    requires_key: bool = True


SUPPORTED_PROVIDERS: dict[str, ProviderSpec] = {
    "ollama": ProviderSpec("ollama", "http://localhost:11434", "", "llama3.2", requires_key=False),
    "omniroute": ProviderSpec("omniroute", "http://127.0.0.1:20128", "OMNIROUTE_API_KEY", "ultron-free", requires_key=False),
    "openai": ProviderSpec("openai", "https://api.openai.com/v1", "OPENAI_API_KEY", "gpt-4o-mini"),
    "gemini": ProviderSpec("gemini", "https://generativelanguage.googleapis.com/v1beta", "GEMINI_API_KEY", "gemini-2.5-flash"),
    "claude": ProviderSpec("claude", "https://api.anthropic.com/v1", "ANTHROPIC_API_KEY", "claude-sonnet-4-20250514"),
    "openrouter": ProviderSpec("openrouter", "https://openrouter.ai/api/v1", "OPENROUTER_API_KEY", "openai/gpt-4o-mini"),
    "nvidia": ProviderSpec("nvidia", "https://integrate.api.nvidia.com/v1", "NVIDIA_API_KEY", "meta/llama-3.1-8b-instruct"),
    "deepseek": ProviderSpec("deepseek", "https://api.deepseek.com/v1", "DEEPSEEK_API_KEY", "deepseek-chat"),
    "custom": ProviderSpec("custom", "", "JARVIS_API_KEY", "", requires_key=False),
}


def load_cloud_keys(keys_path: Path | None = None) -> dict[str, str]:
    """Load provider keys from ``cloud-keys.env`` and overlay process env vars."""
    keys: dict[str, str] = {}
    if keys_path is not None and keys_path.exists():
        try:
            text = keys_path.read_text(encoding="utf-8-sig")
            for raw in text.splitlines():
                line = raw.strip()
                if not line or line.startswith("#"):
                    continue
                if line.startswith("export "):
                    line = line[7:].strip()
                if "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k = k.strip()
                val = v.strip()
                if len(val) >= 2 and (
                    (val.startswith('"') and val.endswith('"'))
                    or (val.startswith("'") and val.endswith("'"))
                ):
                    val = val[1:-1]
                if k:
                    keys[k] = val
        except OSError:
            pass

    for env_key in (
        "OMNIROUTE_API_KEY",
        "OPENAI_API_KEY",
        "GEMINI_API_KEY",
        "GOOGLE_API_KEY",
        "ANTHROPIC_API_KEY",
        "OPENROUTER_API_KEY",
        "NVIDIA_API_KEY",
        "DEEPSEEK_API_KEY",
        "JARVIS_API_KEY",
        "ULTRON_API_KEY",
    ):
        val = os.environ.get(env_key)
        if val:
            keys[env_key] = val.strip()

    return keys


def _normalize_openai_base(base_url: str) -> str:
    url = base_url.strip().rstrip("/")
    if not url:
        return ""
    if not url.endswith("/v1") and "/v1/" not in url and not url.endswith("/v4"):
        # e.g. http://127.0.0.1:20128 -> http://127.0.0.1:20128/v1
        if url.count("/") <= 2:
            url = f"{url}/v1"
    return url


def _sanitize_messages(messages: list[dict[str, str]], should_redact: bool) -> list[dict[str, str]]:
    out: list[dict[str, str]] = []
    for m in messages:
        role = str(m.get("role", "user"))
        content = str(m.get("content", ""))
        if should_redact:
            content = redact(content)
        out.append({"role": role, "content": content})
    return out


def _to_anthropic_payload(
    messages: list[dict[str, str]],
    model: str,
    temperature: float,
    max_tokens: int,
    stream: bool,
) -> dict[str, Any]:
    """Convert OpenAI-style messages into Anthropic native ``/v1/messages`` payload."""
    system_parts: list[str] = []
    chat_messages: list[dict[str, Any]] = []

    for m in messages:
        role = m.get("role", "user")
        content = m.get("content", "")
        if role == "system":
            if content:
                system_parts.append(content)
            continue
        arole = "assistant" if role == "assistant" else "user"
        block = {"type": "text", "text": content}
        if chat_messages and chat_messages[-1]["role"] == arole:
            chat_messages[-1]["content"].append(block)
        else:
            chat_messages.append({"role": arole, "content": [block]})

    if not chat_messages:
        chat_messages = [{"role": "user", "content": [{"type": "text", "text": "Hello."}]}]

    payload: dict[str, Any] = {
        "model": model,
        "messages": chat_messages,
        "max_tokens": max_tokens if max_tokens > 0 else 4096,
        "temperature": temperature,
        "stream": stream,
    }
    if system_parts:
        payload["system"] = "\n\n".join(system_parts)
    return payload


def _to_gemini_payload(
    messages: list[dict[str, str]],
    temperature: float,
    max_tokens: int,
) -> dict[str, Any]:
    system_parts: list[str] = []
    contents: list[dict[str, Any]] = []
    for m in messages:
        role = m.get("role", "user")
        content = m.get("content", "")
        if role == "system":
            if content:
                system_parts.append(content)
            continue
        grole = "model" if role == "assistant" else "user"
        contents.append({"role": grole, "parts": [{"text": content}]})

    if not contents:
        contents = [{"role": "user", "parts": [{"text": "Hello."}]}]

    gen_cfg: dict[str, Any] = {"temperature": temperature}
    if max_tokens > 0:
        gen_cfg["maxOutputTokens"] = max_tokens

    payload: dict[str, Any] = {
        "contents": contents,
        "generationConfig": gen_cfg,
    }
    if system_parts:
        payload["systemInstruction"] = {"parts": [{"text": "\n\n".join(system_parts)}]}
    return payload


class ProviderRouter:
    """Routes chat completions across Ollama, OmniRoute, and direct cloud APIs."""

    def __init__(
        self,
        config: Config | None = None,
        ollama_client: OllamaClient | None = None,
    ):
        self.config = config or Config()
        self.ollama = ollama_client or OllamaClient(
            host=self.config.ollama_host,
            model=self.config.model_name,
            fallback_model=self.config.model_fallback,
            temperature=self.config.temperature,
            top_p=self.config.top_p,
            max_tokens=self.config.max_tokens,
            context_window=self.config.context_window,
        )
        env_provider = os.environ.get("JARVIS_PROVIDER", "").strip().lower()
        initial_provider = env_provider or self.config.active_provider.strip().lower()
        self._active_provider = (
            initial_provider if initial_provider in SUPPORTED_PROVIDERS else "ollama"
        )
        self._model_overrides: dict[str, str] = {}
        self.last_provider_used: str = self._active_provider
        self.last_fallback_reason: str | None = None

    @property
    def active_provider(self) -> str:
        return self._active_provider

    @property
    def active_model(self) -> str:
        return self.get_model(self._active_provider)

    def get_model(self, provider: str | None = None) -> str:
        prov = (provider or self._active_provider).strip().lower()
        if prov in self._model_overrides:
            return self._model_overrides[prov]
        if prov == "ollama":
            return self.ollama._active_model or self.ollama.model
        if prov == "omniroute":
            return os.environ.get("OMNIROUTE_MODEL") or self.config.omniroute_model
        if prov == "custom":
            return (
                os.environ.get("JARVIS_CUSTOM_MODEL")
                or str(self.config.get("provider.custom_model", ""))
                or self.config.model_name
            )
        cfg_model = self.config.get(f"provider.models.{prov}")
        if cfg_model:
            return str(cfg_model)
        spec = SUPPORTED_PROVIDERS.get(prov)
        return spec.default_model if spec else self.config.model_name

    def set_provider(self, provider: str, model: str | None = None) -> tuple[str, str]:
        prov = (provider or "").strip().lower()
        if prov not in SUPPORTED_PROVIDERS:
            raise ValueError(
                f"Unsupported provider '{provider}'. Supported: {', '.join(SUPPORTED_PROVIDERS)}"
            )
        self._active_provider = prov
        if model:
            cleaned = model.strip()
            self._model_overrides[prov] = cleaned
            if prov == "ollama":
                self.ollama.model = cleaned
                self.ollama._active_model = cleaned
        return self._active_provider, self.get_model(prov)

    def _keys(self) -> dict[str, str]:
        return load_cloud_keys(self.config.cloud_keys_file)

    def _resolve_key(self, provider: str, keys: dict[str, str]) -> str:
        if provider == "gemini":
            return keys.get("GEMINI_API_KEY") or keys.get("GOOGLE_API_KEY", "")
        if provider == "custom":
            return keys.get("JARVIS_API_KEY") or keys.get("ULTRON_API_KEY", "")
        spec = SUPPORTED_PROVIDERS[provider]
        return keys.get(spec.env_key, "") if spec.env_key else ""

    def _resolve_base_url(self, provider: str) -> str:
        if provider == "omniroute":
            return os.environ.get("OMNIROUTE_URL") or self.config.omniroute_url
        if provider == "custom":
            return (
                os.environ.get("JARVIS_API_BASE")
                or os.environ.get("ULTRON_API_BASE")
                or str(self.config.get("provider.custom_url", ""))
            )
        return SUPPORTED_PROVIDERS[provider].base_url

    def has_key(self, provider: str) -> bool:
        prov = provider.strip().lower()
        if prov not in SUPPORTED_PROVIDERS:
            return False
        spec = SUPPORTED_PROVIDERS[prov]
        if not spec.requires_key:
            return True
        return bool(self._resolve_key(prov, self._keys()))

    def list_providers(self) -> list[dict[str, Any]]:
        """List provider status without exposing secret keys."""
        keys = self._keys()
        out: list[dict[str, Any]] = []
        for name, spec in SUPPORTED_PROVIDERS.items():
            configured = (not spec.requires_key) or bool(self._resolve_key(name, keys))
            if name == "custom":
                configured = bool(self._resolve_base_url("custom"))
            out.append(
                {
                    "name": name,
                    "active": name == self._active_provider,
                    "configured": configured,
                    "model": self.get_model(name),
                    "base_url": self._resolve_base_url(name),
                }
            )
        return out

    # ── Chat Execution ─────────────────────────────────────────

    def chat(self, messages: list[dict[str, str]]) -> str:
        self.last_fallback_reason = None
        prov = self._active_provider
        if prov == "ollama":
            self.last_provider_used = "ollama"
            return self.ollama.chat(messages)

        should_redact = bool(self.config.get("security.redact_cloud_inputs", True))
        outbound = _sanitize_messages(messages, should_redact=should_redact)
        try:
            text = self._chat_remote(prov, outbound)
            self.last_provider_used = prov
            return text
        except Exception as exc:
            self.last_fallback_reason = redact(f"{prov} error: {exc}")
            logger.warning("Provider '%s' failed (%s); falling back to local Ollama", prov, self.last_fallback_reason)
            if self.config.provider_fallback == "ollama":
                self.last_provider_used = "ollama"
                return self.ollama.chat(messages)
            raise ProviderError(self.last_fallback_reason) from exc

    def chat_stream(self, messages: list[dict[str, str]]) -> Generator[str, None, None]:
        self.last_fallback_reason = None
        prov = self._active_provider
        if prov == "ollama":
            self.last_provider_used = "ollama"
            yield from self.ollama.chat_stream(messages)
            return

        should_redact = bool(self.config.get("security.redact_cloud_inputs", True))
        outbound = _sanitize_messages(messages, should_redact=should_redact)
        emitted = False
        try:
            for token in self._stream_remote(prov, outbound):
                emitted = True
                self.last_provider_used = prov
                yield token
        except Exception as exc:
            if emitted:
                raise ProviderError(redact(f"{prov} stream interrupted: {exc}")) from exc
            self.last_fallback_reason = redact(f"{prov} error: {exc}")
            logger.warning("Provider '%s' stream failed (%s); falling back to local Ollama", prov, self.last_fallback_reason)
            if self.config.provider_fallback == "ollama":
                self.last_provider_used = "ollama"
                yield from self.ollama.chat_stream(messages)
                return
            raise ProviderError(self.last_fallback_reason) from exc

    # ── Provider Dispatch ──────────────────────────────────────

    def _chat_remote(self, provider: str, messages: list[dict[str, str]]) -> str:
        keys = self._keys()
        api_key = self._resolve_key(provider, keys)
        spec = SUPPORTED_PROVIDERS[provider]
        if spec.requires_key and not api_key:
            raise ProviderError(f"Missing credential ({spec.env_key})")
        model = self.get_model(provider)
        if not model:
            raise ProviderError(f"No model configured for provider '{provider}'")

        if provider == "claude":
            return self._chat_anthropic(model, messages, api_key)
        if provider == "gemini":
            return self._chat_gemini(model, messages, api_key)
        return self._chat_openai_compat(provider, model, messages, api_key)

    def _stream_remote(
        self, provider: str, messages: list[dict[str, str]]
    ) -> Generator[str, None, None]:
        keys = self._keys()
        api_key = self._resolve_key(provider, keys)
        spec = SUPPORTED_PROVIDERS[provider]
        if spec.requires_key and not api_key:
            raise ProviderError(f"Missing credential ({spec.env_key})")
        model = self.get_model(provider)
        if not model:
            raise ProviderError(f"No model configured for provider '{provider}'")

        if provider == "claude":
            yield from self._stream_anthropic(model, messages, api_key)
            return
        if provider == "gemini":
            yield from self._stream_gemini(model, messages, api_key)
            return
        yield from self._stream_openai_compat(provider, model, messages, api_key)

    # ── OpenAI-Compatible Adapter ──────────────────────────────

    def _openai_url_and_headers(self, provider: str, api_key: str) -> tuple[str, dict[str, str]]:
        base = _normalize_openai_base(self._resolve_base_url(provider))
        if not base:
            raise ProviderError(f"No base URL configured for provider '{provider}'")
        headers = {"Content-Type": "application/json"}
        if api_key:
            headers["Authorization"] = f"Bearer {api_key}"
        return f"{base}/chat/completions", headers

    def _chat_openai_compat(
        self, provider: str, model: str, messages: list[dict[str, str]], api_key: str
    ) -> str:
        url, headers = self._openai_url_and_headers(provider, api_key)
        payload: dict[str, Any] = {
            "model": model,
            "messages": messages,
            "temperature": self.config.temperature,
            "stream": False,
        }
        if self.config.max_tokens > 0:
            payload["max_tokens"] = self.config.max_tokens
        resp = httpx.post(url, json=payload, headers=headers, timeout=120)
        resp.raise_for_status()
        data = resp.json()
        choices = data.get("choices") or []
        if not choices:
            raise ProviderError("Empty choices in OpenAI-compatible response")
        return str(choices[0].get("message", {}).get("content", "") or "")

    def _stream_openai_compat(
        self, provider: str, model: str, messages: list[dict[str, str]], api_key: str
    ) -> Generator[str, None, None]:
        url, headers = self._openai_url_and_headers(provider, api_key)
        payload: dict[str, Any] = {
            "model": model,
            "messages": messages,
            "temperature": self.config.temperature,
            "stream": True,
        }
        if self.config.max_tokens > 0:
            payload["max_tokens"] = self.config.max_tokens
        with httpx.stream("POST", url, json=payload, headers=headers, timeout=120) as resp:
            resp.raise_for_status()
            for line in resp.iter_lines():
                if not line or not line.startswith("data: "):
                    continue
                raw = line[6:].strip()
                if raw == "[DONE]":
                    return
                try:
                    chunk = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                choices = chunk.get("choices") or []
                if choices:
                    delta = choices[0].get("delta", {}).get("content") or ""
                    if delta:
                        yield delta

    # ── Anthropic /v1/messages Adapter ─────────────────────────

    def _anthropic_headers(self, api_key: str) -> dict[str, str]:
        return {
            "x-api-key": api_key,
            "anthropic-version": "2023-06-01",
            "content-type": "application/json",
        }

    def _chat_anthropic(
        self, model: str, messages: list[dict[str, str]], api_key: str
    ) -> str:
        base = self._resolve_base_url("claude").rstrip("/")
        payload = _to_anthropic_payload(
            messages,
            model=model,
            temperature=self.config.temperature,
            max_tokens=self.config.max_tokens,
            stream=False,
        )
        resp = httpx.post(
            f"{base}/messages",
            json=payload,
            headers=self._anthropic_headers(api_key),
            timeout=120,
        )
        resp.raise_for_status()
        data = resp.json()
        parts = [
            block.get("text", "")
            for block in data.get("content", [])
            if isinstance(block, dict) and block.get("type") == "text"
        ]
        return "".join(parts)

    def _stream_anthropic(
        self, model: str, messages: list[dict[str, str]], api_key: str
    ) -> Generator[str, None, None]:
        base = self._resolve_base_url("claude").rstrip("/")
        payload = _to_anthropic_payload(
            messages,
            model=model,
            temperature=self.config.temperature,
            max_tokens=self.config.max_tokens,
            stream=True,
        )
        with httpx.stream(
            "POST",
            f"{base}/messages",
            json=payload,
            headers=self._anthropic_headers(api_key),
            timeout=120,
        ) as resp:
            resp.raise_for_status()
            for line in resp.iter_lines():
                if not line or not line.startswith("data: "):
                    continue
                raw = line[6:].strip()
                if raw == "[DONE]":
                    return
                try:
                    event = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                etype = event.get("type")
                if etype == "content_block_delta":
                    delta = event.get("delta") or {}
                    text = delta.get("text", "")
                    if text:
                        yield text
                elif etype == "error":
                    msg = (event.get("error") or {}).get("message", "Anthropic stream error")
                    raise ProviderError(msg)
                elif etype == "message_stop":
                    return

    # ── Gemini Native REST Adapter ─────────────────────────────

    def _chat_gemini(
        self, model: str, messages: list[dict[str, str]], api_key: str
    ) -> str:
        base = self._resolve_base_url("gemini").rstrip("/")
        url = f"{base}/models/{model}:generateContent"
        payload = _to_gemini_payload(
            messages,
            temperature=self.config.temperature,
            max_tokens=self.config.max_tokens,
        )
        resp = httpx.post(
            url,
            json=payload,
            headers={"x-goog-api-key": api_key, "content-type": "application/json"},
            timeout=120,
        )
        resp.raise_for_status()
        data = resp.json()
        candidates = data.get("candidates") or []
        if not candidates:
            return ""
        parts = candidates[0].get("content", {}).get("parts", [])
        return "".join(p.get("text", "") for p in parts if isinstance(p, dict))

    def _stream_gemini(
        self, model: str, messages: list[dict[str, str]], api_key: str
    ) -> Generator[str, None, None]:
        base = self._resolve_base_url("gemini").rstrip("/")
        url = f"{base}/models/{model}:streamGenerateContent?alt=sse"
        payload = _to_gemini_payload(
            messages,
            temperature=self.config.temperature,
            max_tokens=self.config.max_tokens,
        )
        with httpx.stream(
            "POST",
            url,
            json=payload,
            headers={"x-goog-api-key": api_key, "content-type": "application/json"},
            timeout=120,
        ) as resp:
            resp.raise_for_status()
            for line in resp.iter_lines():
                if not line or not line.startswith("data: "):
                    continue
                raw = line[6:].strip()
                try:
                    chunk = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                candidates = chunk.get("candidates") or []
                if not candidates:
                    continue
                parts = candidates[0].get("content", {}).get("parts", [])
                for part in parts:
                    if isinstance(part, dict):
                        text = part.get("text", "")
                        if text:
                            yield text

    def __repr__(self) -> str:
        return (
            f"ProviderRouter(active={self._active_provider!r}, "
            f"model={self.active_model!r})"
        )


__all__ = [
    "ProviderError",
    "ProviderRouter",
    "ProviderSpec",
    "SUPPORTED_PROVIDERS",
    "load_cloud_keys",
]
