# J.A.R.V.I.S.

> **Just A Rather Very Intelligent System — Mark I**

A local AI assistant powered by [Ollama](https://ollama.ai), running entirely on your machine with no cloud dependencies.

---

## Quick Start

### 1. Prerequisites

- **Python 3.11+**
- **Ollama** installed and running (`ollama serve`)
- A model pulled locally (e.g., `ollama pull llama3.2`)

### 2. Install Dependencies

```bash
cd Assistant/jarvis
pip install -r requirements.txt
```

### 3. Run

**Option A: Terminal HUD**
```bash
cd Assistant
python -m jarvis
```

**Option B: Web Neural Interface (Browser UI)**
```bash
cd Assistant
python -m jarvis.web.app
# Open in browser: http://127.0.0.1:5000
```

---

## Features

| Feature | Description |
|---------|-------------|
| 🧠 **Local LLM** | Powered by Ollama — no API keys, no cloud, full privacy |
| 💬 **Streaming chat** | Token-by-token responses with animated spinner |
| 🧰 **Slash commands** | Built-in tools: `/shell`, `/calc`, `/sysinfo`, `/ls`, `/read` |
| 📝 **Notes** | Persistent note-taking: `/note`, `/notes`, `/delnote` |
| 🧠 **Long-term memory** | Remember facts: `/remember name = Tyler`, `/recall` |
| 🔊 **Voice output** | Optional macOS TTS via `say` command |
| ⚙️ **Configurable** | YAML config for model, persona, tools, and more |
| 🔄 **Model fallback** | Auto-switches to backup model if primary unavailable |
| 💾 **Session archiving** | Conversations saved to `~/.jarvis/memory/sessions/` |

---

## Commands

| Command | Description |
|---------|-------------|
| `/briefing` | Executive daily briefing: live weather, vitals, news, git, and notes |
| `/clip [text]` | Read or write directly to macOS clipboard (pbpaste / pbcopy) |
| `/open <app\|url>` | Launch macOS applications or open web URLs in default browser |
| `/volume [0-100]` | Query or set macOS master output volume |
| `/timer <dur> [lbl]`| Non-blocking background timer with HUD audio chime & vocal alert |
| `/git <subcmd>` | Git co-pilot: status, diff, log, branch, and commit drafting |
| `/fetch <url>` | Scrape, synthesize, and answer questions on web pages or documentation |
| `/web <query>`, `/search` | Live internet search via DuckDuckGo |
| `/music` | Apple Music control (play, pause, next, prev, vol, search) |
| `/screen [prompt]` | Capture and visually analyze the macOS display screen |
| `/motion` | Optical motion differencing & spatial activity telemetry |
| `/face [verify|enroll]` | Facial recognition and biometric enrollment for Tyler Celotta |
| `/objects [screen|cam]` | Tactical object recognition and workstation item cataloging |
| `/debug <file|code>` | Static syntax & AST debugging for Python, Bash, and project files |
| `/findcode <query>` | Search functions, classes, and code patterns across project files |
| `/write <path> <text>` | Create or write files of any extension (.py, .js, .json, .sh, etc.) |
| `/mv <src> <dst>` | Move or rename files and directories |
| `/chmod <mode> <path>` | Adjust file permissions (e.g. `+x`, `755`, `644`) |
| `/mkdir <path>` | Create new directories and folder hierarchies |
| `/read <file>` | Read a file's contents |
| `/ls [dir]` | List directory contents with file permissions and sizes |
| `/context` | View the global running context dossier |
| `/context reload` | Reload context.md from disk into active prompt |
| `/context add <txt>` | Append a new note/entry to context.md |
| `/diagnostics`, `/diag` | Run full subsystem telemetry diagnostics |
| `/help` | Show all available commands |
| `/shell <cmd>` | Execute a shell command |
| `/calc <expr>` | Evaluate a math expression |
| `/sysinfo` | Display system hardware, OS, and battery data |
| `/time` | Show current date and time |
| `/note <text> [#tags]` | Save a note with optional tags |
| `/notes [query]` | List or search notes |
| `/delnote <id>` | Delete a note by ID |
| `/remember k = v` | Store a fact |
| `/recall [key]` | Recall a fact or list all |
| `/audio` | List all custom voice clips, sound effects & folders |
| `/audio play <name>` | Play a sound effect or custom audio clip |
| `/audio dir` | Display audio directory path to drop files |
| `/voice on/off/test` | Toggle voice or transmit vocal test |
| `/clear` | Clear conversation history |
| `/exit` | Shut down J.A.R.V.I.S. |

---

## CLI Options

```
python -m jarvis [options]

  --config, -c PATH    Custom settings.yaml path
  --model,  -m NAME    Override Ollama model
  --voice,  -v         Enable text-to-speech
  --no-stream          Disable streaming output
  --no-greeting        Skip startup greeting
  --diagnostics, -d    Run full subsystem diagnostics scan and exit
```

---

## Configuration

Edit `jarvis/config/settings.yaml` to customize:

- **Model**: name, fallback, temperature, context window
- **Persona**: name, system prompt, how Jarvis addresses you
- **Context Dossier**: `jarvis/config/context.md` holds global facts about you (e.g. Tyler Celotta, not Stark)
- **Memory**: storage location, context window size
- **Tools**: enable/disable tool categories
- **Voice**: TTS engine, voice, speech rate
- **UI**: colors, streaming, greeting

---

## Architecture

```
jarvis/
├── __init__.py          # Package metadata
├── __main__.py          # Terminal UI & entry point
├── requirements.txt     # Dependencies
├── config/
│   ├── settings.yaml    # Configuration
│   └── context.md       # Running context dossier (Tyler Celotta profile)
├── core/
│   ├── config.py        # YAML config loader
│   ├── engine.py        # Central orchestrator
│   └── ollama_client.py # Ollama HTTP client
├── memory/
│   └── store.py         # Short-term & long-term memory
├── tools/
│   ├── base.py          # Tool framework & registry
│   ├── system_tools.py  # Shell, sysinfo, calc, time, context
│   ├── note_tools.py    # Notes & facts
│   └── file_tools.py    # File reading & listing
├── web/
│   ├── app.py           # Flask web server
│   ├── templates/       # index.html HUD interface
│   └── static/          # CSS HUD styles & JS client
└── voice/
    └── tts.py           # Text-to-speech (optional)
```

---

## License

Personal project — built for learning and experimentation.

