# VESPER — Cinema & Sovereign Media Archive
*Version 3.4.0 • Sovereign Edition*

**VESPER** is a local media player and archive system designed for films, serialized television, classic literature, medium-format photography, and lossless acoustic masters. 

Engineered with spatial materials, frosted smoked glass, and human-centric ergonomics inspired by Apple design principles and the immersive billboard hub layout of Disney+.

---

## Key Architectural Highlights

### 1. Spatial Experience & Disney+ Hub Architecture
- **Cinematic Billboard Carousel**: Full-bleed widescreen backdrops with automatic trailer preview playback, dynamic gradient masks, and technical specification pills (`4K Ultra HD`, `Dolby Atmos`, `IMAX Enhanced`, `Dolby Vision`).
- **Signature 3D Brand Hubs**:
  - **CINEMA**: Feature films, 4K HDR masters, and archival restorations.
  - **TELEVISION**: Serialized multi-part chronicles and docuseries.
  - **THE LIBRARY**: Curated typography editions of literature and philosophy.
  - **EXHIBITION**: RAW photographic plates with full optical EXIF parameters.
  - **ACOUSTICS**: Lossless FLAC 96kHz/24-bit recordings and vinyl studio transfers.
- **Interactive Hub Physics**: Mouse-tracked 3D tilt, specular glare sweep, and ambient background video loops on card hover.
- **Horizontal Trays & tvOS Elevation**: Smooth horizontal scrolling rails with card pop-out scale (`1.06x`), quick play triggers, and continue-watching progress tracking.

### 2. High-Utility Playback Engines

#### Cinema & Series Player
- **Dynamic Bias Lighting (Ambilight)**: An offscreen canvas samples video scene colors in real time and casts an ambient halo behind the screen matching the scene palette.
- **Apple Cinema Controls**:
  - Smooth scrub bar with millisecond precision
  - Aspect ratio switcher: `16:9 Widescreen`, `2.39:1 CinemaScope`, `1.90:1 IMAX`
  - Playback speed stepping: `0.75x`, `1.0x`, `1.25x`, `1.5x`, `2.0x`
  - Picture-in-Picture mode (`video.requestPictureInPicture()`)
  - Subtitle switcher & Chapter index drawer with instant seek
  - Fullscreen theatre mode

#### Apple Books Style Literature Reader
- **Typography & Lighting Modes**:
  - *Midnight OLED* (true `#000000` pitch black)
  - *Smoked Obsidian* (`#0E1017` dark slate)
  - *Warm Paper Sepia* (`#FBF0D9` tactile warm paper with espresso ink)
  - *Alabaster Day* (`#F9FAFB` crisp white)
- **Typeface Engine**: New York Editorial Serif, SF Pro Sans, Menlo Technical Mono.
- **Reading Modes**: Dual-page book spread or single-column vertical scroll.
- **Bookmarking & Progress Tracking**: Persistent chapter index and read progress sync.

#### Fine Art Photography Exhibition Lightbox
- **Optical Record HUD**: Live camera body (Hasselblad, Leica, Sony α1), aperture ($f/1.4$ to $f/8$), shutter speed, ISO, focal length, color space (DCI-P3 / Hasselblad HNCS), and location tags.
- **Ken Burns Slideshow Tour**: Automated slow pan-and-zoom mode with smooth transitions.
- **Zoom & Pan**: Stepper from 100% to 300% zoom.
- **Filmstrip Navigator**: Thumbnail carousel along bottom edge.

#### Lossless Acoustic Player
- **Real-Time Frequency Visualizer**: Web Audio API canvas visualizer analyzing audio playback.
- **Vinyl Turntable Mode**: Rotating vinyl record graphic with spinning label and tonearm posture.
- **Synchronized Liner Notes & Lyrics**: Scrollable lyrics and studio production notes.

### 3. Sovereign Local Storage Integration
- **Direct Folder Access**: Supports the native HTML5 File System Access API (`window.showDirectoryPicker`) to attach any local directory or external SSD drive directly.
- **Instant Video Thumbnail Generation**: Automatically seeks local video files in an offscreen canvas to capture a poster frame and cache it locally.
- **Client-Side Persistence**: Saves indexed media into browser `IndexedDB`, allowing media, favorites, watch progress, and custom folders to persist across launches.
- **Drag & Drop**: Drag files or folders directly into the application window.

### 4. Audio Haptics Engine
- Synthesizes subtle UI physical feedback using pure Web Audio API oscillators:
  - Soft mechanical click on card hover
  - Apple-style tap on button activation
  - Sub-bass cinematic pulse when launching films
  - Two-tone sine chime when adding to favorites or bookmarking

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘ + K` or `Ctrl + K` | Spotlight Search across all media types |
| `Space` or `K` | Play / Pause video or audio |
| `Left Arrow` or `J` | Skip backward 10 seconds |
| `Right Arrow` or `L` | Skip forward 10 seconds |
| `F` | Toggle Fullscreen |
| `M` | Toggle Mute |
| `I` | Toggle Photo EXIF HUD drawer |
| `Esc` | Close player or modal |

---

## Getting Started

### Prerequisites
- Node.js 18+ (tested on Node 25)
- npm 9+

### Run Locally
```bash
# 1. Install dependencies (if not already installed)
npm install

# 2. Launch the local development server
npm run dev

# 3. Build for production distribution
npm run build
```

Open [http://localhost:5173](http://localhost:5173) in your browser (Safari, Chrome, Edge, Arc, Brave).

---
*VESPER Media Systems • Cupertino & Zurich • Personal Sovereign Archive*
