# J.A.R.V.I.S. Assistant Ecosystem

**Just A Rather Very Intelligent System — Mark II (`0.2.0`)**

A cross-form personal AI assistant tailored for **Tyler Celotta**, combining local-first AI (Ollama / Apple MLX), optional multi-provider cloud routing with automatic secret redaction, persistent memory and FTS5 traces, `SKILL.md` skills, DAG workflows, a background task scheduler, a Flask Web HUD, a macOS menu-bar/wake-word companion, and an offline-capable iPhone 15 Pro (iOS 18.6) SwiftUI app.

See [`INTEGRATION_INVENTORY.md`](INTEGRATION_INVENTORY.md) for the full cross-source inventory of capabilities integrated from `Apps/Assistant`, `OpenJarvis-main`, and `OpenUltron-main`.

---

## Forms Overview

| Form | Entrypoint / Location | Purpose |
|---|---|---|
| **Form A — Terminal CLI & REPL** | `python3 -m jarvis` / `jarvis` | Interactive streaming chat, `--ask` one-shot commands, `doctor`, `skill`, `schedule`, `trace`, `pair`, and 60 registered tools. |
| **Form B — Web HUD Server** | `python3 -m jarvis.web.app` / `jarvis web` | Stark-inspired browser HUD with SSE chat, Sentinel Orb/Humanoid presence, Ops Matrix drawer, webcam/screen vision, and PhoneLink companion API. |
| **Form C — iOS App** | `jarvis-ios/JARVIS.xcodeproj` | Offline-first SwiftUI iOS 18.6 app with `OfflineBrain`, `LocalLLMService` (MLX-Swift), 51 sensor plugins, `SafetyGuard`, `RoutineScheduler`, `SkillCatalog`, and `CompanionLinkService`. |
| **Form D — Daemon & Task Scheduler** | `python3 -m jarvis.daemon` / `jarvis daemon` | Persistent SQLite `cron` / `interval` / `once` task runner executing due directives under `unattended=True` fail-closed safety rules. |
| **Form E — Desktop Companion** | `python3 -m jarvis.desktop` / `jarvis desktop` | macOS `NSStatusBar` menu-bar & `"Jarvis"` / `"Hey Jarvis"` wake-word companion with automatic headless state-machine fallback (`--dry-run`, `--status`, `--wake`). |

---

## Workspace Layout

```text
Apps/Assistant/
├── README.md                  # Ecosystem overview, setup, configuration & verification commands
├── INTEGRATION_INVENTORY.md   # Cross-source inventory & changelog (Jarvis, OpenJarvis, OpenUltron)
├── pyproject.toml             # PEP 621 / setuptools packaging & `jarvis` console script
├── documentation/             # Reference material & MCU scripts
├── jarvis/                    # Python forms (CLI, Web HUD, Daemon, Desktop Companion)
│   ├── __init__.py            # Package metadata (0.2.0 / Mark II)
│   ├── __main__.py            # Two-stage CLI & interactive REPL
│   ├── requirements.txt       # Runtime dependencies & optional extras
│   ├── config/                # Default settings.yaml & bundled context.md
│   ├── core/                  # Paths, Config, ProviderRouter, OllamaClient, LoopGuard, Engine, Dispatcher, Diagnostics
│   ├── security/              # Redaction, ActionAuditLog, ConfirmationManager, SSRF, Injection scanner, PhoneLink
│   ├── memory/                # Flock-locked atomic ConversationMemory & provenance-aware LongTermMemory
│   ├── traces/                # SQLite FTS5 TraceStore
│   ├── skills/                # SKILL.md parser, loader, dependency cycle pruning & 4 built-in skills
│   ├── workflow/              # Sequential/DAG WorkflowRunner & built-in daily-check.yaml
│   ├── daemon/                # TaskScheduler & SchedulerStore (python3 -m jarvis.daemon)
│   ├── desktop/               # DesktopCompanion & wake-word state machine (python3 -m jarvis.desktop)
│   ├── tools/                 # 60 registered tools (33 core + 19 Vorssaint + 7 governance + macOS Pilot)
│   ├── vision/                # VisionAnalyzer, FaceIDEngine, optical motion, screen capture
│   ├── voice/                 # Voicebox / macOS say / pyttsx3 TTS & isolated AudioManager
│   ├── web/                   # Flask + SSE server, Sentinel HUD & Ops Matrix UI
│   └── tests/                 # Automated unittest suite & subsystem test_suite.py
└── jarvis-ios/                # Native SwiftUI iOS 18.6 Xcode Project (Form C)
```

---

## Installation & Setup

### 1. Python Environment (Forms A, B, D, E)

Requires **Python 3.11+**.

```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant
python3 -m pip install -r jarvis/requirements.txt

# Editable install exposing the `jarvis` console script (requires setuptools>=68.0):
python3 -m pip install --no-deps -e .
```

*(If running in an offline environment without `setuptools` or PyPI access, run directly from the repo root with `PYTHONPATH=. python3 -m jarvis ...`.)*

### 2. Optional Runtimes

- **Local LLM (`ollama`)**: Install Ollama, start `ollama serve`, and pull `llama3.2` (plus optional `deepseek-r1:8b` fallback and `qwen3-vl:8b` for vision). When Ollama is offline, Jarvis starts cleanly in `offline-fallback` degraded mode so all tools, slash commands, scheduler, and HUD endpoints still operate.
- **Cloud Providers**: Create `$JARVIS_HOME/cloud-keys.env` (`0600`) with keys such as `OPENAI_API_KEY`, `GEMINI_API_KEY`, `ANTHROPIC_API_KEY`, `OPENROUTER_API_KEY`, `NVIDIA_API_KEY`, `DEEPSEEK_API_KEY`, or `OMNIROUTE_API_KEY`. Outbound cloud prompts are automatically redacted.
- **macOS Desktop GUI (`pyobjc`)**: Optional for the native `NSStatusBar` menu-bar icon; falls back cleanly to headless mode if absent or without a WindowServer session.
- **Voicebox TTS**: Optional local server at `http://127.0.0.1:17493`; automatically falls back to macOS `say` (`Daniel`).

---

## Configuration & State Isolation (`$JARVIS_HOME`)

Jarvis never writes mutable runtime state inside the source repository (`ConfigurationError` is raised if `$JARVIS_HOME` points inside the checkout). State root precedence:

1. `$JARVIS_HOME`
2. `$OPENJARVIS_HOME`
3. `$XDG_DATA_HOME/jarvis`
4. `~/.jarvis`

Mutable files under the resolved home directory:
- `settings.yaml` — optional user overrides merged over `jarvis/config/settings.yaml`
- `cloud-keys.env` — optional provider API keys (never logged or returned by APIs)
- `context.md` — user-editable dossier overlay (copied on `/context add` from `jarvis/config/context.md`)
- `phone.key` (`0600`) — companion auth token for `X-Jarvis-Phone`
- `memory/`, `vorssaint/`, `vision/`, `audio/`, `cache/`, `skills/`, `workflows/`
- `traces.db`, `scheduler.db`, `safety.db`, `desktop.json`

---

## Quick Launch (Every Form)

```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant

# Form A — Terminal CLI & Interactive REPL
PYTHONPATH=. python3 -m jarvis
PYTHONPATH=. python3 -m jarvis --ask "/briefing"
PYTHONPATH=. python3 -m jarvis doctor

# Form B — Web HUD Server (http://127.0.0.1:5000)
PYTHONPATH=. python3 -m jarvis.web.app
# or: PYTHONPATH=. python3 -m jarvis web --port 5000

# Form C — iOS App (iPhone 15 Pro / iOS 18.6)
open jarvis-ios/JARVIS.xcodeproj

# Form D — Background Daemon & Task Scheduler
PYTHONPATH=. python3 -m jarvis.daemon
PYTHONPATH=. python3 -m jarvis.daemon --once

# Form E — Desktop Menu-Bar & Wake-Word Companion
PYTHONPATH=. python3 -m jarvis.desktop
PYTHONPATH=. python3 -m jarvis.desktop --dry-run
```

---

## Automated Tests & Fresh-Run Verification

```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant

# 1. Full unit & integration test suite (100% offline, exit 0)
PYTHONPATH=. python3 -m unittest discover -s jarvis/tests -v

# 2. Subsystem verification script in isolated JARVIS_HOME
JARVIS_HOME="$(mktemp -d)" PYTHONPATH=. python3 jarvis/tests/test_suite.py

# 3. Fresh-run CLI / Daemon / Desktop smoke checks
JH="$(mktemp -d)"
JARVIS_HOME="$JH" PYTHONPATH=. python3 -m jarvis --diagnostics
JARVIS_HOME="$JH" PYTHONPATH=. python3 -m jarvis --ask "/briefing"
JARVIS_HOME="$JH" PYTHONPATH=. python3 -m jarvis doctor
JARVIS_HOME="$JH" PYTHONPATH=. python3 -m jarvis.daemon --once
JARVIS_HOME="$JH" PYTHONPATH=. python3 -m jarvis.desktop --dry-run

# 4. iOS Swift syntax verification & Simulator build (Xcode)
swiftc -parse $(find jarvis-ios/JARVIS -name "*.swift" | sort)
xcodebuild -project jarvis-ios/JARVIS.xcodeproj -scheme JARVIS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

For detailed per-form guides, see:
- [`jarvis/README.md`](jarvis/README.md) — CLI, Web HUD, Daemon, Desktop Companion, Tools, Providers & Security
- [`jarvis-ios/README.md`](jarvis-ios/README.md) — iOS 18.6 App, MLX LLM, SafetyGuard, Routines, Skills & Tailscale HTTPS Companion Pairing
