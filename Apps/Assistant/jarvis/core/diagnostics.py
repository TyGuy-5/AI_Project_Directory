"""
J.A.R.V.I.S. Diagnostic Subsystem
Conducts full-spectrum diagnostics across local compute, Ollama / LLM providers,
memory repositories, voice synthesis, and running context dossiers.
"""

from __future__ import annotations

import json
import os
import platform
import shutil
import subprocess
import time
from datetime import datetime
from pathlib import Path
from typing import Any

import httpx

from .config import Config
from .paths import get_config_dir


class DiagnosticResult:
    """Represents the outcome of an individual subsystem diagnostic."""

    def __init__(self, name: str, status: str, detail: str, latency_ms: float = 0.0):
        self.name = name
        self.status = status  # PASS, WARN, FAIL
        self.detail = detail
        self.latency_ms = latency_ms


class SystemDiagnostics:
    """Executes hardware, provider, memory, voice, and persona diagnostic routines."""

    def __init__(self, config: Config | None = None, *, strict: bool = False):
        self.config = config or Config()
        self.strict = strict

    def run_all(self, *, strict: bool | None = None) -> dict[str, Any]:
        """Run all diagnostic suites and return structured telemetry."""
        use_strict = self.strict if strict is None else strict
        start_time = time.time()
        results: list[DiagnosticResult] = [
            self.check_os_and_hardware(),
            self.check_storage(strict=use_strict),
            self.check_ollama_service(strict=use_strict),
            self.check_active_model(strict=use_strict),
            self.check_running_context(),
            self.check_memory_store(),
            self.check_voice_subsystem(),
        ]
        total_time_ms = (time.time() - start_time) * 1000

        pass_count = sum(1 for r in results if r.status == "PASS")
        warn_count = sum(1 for r in results if r.status == "WARN")
        fail_count = sum(1 for r in results if r.status == "FAIL")

        overall_status = (
            "OPTIMAL"
            if fail_count == 0 and warn_count == 0
            else "NOMINAL"
            if fail_count == 0
            else "DEGRADED"
        )

        return {
            "timestamp": datetime.now().isoformat(),
            "overall_status": overall_status,
            "total_latency_ms": round(total_time_ms, 2),
            "pass_count": pass_count,
            "warn_count": warn_count,
            "fail_count": fail_count,
            "results": results,
        }

    # ── Diagnostic Checks ────────────────────────────────────

    def check_os_and_hardware(self) -> DiagnosticResult:
        t0 = time.time()
        try:
            os_name = platform.system()
            release = platform.release()
            arch = platform.machine()
            cpu_cores = os.cpu_count() or 1
            load = os.getloadavg() if hasattr(os, "getloadavg") else (0, 0, 0)
            detail = (
                f"{os_name} {release} ({arch}) | "
                f"{cpu_cores} Cores | Load: {load[0]:.2f}, {load[1]:.2f}, {load[2]:.2f}"
            )
            return DiagnosticResult("Compute & Host OS", "PASS", detail, (time.time() - t0) * 1000)
        except Exception as e:
            return DiagnosticResult("Compute & Host OS", "WARN", str(e), (time.time() - t0) * 1000)

    def check_storage(self, *, strict: bool | None = None) -> DiagnosticResult:
        use_strict = self.strict if strict is None else strict
        t0 = time.time()
        try:
            target = get_config_dir()
            target.mkdir(parents=True, exist_ok=True)
            if not os.access(target, os.W_OK):
                return DiagnosticResult(
                    "Storage Telemetry",
                    "FAIL",
                    f"Home directory is not writable: {target}",
                    (time.time() - t0) * 1000,
                )
            total, used, free = shutil.disk_usage(target)
            free_gb = free / (1024 ** 3)
            total_gb = total / (1024 ** 3)
            used_pct = (used / total) * 100
            if free_gb > 10:
                status = "PASS"
            elif free_gb > 2 or (not use_strict and free_gb > 0.05):
                status = "WARN"
            else:
                status = "FAIL"
            detail = f"{free_gb:.1f} GB free of {total_gb:.1f} GB ({used_pct:.1f}% utilized) | Home: {target}"
            return DiagnosticResult("Storage Telemetry", status, detail, (time.time() - t0) * 1000)
        except Exception as e:
            return DiagnosticResult("Storage Telemetry", "FAIL", str(e), (time.time() - t0) * 1000)

    def check_ollama_service(self, *, strict: bool | None = None) -> DiagnosticResult:
        """Verify Ollama REST endpoint responsiveness. Non-strict offline returns WARN."""
        use_strict = self.strict if strict is None else strict
        t0 = time.time()
        host = self.config.ollama_host
        offline_status = "FAIL" if use_strict else "WARN"
        try:
            r = httpx.get(f"{host}/api/tags", timeout=3.0)
            latency = (time.time() - t0) * 1000
            if r.status_code == 200:
                data = r.json()
                models = [m["name"] for m in data.get("models", [])]
                detail = f"Endpoint active at {host} | {len(models)} local models catalogued"
                return DiagnosticResult("Ollama Core Daemon", "PASS", detail, latency)
            detail = f"Endpoint returned unexpected status: {r.status_code}"
            return DiagnosticResult("Ollama Core Daemon", offline_status, detail, latency)
        except (httpx.ConnectError, httpx.TimeoutException):
            latency = (time.time() - t0) * 1000
            detail = f"Unable to reach {host}. Offline fallback active ('ollama serve' optional)"
            return DiagnosticResult("Ollama Core Daemon", offline_status, detail, latency)
        except Exception as e:
            latency = (time.time() - t0) * 1000
            return DiagnosticResult("Ollama Core Daemon", offline_status, str(e), latency)

    def check_active_model(self, *, strict: bool | None = None) -> DiagnosticResult:
        """Verify presence of designated model/fallback or cloud provider."""
        use_strict = self.strict if strict is None else strict
        t0 = time.time()
        target = self.config.model_name
        fallback = self.config.model_fallback
        offline_status = "FAIL" if use_strict else "WARN"
        try:
            r = httpx.get(f"{self.config.ollama_host}/api/tags", timeout=3.0)
            if r.status_code != 200:
                return DiagnosticResult(
                    "Model Allocation",
                    offline_status,
                    f"Cannot query Ollama tags (HTTP {r.status_code}); offline fallback ready",
                    (time.time() - t0) * 1000,
                )

            available = [m["name"] for m in r.json().get("models", [])]
            available_base = {m.split(":")[0]: m for m in available}

            if target in available or target.split(":")[0] in available_base:
                detail = f"Primary model '{target}' mounted and verified"
                return DiagnosticResult("Model Allocation", "PASS", detail, (time.time() - t0) * 1000)
            if fallback and (fallback in available or fallback.split(":")[0] in available_base):
                detail = f"Primary '{target}' missing; fallback '{fallback}' available"
                return DiagnosticResult("Model Allocation", "WARN", detail, (time.time() - t0) * 1000)

            detail = f"Neither primary '{target}' nor fallback '{fallback}' found locally"
            return DiagnosticResult("Model Allocation", offline_status, detail, (time.time() - t0) * 1000)
        except Exception as e:
            detail = f"Local model check skipped ({type(e).__name__}); offline fallback ready"
            return DiagnosticResult("Model Allocation", offline_status, detail, (time.time() - t0) * 1000)

    def check_running_context(self) -> DiagnosticResult:
        t0 = time.time()
        context_file = self.config.context_file
        if not context_file.exists():
            detail = f"Dossier missing at {context_file}. Using baseline fallback."
            return DiagnosticResult("Running Context Dossier", "WARN", detail, (time.time() - t0) * 1000)

        try:
            content = context_file.read_text(errors="replace")
            size_bytes = len(content)
            has_identity = "Tyler Celotta" in content
            status = "PASS" if has_identity else "WARN"
            detail = (
                f"{context_file.name} ({size_bytes} bytes) | "
                f"{'Grounded to Tyler Celotta' if has_identity else 'Generic identity'}"
            )
            return DiagnosticResult("Running Context Dossier", status, detail, (time.time() - t0) * 1000)
        except Exception as e:
            return DiagnosticResult("Running Context Dossier", "FAIL", str(e), (time.time() - t0) * 1000)

    def check_memory_store(self) -> DiagnosticResult:
        t0 = time.time()
        mem_dir = self.config.memory_dir
        try:
            mem_dir.mkdir(parents=True, exist_ok=True)
            notes_file = mem_dir / "notes.json"
            facts_file = mem_dir / "facts.json"
            sessions_dir = mem_dir / "sessions"

            notes_count = 0
            if notes_file.exists():
                notes_count = len(json.loads(notes_file.read_text(encoding="utf-8") or "[]"))

            facts_count = 0
            if facts_file.exists():
                facts_count = len(json.loads(facts_file.read_text(encoding="utf-8") or "{}"))

            sessions_count = len(list(sessions_dir.glob("*.json"))) if sessions_dir.exists() else 0

            detail = (
                f"Repository: {mem_dir} | "
                f"{notes_count} Notes | {facts_count} Facts | {sessions_count} Archived Sessions"
            )
            return DiagnosticResult("Memory Repository", "PASS", detail, (time.time() - t0) * 1000)
        except Exception as e:
            return DiagnosticResult("Memory Repository", "FAIL", str(e), (time.time() - t0) * 1000)

    def _check_say(self) -> tuple[bool, str]:
        if platform.system() != "Darwin" or shutil.which("say") is None:
            return False, ""
        voice_name = self.config.tts_voice
        try:
            check_voice = subprocess.run(
                ["say", "-v", "?"],
                capture_output=True,
                text=True,
                timeout=3,
            )
            found_voice = voice_name.lower() in check_voice.stdout.lower()
            suffix = "(Installed)" if found_voice else "(Default fallback)"
            return True, f"macOS 'say' online | Voice: {voice_name} {suffix}"
        except Exception:
            return True, "macOS 'say' available"

    def _check_pyttsx3(self) -> bool:
        try:
            import pyttsx3  # noqa: F401
            return True
        except ImportError:
            return False

    def check_voice_subsystem(self) -> DiagnosticResult:
        """Check Voicebox, macOS 'say', and pyttsx3 availability accurately."""
        t0 = time.time()
        engine_type = (self.config.tts_engine or "voicebox").strip().lower()
        try:
            if engine_type in ("voicebox", "auto"):
                vb_url = self.config.voicebox_url.rstrip("/")
                vb_online = False
                try:
                    resp = httpx.get(f"{vb_url}/health", timeout=0.6)
                    vb_online = 200 <= resp.status_code < 300
                except Exception:
                    vb_online = False

                if vb_online:
                    detail = f"Voicebox online at {vb_url} | Voice: {self.config.voicebox_voice}"
                    return DiagnosticResult("Vocal Synthesis", "PASS", detail, (time.time() - t0) * 1000)

                say_ok, say_detail = self._check_say()
                if say_ok:
                    detail = f"Voicebox offline ({vb_url}); fallback active -> {say_detail}"
                    return DiagnosticResult("Vocal Synthesis", "PASS", detail, (time.time() - t0) * 1000)

                if self._check_pyttsx3():
                    detail = f"Voicebox offline ({vb_url}); fallback active -> pyttsx3 online"
                    return DiagnosticResult("Vocal Synthesis", "PASS", detail, (time.time() - t0) * 1000)

                return DiagnosticResult(
                    "Vocal Synthesis",
                    "WARN",
                    f"Voicebox offline ({vb_url}) and no local TTS fallback found",
                    (time.time() - t0) * 1000,
                )

            if engine_type == "say":
                say_ok, say_detail = self._check_say()
                if say_ok:
                    status = "PASS" if "(Installed)" in say_detail else "WARN"
                    return DiagnosticResult("Vocal Synthesis", status, say_detail, (time.time() - t0) * 1000)
                return DiagnosticResult("Vocal Synthesis", "WARN", "macOS 'say' unavailable on this platform", (time.time() - t0) * 1000)

            if engine_type == "pyttsx3":
                if self._check_pyttsx3():
                    return DiagnosticResult("Vocal Synthesis", "PASS", "pyttsx3 engine installed", (time.time() - t0) * 1000)
                return DiagnosticResult("Vocal Synthesis", "WARN", "pyttsx3 not installed", (time.time() - t0) * 1000)

            return DiagnosticResult(
                "Vocal Synthesis",
                "WARN",
                f"Unknown TTS engine '{engine_type}' configured",
                (time.time() - t0) * 1000,
            )
        except Exception as e:
            return DiagnosticResult("Vocal Synthesis", "WARN", str(e), (time.time() - t0) * 1000)

    # ── Formatting ───────────────────────────────────────────

    def format_terminal_report(self, telemetry: dict[str, Any]) -> str:
        lines = []
        lines.append("\033[1m\033[36m" + "═" * 68 + "\033[0m")
        lines.append("\033[1m\033[96m  J.A.R.V.I.S. SYSTEM DIAGNOSTIC TELEMETRY // MARK I\033[0m")
        lines.append(
            f"\033[2m  Timestamp: {telemetry['timestamp']}  |  Scan time: {telemetry['total_latency_ms']:.1f}ms\033[0m"
        )
        lines.append("\033[1m\033[36m" + "═" * 68 + "\033[0m")
        lines.append("")

        for r in telemetry["results"]:
            if r.status == "PASS":
                tag = "\033[1m\033[92m[PASS]\033[0m"
            elif r.status == "WARN":
                tag = "\033[1m\033[93m[WARN]\033[0m"
            else:
                tag = "\033[1m\033[91m[FAIL]\033[0m"

            latency_str = f"\033[2m({r.latency_ms:.1f}ms)\033[0m" if r.latency_ms > 0 else ""
            lines.append(f"  {tag}  \033[1m{r.name:<24s}\033[0m {latency_str}")
            lines.append(f"         \033[90m↳\033[0m \033[37m{r.detail}\033[0m")
            lines.append("")

        lines.append("\033[2m" + "─" * 68 + "\033[0m")
        status_color = (
            "\033[92m"
            if telemetry["overall_status"] == "OPTIMAL"
            else "\033[93m"
            if telemetry["overall_status"] == "NOMINAL"
            else "\033[91m"
        )
        lines.append(
            f"  Subsystem Summary: "
            f"\033[92m{telemetry['pass_count']} Passed\033[0m, "
            f"\033[93m{telemetry['warn_count']} Warnings\033[0m, "
            f"\033[91m{telemetry['fail_count']} Failed\033[0m  |  "
            f"Status: {status_color}\033[1m{telemetry['overall_status']}\033[0m"
        )
        lines.append("\033[1m\033[36m" + "═" * 68 + "\033[0m")
        return "\n".join(lines)
