# J.A.R.V.I.S. Assistant Workspace

Complete file structure and architecture breakdown for **Tyler Celotta's** J.A.R.V.I.S. ecosystem across **macOS (CLI + Web HUD)** and **iOS (Offline iPhone 15 Pro, iOS 18.6)**.

---

## Top-Level Directory Layout

```text
Assistant/
├── README.md                  # This workspace architecture & file breakdown
├── J.A.R.V.I.S..pdf           # Reference material
├── MarvelWiki_JARVIS.rtf      # Persona & character reference
├── Mediumarticle.pdf          # Technical reference material
├── differences.txt            # Persona & notes reference
├── MCU scripts/               # Dialogue cadence reference corpus
├── jarvis/                    # macOS Terminal CLI & Web HUD Assistant (Python + Ollama)
└── jarvis-ios/                # Offline iPhone 15 Pro / iOS 18.6 App (SwiftUI Xcode Project)
```

---

## 1. macOS Edition — `jarvis/`

Powered by local **Ollama** models (`llama3.2`, `qwen3-vl:8b`, `deepseek-r1:8b`), native macOS automation (`osascript`, `screencapture`, `say`, `afplay`), and a Flask Stark HUD web interface.

```text
jarvis/
├── __init__.py                # Package metadata
├── __main__.py                # Terminal CLI entrypoint & interactive REPL (--diagnostics)
├── requirements.txt           # Python dependencies (httpx, pyyaml, flask, ddgs)
├── README.md                  # macOS CLI & Web HUD usage guide
│
├── config/                    # Configuration & persistent user grounding
│   ├── __init__.py
│   ├── settings.yaml          # Model, persona, tools, voice, and UI toggles
│   └── context.md             # Running context dossier (Tyler Celotta identity grounding)
│
├── core/                      # Brain, LLM client, diagnostics & autonomous routing
│   ├── __init__.py
│   ├── config.py              # YAML settings loader
│   ├── diagnostics.py         # 7-subsystem diagnostic telemetry scanner
│   ├── dispatcher.py          # Natural-language intent matcher & auto-tool dispatcher
│   ├── engine.py              # Central JarvisEngine orchestrator
│   └── ollama_client.py       # HTTP streaming & chat client for local Ollama
│
├── memory/                    # Conversation & persistent memory
│   ├── __init__.py
│   └── store.py               # Rolling ConversationMemory & JSON LongTermMemory
│
├── tools/                     # 33 modular subsystems registered in JarvisEngine
│   ├── __init__.py
│   ├── base.py                # Tool base class, ToolResult & ToolRegistry
│   ├── briefing_tools.py      # /briefing executive weather, news, vitals & git summary
│   ├── code_tools.py          # /debug AST/syntax validator & /findcode symbol search
│   ├── fetch_tools.py         # /fetch web page scraper & HTML text extractor
│   ├── file_tools.py          # /read, /ls, /write, /mv, /chmod, /mkdir
│   ├── git_tools.py           # /git status, diff, log, branch, commit helper
│   ├── macos_tools.py         # /clip, /open, /volume, /timer (notifications + audio alerts)
│   ├── music_tools.py         # /music Apple Music AppleScript controller
│   ├── note_tools.py          # /note, /notes, /delnote, /remember, /recall
│   ├── system_tools.py        # /shell, /sysinfo, /time, /calc, /context, /diagnostics, /audio
│   ├── vision_tools.py        # /screen, /motion, /face, /objects
│   └── web_tools.py           # /web DuckDuckGo search integration
│
├── vision/                    # Multimodal visual perception & biometrics
│   ├── __init__.py
│   ├── analyzer.py            # qwen3-vl:8b object recognition & scene QA
│   ├── capture_cam.swift      # Native AVFoundation macOS camera snapshot helper
│   ├── face_id.py             # Biometric face enrollment & verification engine
│   ├── motion.py              # NumPy/Pillow optical frame-differencing tracker
│   ├── screen.py              # Silent macOS screencapture & downsampler
│   ├── snapshots/             # Cached visual capture workspace
│   └── faces/
│       └── tyler/
│           └── profile.json   # Operator ALPHA-1 biometric profile metadata
│
├── voice/                     # Vocal synthesis & HUD audio clips
│   ├── __init__.py
│   ├── tts.py                 # macOS `say` (Daniel en-GB) & pyttsx3 wrappers
│   ├── audio_manager.py       # afplay playback & synthesized WAV HUD effects
│   └── audio/
│       ├── README.md          # Audio folder drop-in instructions
│       ├── clips/             # Custom startup/shutdown voice clips
│       ├── effects/           # boot.wav, notify.wav, pulse.wav
│       ├── generated/         # Exported TTS clips
│       └── reference/         # Voice reference samples
│
├── web/                       # Stark HUD Browser Interface (Flask + SSE)
│   ├── app.py                 # Flask server, SSE chat stream & /api/vision/* routes
│   ├── templates/
│   │   └── index.html         # Stark HUD layout, Arc Reactor & Tactical Sensor Matrix
│   └── static/
│       ├── css/style.css      # Dark obsidian HUD theme, reticles & animations
│       └── js/app.js          # SSE streaming, live webcam motion/face canvas & hands-free voice
│
└── tests/
    └── test_suite.py          # Automated verification suite across all 33 tools & dispatcher
```

---

## 2. iOS Offline Edition — `jarvis-ios/`

**100% offline** native SwiftUI Xcode project targeting **iPhone 15 Pro (iOS 18.6, `arm64`)** using Apple on-device frameworks (`SwiftUI`, `NaturalLanguage`, `Vision`, `AVFoundation`, `Speech`, `CoreMotion`, `LocalAuthentication`).

```text
jarvis-ios/
├── README.md                                  # Offline capabilities & Xcode deployment guide
├── JARVIS.xcodeproj/
│   ├── project.pbxproj                        # Xcode project (iOS 18.6 deployment target)
│   └── xcshareddata/xcschemes/JARVIS.xcscheme # Shared build & launch scheme
│
└── JARVIS/
    ├── App/
    │   └── JARVISApp.swift                    # @main SwiftUI entrypoint (dark HUD mode)
    │
    ├── Core/
    │   ├── Models.swift                       # ChatMessage, NoteItem, DiagnosticEntry, VisionDetection
    │   ├── ContextStore.swift                 # Documents/JARVIS/context.md persistence
    │   ├── MemoryStore.swift                  # JSON archive + NLEmbedding semantic search
    │   ├── DirectiveDispatcher.swift          # Offline regex + NLEmbedding intent routing
    │   ├── OfflineBrain.swift                 # Persona synthesizer & NaturalLanguage tone/topic brain
    │   └── JarvisEngine.swift                 # Central @Observable orchestrator & haptics
    │
    ├── Tools/
    │   ├── JarvisTool.swift                   # Tool protocol, ToolResult & ToolRegistry
    │   ├── SystemTools.swift                  # /time, /sysinfo, /diag, /briefing, /calc, /context, /clip, /timer
    │   ├── FileAndCodeTools.swift             # /write, /read, /ls, /mv, /mkdir & /debug static validator
    │   ├── NoteTools.swift                    # /note, /notes, /delnote, /remember, /recall
    │   └── SensorTools.swift                  # /motion (CoreMotion), /face (Face ID), /objects, /ocr
    │
    ├── Vision/
    │   ├── TacticalVisionManager.swift        # Live AVCaptureSession motion delta, Vision face, object & OCR
    │   └── CameraPreviewView.swift            # UIViewRepresentable AVCaptureVideoPreviewLayer
    │
    ├── Voice/
    │   ├── AudioFXService.swift               # In-memory AVAudioEngine HUD tone synthesizer
    │   └── VoiceService.swift                 # On-device SFSpeechRecognizer & en-GB AVSpeechSynthesizer
    │
    ├── Views/
    │   ├── HUDTheme.swift                     # Stark obsidian, cyan & emerald color tokens
    │   ├── ArcReactorView.swift               # 60fps TimelineView animated reactor core
    │   ├── TacticalSensorView.swift           # Live camera HUD, motion brackets & face reticles
    │   ├── ContextDossierView.swift           # Offline dossier, notes & facts editor
    │   └── ContentView.swift                  # Main iPhone 15 Pro HUD terminal & voice bar
    │
    └── Resources/
        ├── Info.plist                         # Camera, Mic, Speech, Face ID, Motion & Files-app keys
        ├── context.md                         # Bundled default Tyler Celotta dossier
        └── Assets.xcassets/
            ├── Contents.json
            ├── AccentColor.colorset/Contents.json
            ├── AppIcon.appiconset/Contents.json
            └── LaunchBackground.colorset/Contents.json
```

---

## Quick Launch

- **macOS Terminal CLI:** `cd jarvis && PYTHONPATH=.. python3 -m jarvis`
- **macOS Web HUD:** `cd jarvis && PYTHONPATH=.. python3 -m jarvis.web.app`
- **iOS 18.6 Xcode App:** `open jarvis-ios/JARVIS.xcodeproj` (select your Team under Signing & Capabilities and press **⌘R** on iPhone 15 Pro)
