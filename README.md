# AI_Project_Directory

Central workspace for **Tyler Celotta's** AI, software engineering, web, and mobile projects.

---

## Directory Structure

```text
AI_Project_Directory/
├── README.md                       # Root workspace index (this file)
├── Apps/                           # OmniSuite web/Node apps, GameSim, Maps, Sensor_app
├── Apps/Assistant/                 # J.A.R.V.I.S. AI Assistant ecosystem (Mac + iOS)
│   ├── README.md                   # Assistant ecosystem overview
│   ├── jarvis/                     # Local Python CLI & Flask Web HUD (Ollama-powered)
│   ├── jarvis-ios/                 # Offline iOS 18.6 Xcode project (iPhone 15 Pro)
│   ├── MCU scripts/                # Persona reference scripts
│   ├── J.A.R.V.I.S..pdf            # Reference material
│   ├── MarvelWiki_JARVIS.rtf      # Persona reference notes
│   ├── Mediumarticle.pdf           # Reference material
│   └── differences.txt             # Persona & design notes
├── C++ textbook directory/         # LaTeX/Python C++ textbook source, scripts & compiled PDFs
├── Local Media Viewer/             # TypeScript/Vite local photo & media catalog viewer
├── Personal website/               # Static HTML/CSS/JS personal site
├── Recipies/                       # Static HTML/JS recipe manager & unit converter
└── TyGuy-5.github.io/              # Quarto-based GitHub Pages site (blog, photography, portfolio)
```

---

## Project Breakdown

| Folder | Stack | Purpose | Entry / Docs |
| :--- | :--- | :--- | :--- |
| **`Apps/`** | Vite, React/JS, Tailwind | OmniSuite dashboard, `GameSim`, `Maps`, `OfflineMapProject`, `Sensor_app` | `Apps/README.md`, `Apps/Launch_OmniSuite.command` |
| **`Apps/Assistant/jarvis/`** | Python 3.14, Flask, Ollama | Local AI assistant with CLI, Stark Web HUD, 33 tools, vision & voice | `Apps/Assistant/jarvis/README.md` |
| **`Apps/Assistant/jarvis-ios/`** | SwiftUI, Xcode (iOS 18.6) | 100% offline iPhone 15 Pro app (Vision, Face ID, on-device Speech/TTS) | `Apps/Assistant/jarvis-ios/README.md` |
| **`C++ textbook directory/`** | LaTeX, Python, Markdown | Textbook authoring, page rendering (`render_page.py`), `Cpp_Textbook_Final.pdf` | `C++ textbook directory/document.md` |
| **`Local Media Viewer/`** | TypeScript, Vite, Tailwind | Local media & photo catalog browser (`lacie_photo_catalog.json`) | `Local Media Viewer/README.md` |
| **`Personal website/`** | HTML, CSS, JavaScript | Personal web page | `Personal website/index.html` |
| **`Recipies/`** | HTML, JS, JSON | Recipe collection, editor, and kitchen conversions | `Recipies/index.html` |
| **`TyGuy-5.github.io/`** | Quarto (`.qmd`, SCSS) | GitHub Pages site (`docs/` build output) | `TyGuy-5.github.io/_quarto.yml` |

## Packing apps with Repomix

Each independently buildable app has its config in `repomix/configs/`. From the
repository root, use the central helper to pack one app or all apps; Repomix runs
through `npx` and needs Node.js/npm:

```bash
./repomix/pack-apps.sh --list
./repomix/pack-apps.sh jarvis
./repomix/pack-apps.sh --all
```

The generated `repomix-output.xml` is written inside each app directory and
ignored by Git. App identifiers are `app-library`, `jarvis`, `jarvis-ios`,
`gamesim`, `offline-maps`, `omnisuite`, `rocket-sim`, `sensor-hub`,
`cookbook`, `local-media-viewer`, `personal-website`, `recipies`, and
`portfolio`. Configurations keep Repomix's security checks enabled and exclude
build products and app-specific private or bulky data where appropriate.
