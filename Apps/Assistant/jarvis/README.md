# J.A.R.V.I.S. — macOS & Python Forms (`jarvis/`)

> **Just A Rather Very Intelligent System — Mark II (`0.2.0`)**

Complete daily-use guide for all Python-backed J.A.R.V.I.S. forms: **Terminal CLI & REPL**, **Web HUD Server**, **Background Task Scheduler Daemon**, and **Desktop Companion**.

---

## 1. Setup & Configuration

### Install Dependencies

```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant
python3 -m pip install -r jarvis/requirements.txt

# Optional: install editable package + `jarvis` console script (requires setuptools>=68.0)
python3 -m pip install --no-deps -e .
```

### Home Directory Isolation (`$JARVIS_HOME`)

All mutable runtime state lives outside the repository under `$JARVIS_HOME` (precedence: `JARVIS_HOME` > `OPENJARVIS_HOME` > `$XDG_DATA_HOME/jarvis` > `~/.jarvis`).

```bash
# Example: run an isolated test or work profile
export JARVIS_HOME="$HOME/.jarvis-work"
```

### `settings.yaml` & `cloud-keys.env`

Default configuration lives in `jarvis/config/settings.yaml`. Place overrides in `$JARVIS_HOME/settings.yaml` (or pass `--config /path/to/settings.yaml`). Key sections:

- **`model`**: `name` (`llama3.2`), `fallback` (`deepseek-r1:8b`), `host` (`http://localhost:11434`), `temperature`, `top_p`, `max_tokens`, `context_window`.
- **`provider`**:
  - `active`: `"ollama"` (default), `"omniroute"`, `"openai"`, `"gemini"`, `"claude"`, `"openrouter"`, `"nvidia"`, `"deepseek"`, or `"custom"`.
  - `fallback`: `"ollama"` (automatic fallback if cloud request fails or credentials are missing).
  - `keys_file`: `"cloud-keys.env"` (resolved inside `$JARVIS_HOME`).
  - `omniroute_url`: `"http://127.0.0.1:20128"`, `omniroute_model`: `"ultron-free"`.
- **`security`**: `redact_cloud_inputs` (`true`), `ssrf_protection` (`true`), `injection_scanning` (`true`), `require_confirmation` (`true`), `confirm_destructive_memory` (`false`), `confirmation_ttl_seconds` (`120`), `audit_log_enabled` (`true`).
- **`agent`**: `enabled` (`false` by default — single-turn + directive dispatcher; set `true` or pass `--agent` for multi-step `LoopGuard` loop up to `max_steps: 8`).
- **`skills`**: `directories` (`["skills/builtin", "~/.jarvis/skills"]`).
- **`scheduler`**: `poll_interval_seconds` (`30`).
- **`voice`**: `tts_engine` (`"voicebox"`, falling back to macOS `"say"` with `"Daniel"`), `voicebox_url` (`http://127.0.0.1:17493`).

To configure cloud API keys safely (`0600` permissions):
```bash
mkdir -p "${JARVIS_HOME:-$HOME/.jarvis}"
cat <<'EOF' > "${JARVIS_HOME:-$HOME/.jarvis}/cloud-keys.env"
OPENAI_API_KEY=sk-...
GEMINI_API_KEY=AIza...
ANTHROPIC_API_KEY=sk-ant-...
OPENROUTER_API_KEY=sk-or-...
NVIDIA_API_KEY=nvapi-...
DEEPSEEK_API_KEY=sk-...
OMNIROUTE_API_KEY=...
EOF
chmod 600 "${JARVIS_HOME:-$HOME/.jarvis}/cloud-keys.env"
```
All outbound messages sent to non-local providers pass through `redact()` (masking API keys, JWTs, private keys, OTPs, headers, Luhn-valid cards, and env/key-file secrets).

---

## 2. Form A — Terminal CLI & Interactive REPL

Run with `PYTHONPATH=. python3 -m jarvis` (or `jarvis` if installed via `pip install -e .`):

```text
python3 -m jarvis [options] [subcommand]

Top-level options:
  --config, -c PATH    Path to a custom settings.yaml
  --model, -m NAME     Override active LLM model
  --provider NAME      Override active LLM provider
  --voice, -v          Enable text-to-speech output
  --no-stream          Disable streaming output
  --no-greeting        Skip startup greeting
  --diagnostics, -d    Run subsystem diagnostics scan and exit
  --ask PROMPT         Execute one prompt or /command and exit
  --agent              Enable multi-step agent loop (LoopGuard)
  --strict             Fail startup if Ollama / primary model is unreachable
```

### Subcommands

```bash
PYTHONPATH=. python3 -m jarvis                              # Interactive REPL
PYTHONPATH=. python3 -m jarvis chat                         # Explicit interactive REPL
PYTHONPATH=. python3 -m jarvis ask "What is the time?"      # One-shot prompt
PYTHONPATH=. python3 -m jarvis --ask "/briefing"            # One-shot slash command
PYTHONPATH=. python3 -m jarvis doctor [--strict]            # 7-subsystem diagnostics
PYTHONPATH=. python3 -m jarvis skill [list|show <name>|run <name> [input]|quarantined]
PYTHONPATH=. python3 -m jarvis schedule [list|add <type> <expr> <prompt>|remove <id>|run <id>]
PYTHONPATH=. python3 -m jarvis trace [list|recent [n]|search <query>|show <id>]
PYTHONPATH=. python3 -m jarvis pair [status|create|unpair]  # Companion phone.key
PYTHONPATH=. python3 -m jarvis web [--host 127.0.0.1] [--port 5000] [--debug]
PYTHONPATH=. python3 -m jarvis daemon [run|once|status|list]
PYTHONPATH=. python3 -m jarvis desktop [--dry-run|--status|--wake "<phrase>"]
```

---

## 3. Form B — Web HUD Server (`jarvis.web.app`)

Launch the Flask + SSE interface:
```bash
PYTHONPATH=. python3 -m jarvis.web.app --host 127.0.0.1 --port 5000
# Open http://127.0.0.1:5000
```

### UI Highlights
- **Sentinel Presence Core**: Toggle between **Orb** (Arc Reactor) and **Humanoid** (visor) look modes and live voice states (`idle`, `listening`, `thinking`, `speaking`).
- **Provider Selector & Health Badge**: Switch active LLM providers (`ollama`, `omniroute`, `openai`, `gemini`, `claude`, `openrouter`, `nvidia`, `deepseek`, `custom`) without exposing credentials.
- **Ops Matrix Drawer (`⌘ OPS MATRIX`)**: Tabbed drawer for **Skills**, **Scheduler**, **Traces**, **Safety Audit**, **Companion Pair**, and **Dossier** (notes, facts, `context.md`).
- **Pending Safety Confirmation Banner**: Approve or cancel gated actions inline (`✓ CONFIRM` / `✕ CANCEL`).
- **Tactical Sensor HUD (`👁️ SENSOR HUD`)**: Live webcam optical motion tracking, facial enrollment/verification, and screen vision analysis.

### HTTP & SSE Routes

| Route | Methods | Purpose |
|---|---|---|
| `/` | `GET` | Serves the Stark Web HUD interface. |
| `/api/health` | `GET` | Health status, version, active provider/model, `degraded_mode`, `scheduler_active`. |
| `/api/status` | `GET` | Live system telemetry, memory turn count, facts count, and presence. |
| `/api/chat` | `POST` | Synchronous chat or slash command execution (`{"message": "...", "agent_mode": false}`). |
| `/api/chat/stream` | `POST` | Token-by-token Server-Sent Events (SSE) stream. |
| `/api/clear` | `POST` | Clears conversation history while keeping long-term memory. |
| `/api/tools` | `GET` | Lists all 60 registered tools with descriptions and usage. |
| `/api/providers` | `GET`, `POST` | Lists providers or switches active provider/model (never leaks keys). |
| `/api/skills` | `GET` | Lists discovered `SKILL.md` skills. |
| `/api/schedule` | `GET`, `POST` | Lists or creates scheduled tasks (`cron`, `interval`, `once`). |
| `/api/schedule/<task_id>` | `DELETE` | Removes a scheduled task. |
| `/api/traces` | `GET` | Searches SQLite FTS5 traces (`?q=...&limit=...`). |
| `/api/audit` | `GET` | Returns recent redacted `ActionAuditLog` entries. |
| `/api/confirm` | `GET`, `POST` | Inspects or resolves pending confirmations (`{"decision": "yes"|"no", "token_id": "..."}`). |
| `/api/pair` | `GET`, `POST`, `DELETE` | **Localhost-only** companion `phone.key` status, creation (`token`), and unpairing. |
| `/api/presence` | `GET`, `POST` | Gets or updates Sentinel look (`"orb"` \| `"humanoid"`) and state. |
| `/api/notes`, `/api/facts`, `/api/context` | `GET`, `POST` | Inspects or updates persistent notes, trust-tagged facts, and `context.md`. |
| `/api/vision/{analyze,enroll,verify}` | `POST` | Validates base64 image payloads, uses `$JARVIS_HOME/cache`, and runs vision/FaceID. |

### Web Security & Remote iOS Pairing (PhoneLink + Tailscale HTTPS)
- **CSRF / DNS-Rebinding Guard**: Mutating requests (`POST`/`PUT`/`DELETE`/`PATCH`) enforce `Origin`/`Referer` localhost host checks and block `Sec-Fetch-Site: cross-site`.
- **PhoneLink Middleware**: Requests from non-localhost addresses, mismatched `Host` headers, or proxies (`X-Forwarded-For` / `Tailscale-User-Login`) must supply `X-Jarvis-Phone: <token>` matching `$JARVIS_HOME/phone.key` (`403` otherwise). `/api/pair` is strictly localhost-only.
- **Pairing an iPhone over Tailscale HTTPS**:
  1. Generate a pairing key on your Mac: `PYTHONPATH=. python3 -m jarvis pair create` (or via `POST http://127.0.0.1:5000/api/pair`).
  2. Keep Flask bound to localhost (`127.0.0.1:5000`) and expose TLS cleanly via Tailscale:
     ```bash
     tailscale serve --bg 5000
     ```
  3. On the iOS app (`DOSSIER` or `OPS` tab), enter `https://<your-mac>.<tailnet>.ts.net` and the generated token.

---

## 4. Form D — Daemon & Task Scheduler (`jarvis.daemon`)

SQLite-backed `TaskScheduler` (`$JARVIS_HOME/scheduler.db`) supporting 5-field `cron`, `interval` (seconds), and `once` (ISO timestamp) tasks. Scheduled tasks execute with `unattended=True` (confirmation-gated actions fail closed and are logged to `safety.db`).

```bash
# Run persistent scheduler loop
PYTHONPATH=. python3 -m jarvis.daemon

# Execute all currently due tasks once and exit
PYTHONPATH=. python3 -m jarvis.daemon --once

# Inspect status or task list
PYTHONPATH=. python3 -m jarvis.daemon --status
PYTHONPATH=. python3 -m jarvis.daemon --list
```

Create tasks from CLI or chat:
```bash
PYTHONPATH=. python3 -m jarvis schedule add interval 3600 "/briefing"
PYTHONPATH=. python3 -m jarvis schedule add cron "0 8 * * *" "/workflow run daily-check"
```

---

## 5. Form E — Desktop Companion (`jarvis.desktop`)

macOS `NSStatusBar` menu-bar & wake-word (`"Jarvis"` / `"Hey Jarvis"`) companion with operator biometric hook (`FaceIDEngine`) and 8-second follow-up conversation window:

```bash
# Launch macOS menu-bar GUI (automatically falls back to headless REPL when no WindowServer)
PYTHONPATH=. python3 -m jarvis.desktop

# Deterministic headless check (no GUI required)
PYTHONPATH=. python3 -m jarvis.desktop --dry-run

# Inspect companion JSON status or test a wake phrase
PYTHONPATH=. python3 -m jarvis.desktop --status
PYTHONPATH=. python3 -m jarvis.desktop --wake "Hey Jarvis /time"
```

---

## 6. Registered Tools (60 Total)

### Core & macOS System Tools (33)
- **System & Diagnostics**: `/shell`, `/sysinfo`, `/time`, `/calc`, `/context`, `/diagnostics` (`/diag`), `/audio`, `/briefing`
- **macOS & Media**: `/clip`, `/open`, `/volume`, `/timer`, `/music`
- **Files & Code**: `/read`, `/ls`, `/write`, `/mv`, `/chmod`, `/mkdir`, `/debug`, `/findcode`, `/git`
- **Web & Search**: `/web` (`/search`), `/fetch` (SSRF-protected + prompt-injection scanned)
- **Memory & Notes**: `/note`, `/notes`, `/delnote`, `/remember`, `/recall`
- **Vision & Biometrics**: `/screen`, `/motion`, `/face`, `/objects`

### Vorssaint Productivity & macOS Control Suite (19)
- `/cliphist` — Local clipboard history (save, search, pin, paste, clear)
- `/snippet` — Text snippets with `{{date}}`, `{{time}}`, `{{clipboard}}`
- `/cleanurl` — Strip tracking params (`utm_*`, `fbclid`, `gclid`, `si`)
- `/shelf` — Persistent staging shelf for files, text, and links
- `/scratch` — Multi-tab autosaved Markdown scratchpad
- `/convert` — Unit conversions (length, mass, temp, data, time)
- `/color` — HEX / RGB / HSL / SwiftUI Color converter
- `/mic`, `/output` — Audio input/output device inspection & control
- `/ports` — List listening ports or stop PIDs
- `/brew`, `/clean`, `/uninstall` — Homebrew, cache/Trash cleanup, app bundle footprint inspector (`--trash` is confirmation-gated)
- `/awake` — `caffeinate` keep-awake (cleaned up on shutdown/`atexit`)
- `/toggle`, `/quitapps` — Dark mode, desktop icons, lock, eject, quit GUI apps (`lock`, `trash`, `all-others` are confirmation-gated)
- `/alerts`, `/media`, `/agents` — Resource/battery alerts, `ffmpeg`/`sips` media helpers, local Claude/Codex/Cursor log inspector

### Governance, Automation & UI Pilot Tools (8)
- `/schedule` — Create, list, pause, resume, run, or remove persistent scheduled tasks
- `/skill` — List, inspect, run, or view quarantined `SKILL.md` skills (built-ins: `code-review`, `morning-briefing`, `incident-triage`, `research-synthesis`)
- `/workflow` — List, inspect, or run YAML/JSON workflows (`daily-check`) under `unattended=True`
- `/traces` — Search/inspect SQLite FTS5 execution traces & feedback scores
- `/audit` — Inspect redacted security `ActionAuditLog`
- `/confirm`, `/cancel` — Approve or abort pending confirmation gates (`120s` TTL; natural `"yes"`/`"no"` also accepted)
- `/pilot` — macOS AppleScript `System Events` UI automation (`open`, `click`, `type`, `press`, `scroll`, `wait`, `done`; blocks sensitive credential/banking apps, blocks secrets, supports `--dry-run`, confirmation-gated for live execution)

---

## 7. Safety Rules Summary

- **Hard-blocked commands**: `rm -rf /`, `mkfs`, `dd if=`, fork bombs never execute.
- **Confirmation-gated actions** (when `security.require_confirmation: true`): destructive `/shell` commands (`rm -r`, `sudo`, `shutdown`, `reboot`, `halt`, `killall`, `chmod 777`, `curl|sh`), `/uninstall ... --trash`, `/clean empty-trash`, `/quitapps all-others`, `/toggle lock|trash`, live `/pilot`, `/mv` overwrite, and `/write` overwrite without `--force`.
- **Unattended fail-closed**: `jarvis.daemon` and `/workflow` never prompt interactively and immediately block confirmation-gated operations.
