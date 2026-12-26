# J.A.R.V.I.S. Cross-Form Integration Inventory & Changelog

**Target Workspace:** `/Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant`  
**Release:** `0.2.0` (`Mark II`)

---

## 1. Inspected Source Repositories

| # | Source | Path | Role |
|---|---|---|---|
| 1 | **Jarvis (Target)** | `/Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant` | Existing macOS Terminal CLI (`jarvis/`), Flask Web HUD (`jarvis/web/`), Vorssaint 19-tool suite, Voice/Vision modules, and offline iOS 18.6 SwiftUI app (`jarvis-ios/`). |
| 2 | **OpenJarvis** | `/Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Other Jarvis githubs/OpenJarvis-main` | Env-aware home isolation, multi-provider engine adapters, `LoopGuard`, security scanners/SSRF/file permissions, provenance-aware memory, SQLite FTS5 traces, `SKILL.md` skills, DAG workflows, and persistent scheduler. |
| 3 | **OpenUltron** | `/Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Other Jarvis githubs/OpenUltron-main` | Safety redaction + confirmation gates + SQLite action audit, OmniRoute + `cloud-keys.env` routing, `phone_link` companion auth, Desktop/Wake-Word companion, Sentinel Orb/Humanoid presence, and Pilot UI automation protocol. |

---

## 2. Integrated Capabilities by Source & Target Form

### 2.1 Foundation, Security & Multi-Provider Core (`jarvis/core/`, `jarvis/security/`, `jarvis/memory/`, `jarvis/traces/`, `jarvis/skills/`, `jarvis/workflow/`)

| Source Module(s) | Integrated Capability | Target File(s) | Affected Forms |
|---|---|---|---|
| OpenJarvis `core/paths.py` | Env-aware home resolution (`$JARVIS_HOME` > `$OPENJARVIS_HOME` > `$XDG_DATA_HOME/jarvis` > `~/.jarvis`) + `ConfigurationError` blocking writes inside the source repo tree | `jarvis/core/paths.py`, `jarvis/core/config.py`, `jarvis/config/settings.yaml` | All Python forms |
| OpenJarvis `engine/` + OpenUltron `server/ultron_brain.py` | Pure-Python `ProviderRouter` supporting `ollama` (default), `omniroute`, `openai`, `gemini`, `claude` (native `/v1/messages` + SSE), `openrouter`, `nvidia`, `deepseek`, `custom`, loading `<config_dir>/cloud-keys.env`, redacting outbound non-local inputs, and falling back to local Ollama / deterministic telemetry | `jarvis/core/providers.py`, `jarvis/core/engine.py` | CLI, Web HUD, Daemon, Desktop |
| OpenJarvis `agents/loop_guard.py` | Pure-Python `LoopGuard`: SHA-256 identical-call cap, A-B-A-B ping-pong detection, per-tool poll budget, and 4-stage context compression for `/agent` / `--agent` | `jarvis/core/loop_guard.py`, `jarvis/core/engine.py` | CLI, Web HUD, Daemon, Desktop |
| OpenUltron `server/ultron_safety.py` + `server/ultron_brain.py` | Secret/PII redaction (`redact()`, `looks_secret()` for API keys, JWTs, private keys, OTPs, headers, Luhn-valid cards, env/key-file secrets), SQLite `ActionAuditLog` (5000-row cap in `safety.db`), hard-blocked destructive shell patterns, and 120s-TTL `ConfirmationManager` (`/confirm`, `/cancel`, natural yes/no interception, fail-closed `unattended=True`) | `jarvis/security/safety.py`, `jarvis/core/engine.py`, `jarvis/tools/governance_tools.py` | CLI, Web HUD, Daemon, Desktop |
| OpenJarvis `security/{ssrf.py, injection_scanner.py, file_utils.py}` | Fail-closed `check_ssrf()` blocking metadata/private/mapped/disguised IPs & unresolvable DNS on `/fetch`; `scan_prompt_injection()` on fetched content & skills; `secure_create()` (`0700` dirs / `0600` files) | `jarvis/security/ssrf.py`, `jarvis/security/injection.py`, `jarvis/security/file_utils.py`, `jarvis/tools/fetch_tools.py` | CLI, Web HUD, Daemon, Desktop |
| OpenJarvis `memory/store.py` | `fcntl.flock` cross-process locking + reload-before-write + atomic `os.replace` for `notes.json`/`facts.json`, plus `trusted`/`auto`/`untrusted` provenance quarantine | `jarvis/memory/store.py` | CLI, Web HUD, Daemon, Desktop |
| OpenJarvis `traces/store.py` | Thread-safe SQLite FTS5 `TraceStore` (`traces`, `trace_steps`, `traces_fts` triggers, safe phrase escaping, feedback scores) + `/traces` & `jarvis trace` | `jarvis/traces/store.py`, `jarvis/tools/governance_tools.py` | CLI, Web HUD, Daemon, Desktop |
| OpenJarvis `skills/` | `agentskills.io` `SKILL.md` YAML+Markdown parser, loader, dependency cycle pruning, prompt-injection quarantine, `SkillManager`, `/skill`, and 4 built-in skills (`code-review`, `morning-briefing`, `incident-triage`, `research-synthesis`) | `jarvis/skills/*.py`, `jarvis/skills/builtin/*/SKILL.md`, `jarvis/tools/governance_tools.py` | CLI, Web HUD, Daemon |
| OpenJarvis `workflow/` | Sequential & DAG `WorkflowRunner` (`{{prev}}` substitution, `unattended=True` enforcement), `/workflow`, and built-in `daily-check.yaml` | `jarvis/workflow/*.py`, `jarvis/workflow/builtin/daily-check.yaml`, `jarvis/tools/governance_tools.py` | CLI, Web HUD, Daemon |

### 2.2 Tools, Vision, Voice & Entrypoints (Forms A, D, E)

| Source Module(s) | Integrated Capability | Target File(s) | Form |
|---|---|---|---|
| Jarvis existing `tools/vorssaint_tools.py` | Wired all 19 Vorssaint tools into `JarvisEngine` (60 total registered tools) and migrated storage from hardcoded `~/.jarvis` to `get_config_dir() / "vorssaint"` with `fcntl.flock` + `atexit` caffeinate cleanup | `jarvis/tools/vorssaint_tools.py`, `jarvis/core/engine.py` | CLI, Web HUD, Daemon, Desktop |
| OpenUltron `server/pilot_mode.py` | macOS AppleScript `System Events` Pilot (`open`, `click`, `type`, `press`, `scroll`, `wait`, `done`), blocked sensitive apps (`Keychain Access`, `Passwords`, `1Password`, banking), `looks_secret()` guard, Accessibility check, confirmation gate, and `--dry-run` | `jarvis/tools/pilot_tools.py`, `jarvis/core/engine.py` | CLI, Web HUD, Desktop |
| Jarvis existing `vision/` & `voice/` | Isolated `FaceIDEngine`, `capture_screen()`, and `AudioManager` writes under `get_config_dir()` / `get_cache_dir()` / `get_data_dir()`; added graceful headless/TCC fallbacks and non-strict offline `SystemDiagnostics` | `jarvis/vision/*.py`, `jarvis/voice/audio_manager.py`, `jarvis/core/diagnostics.py` | CLI, Web HUD, Desktop |
| OpenJarvis `scheduler/` | Persistent SQLite `SchedulerStore` & pure-Python 5-field cron/interval/once `TaskScheduler` (`unattended=True`), exposed via `python3 -m jarvis.daemon` and `jarvis schedule` | `jarvis/daemon/scheduler.py`, `jarvis/daemon/__main__.py` | **Form D (Daemon)**, CLI, Web HUD |
| OpenUltron `ultron_desktop.py` + `ultron_voice.py` | macOS `NSStatusBar` menu-bar & wake-word (`"Jarvis"` / `"Hey Jarvis"`) companion with `has_window_server()` check, operator `FaceIDEngine` verification, and `--dry-run` / `--status` / `--wake` headless mode | `jarvis/desktop/companion.py`, `jarvis/desktop/__main__.py` | **Form E (Desktop)**, CLI |
| Jarvis `jarvis/__main__.py` + OpenJarvis CLI | Two-stage `argparse` supporting interactive REPL, `--ask` / `ask`, `doctor [--strict]`, `web`, `daemon`, `desktop`, `skill`, `schedule`, `trace`, `pair`, plus `pyproject.toml` `jarvis` console script | `jarvis/__main__.py`, `pyproject.toml` | **Form A (CLI)** |

### 2.3 Web HUD Server & UI (Form B — `jarvis/web/`)

| Source Module(s) | Integrated Capability | Target File(s) |
|---|---|---|
| OpenUltron `phone_link.py` + security hardening | `PhoneLink` remote auth (`X-Jarvis-Phone` verified with `secrets.compare_digest` against `<config_dir>/phone.key`), localhost-only `/api/pair`, `X-Forwarded-For` / `Tailscale-User-Login` detection, plus `Origin`/`Referer`/`Sec-Fetch-Site` CSRF/DNS-rebinding guards | `jarvis/security/phone_link.py`, `jarvis/web/app.py` |
| OpenUltron `sentinel_mode.py` + OpenJarvis Studio routes | Thread-safe lazy `get_engine()` (`_engine_init_lock` + `_engine_request_lock`), structured `/api/health`, `/api/providers`, `/api/skills`, `/api/schedule`, `/api/traces`, `/api/audit`, `/api/confirm`, `/api/pair`, `/api/presence` (`orb` \| `humanoid`), `/api/notes`, `/api/facts`, `/api/context`, and hardened `/api/vision/*` cache validation | `jarvis/web/app.py` |
| OpenUltron Sentinel UI + Stark HUD | Collapsible **Ops Matrix** drawer (Skills, Scheduler, Traces, Safety Audit, Companion Pair, Dossier), provider selector, pending confirmation banner, and Orb/Humanoid Sentinel presence toggle | `jarvis/web/templates/index.html`, `jarvis/web/static/css/style.css`, `jarvis/web/static/js/app.js` |

### 2.4 iOS App Enhancements (Form C — `jarvis-ios/`)

| Source Module(s) | Integrated Capability | Target File(s) |
|---|---|---|
| OpenUltron `ultron_safety.py` + confirmation gate | On-device `SafetyGuard` (secret/OTP/JWT/Luhn-card redaction, capped `safety_audit.json`, TTL `pendingConfirmation` wired into `JarvisEngine`, `/delnote`, `FilesWorkspaceView`, and `OperationsHubView` via `/audit`, `/confirm`, `/cancel`) | `jarvis-ios/JARVIS/Core/SafetyGuard.swift`, `jarvis-ios/JARVIS/Core/JarvisEngine.swift`, `jarvis-ios/JARVIS/Tools/NoteTools.swift`, `jarvis-ios/JARVIS/Views/FilesWorkspaceView.swift`, `jarvis-ios/JARVIS/Views/OperationsHubView.swift` |
| OpenUltron `phone_link.py` | Authenticated `CompanionLinkService` (`/companion` + UI in `ContextDossierView` & `OperationsHubView`) syncing `/api/health`, `/api/tools`, `/api/schedule`, `/api/chat`, `/api/confirm` with `X-Jarvis-Phone`, enforcing `https://` (`tailscale serve`) for remote & Tailscale CGNAT (`100.64.0.0/10`) hosts under iOS ATS, and falling back cleanly to 100% offline `OfflineBrain` / `LocalLLMService` | `jarvis-ios/JARVIS/Core/CompanionLinkService.swift`, `jarvis-ios/JARVIS/Core/JarvisEngine.swift`, `jarvis-ios/JARVIS/Views/ContextDossierView.swift`, `jarvis-ios/JARVIS/Views/OperationsHubView.swift`, `jarvis-ios/JARVIS/Resources/Info.plist` |
| OpenJarvis `scheduler/` | Offline `RoutineScheduler` (`interval` / `daily` / `once`) persisted to `Documents/JARVIS/routines.json`, exposed via `/routine` and `OperationsHubView` | `jarvis-ios/JARVIS/Core/RoutineScheduler.swift`, `jarvis-ios/JARVIS/Core/JarvisEngine.swift`, `jarvis-ios/JARVIS/Views/OperationsHubView.swift` |
| OpenJarvis `skills/` | `SkillCatalog` parsing `SKILL.md` YAML+Markdown under `Documents/JARVIS/skills/` with 4 starter skills, injection quarantine, cycle detection, `/skill`, and `OfflineBrain` prompt injection | `jarvis-ios/JARVIS/Core/SkillCatalog.swift`, `jarvis-ios/JARVIS/Core/OfflineBrain.swift`, `jarvis-ios/JARVIS/Views/ContextDossierView.swift` |
| Xcode Project | Registered all new Swift files in `PBXBuildFile`, `PBXFileReference`, and `PBXSourcesBuildPhase` | `jarvis-ios/JARVIS.xcodeproj/project.pbxproj` |

---

## 3. Explicitly Deferred & Optional Items

### Deferred Scope (Not Built / Not Required)
- **Rust PyO3 extension (`openjarvis-rust`)**: Requires `cargo`/`rustc`; replaced with pure-Python implementations (`LoopGuard`, SQLite FTS5 `TraceStore`, 5-field cron matcher, redaction/SSRF guards).
- **Tauri desktop wrapper & multi-channel messaging daemons**: Excluded in favor of the lightweight Flask Web HUD (`jarvis.web.app`) and native macOS `AppKit` menu-bar companion (`jarvis.desktop`).
- **Windows `ctypes` / UIAutomation Pilot & Android APK (`OpenUltron/android`)**: Replaced with macOS AppleScript `System Events` `PilotTool` and native SwiftUI iOS (`jarvis-ios/`).
- **Heavy ML dependencies (`torch`, `faiss-cpu`, `colbert-ai`, `dspy`)**: Excluded from core requirements to keep installation fast and deterministic on standard Python 3.11+.

### Optional Runtime Requirements
- **Local Ollama models (`ollama serve`)**: Required only for live local LLM generation; all forms start cleanly in `offline-fallback` degraded mode and execute slash commands/tools when Ollama is offline.
- **Cloud Provider Keys (`$JARVIS_HOME/cloud-keys.env`)**: Optional keys (`OPENAI_API_KEY`, `GEMINI_API_KEY`, `ANTHROPIC_API_KEY`, `OPENROUTER_API_KEY`, `NVIDIA_API_KEY`, `DEEPSEEK_API_KEY`, `OMNIROUTE_API_KEY`) for non-local routing.
- **Voicebox TTS (`127.0.0.1:17493`) / `pyobjc`**: Optional; TTS falls back to macOS `say` and Desktop Companion falls back to headless state-machine mode when `AppKit`/`Quartz` or a WindowServer session is absent.
- **iOS Physical Device / Simulator Build**: Requires non-sandboxed Xcode with internet access (or cached SwiftPM artifacts) to resolve `mlx-swift-lm` / `ObservationMacros` and an Apple Developer signing Team in `JARVIS.xcodeproj` for physical iPhone deployment. (All Swift sources already compile cleanly with `#if canImport(MLXLLM) && canImport(MLXLMCommon)` guards.)
