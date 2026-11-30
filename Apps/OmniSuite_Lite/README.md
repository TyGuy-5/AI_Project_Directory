# OmniSuite Lite ⚡
### Ultra-Lightweight Web Alternatives to Microsoft Office & Adobe Creative Cloud

**OmniSuite Lite** is a high-performance, zero-bloat browser-native suite combining the essential workflows of Microsoft Office and Adobe Creative Cloud into a single client-side application.

---

## 📦 What's Included

### 1. LiteOffice Suite (Microsoft 365 Alternatives)
| Application | Equivalent | Key Features |
| :--- | :--- | :--- |
| **LiteDoc** | **Microsoft Word** | Rich WYSIWYG text formatting, typography styles (H1-H3), data tables, image insertion, find & replace, real-time word/character count, reading time calculator, export to PDF, Markdown (`.md`), and HTML. **Full LaTeX Equation Support** with interactive equation modal, live KaTeX rendering, formula presets, and click-to-edit equations. |
| **LiteSheet** | **Microsoft Excel** | Virtualized spreadsheet grid, safe formula calculation engine (`SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `IF`, arithmetic math), cell formatting (Currency `$`, Percent `%`, Decimals, Fill & Text Colors), multi-sheets, interactive data charting (Bar & Line charts), and CSV Import/Export. **Direct cell typing without double-clicking**, arrow key & tab navigation, and **click-to-reference cells in formula mode** with colored dashed highlights. |
| **LiteSlides** | **Apple Keynote & PowerPoint** | **Apple Keynote Studio**: 16:9 / 4:3 canvas, filmstrip slide sorter with master layouts (Title, 3 Feature Cards, Big Metric KPI, Quote), drag & resize elements with 8-point handles, **3-Tab Inspector (Format, Animate, Document)** with Keynote color palettes and cinematic transitions (Magic Move, Cube 3D, Dissolve, Wipe, Push, Flip). **Apple Keynote Dual Presenter Mode** with live clock, stopwatch, speaker notes, illuminated red laser pointer, live drawing annotation pen, and blackout screen (`B`). **Comprehensive 14+ Multi-Format Exporter**: Standalone Interactive HTML (`.html`), Keynote (`.keynote.json`), PowerPoint (`.pptx.json`), Printable Handout/PDF (`.pdf`), High-Res PNG (`.png`), JPEG (`.jpg`), WebP (`.webp`), Vector SVG (`.svg`), Marp Markdown (`.md`), Plain Text Transcript (`.txt`), CSV Metadata (`.csv`), Rich Text (`.rtf`), LaTeX Beamer (`.tex`), and Native Deck (`.lslide`). |
| **LiteNotes** | **Microsoft OneNote** | Multi-section notebook organization, quick search, interactive task checklists, markdown code blocks, note pinning, timestamped scratchpads, and **inline/block LaTeX math (`$$...$$` & `$..$`) with KaTeX live preview mode**. |

---

### 2. LiteCreative Studio (Adobe Creative Cloud Alternatives)
| Application | Equivalent | Key Features |
| :--- | :--- | :--- |
| **LitePhoto** | **Adobe Photoshop** | True multi-layer raster canvas engine (Add, Duplicate, Opacity, Blend Modes: Multiply, Screen, Overlay, etc.), tools (Brush with size/opacity/hardness, Eraser, Paint Bucket, Eyedropper, Text stamp, Geometric Shapes), **dual foreground & background swatches with swap (`X`) and reset (`D`)**, **action history & undo stack**, image adjustments & filters (Brightness, Contrast, Saturation, Blur, Grayscale, Invert, Sepia), image import, and high-res PNG export. |
| **LiteVector** | **Adobe Illustrator** | SVG vector artboard, geometric shape tools (Rectangle, Ellipse, Star, Polygon), vector typography, **interactive dragging of shapes**, **alignment tools (Left, Center, Right, Middle)**, **clean SVG code viewer/exporter**, stroke & fill styling, and element depth hierarchy. |
| **LiteCut** | **Adobe Premiere Pro** | Multi-track timeline (Video, 48kHz Audio, Lower Thirds), real-time animated preview canvas with **24fps timecode HUD**, **simulated audio waveform track**, clip splitting (`Split` at playhead), trimming, Lumetri color grading LUTs (Warm, Cinematic, Noir, Vibrant), title & lower thirds overlays, and transport controls. |
| **LitePDF** | **Adobe Acrobat** | PDF and legal agreement viewer, highlight markers, status approval stamps (`APPROVED`, `CONFIDENTIAL`), **digital signature certification pad**, 90° page rotation, and high-res print/export to PDF. |
| **LiteAudio** | **Adobe Audition** | Real-time audio waveform visualizer & oscilloscope (Web Audio API), live microphone recording, master gain control, pitch rate adjustment, and WebM/WAV audio export. |

---

## 📊 LiteSheet: Direct Typing & Formula Referencing
- **Instant Direct Typing**: Click any cell and start typing numbers, letters, or formulas directly—no double-clicking required.
- **Keyboard Navigation**:
  - `Arrow Keys`: Navigate smoothly between cells.
  - `Enter` / `Shift + Enter`: Commit value and navigate down / up.
  - `Tab` / `Shift + Tab`: Commit value and navigate right / left.
  - `Delete` / `Backspace`: Clear cell content.
  - `Escape`: Cancel editing.
- **Click-to-Reference in Formula Mode**:
  - When typing a formula starting with `=` (e.g. `=SUM(` or `=B4+`), simply **click any other cell** (e.g. `C4`) to automatically insert its cell coordinate reference!
  - Referenced cells glow with an active **blue dashed border**, mirroring Excel & Google Sheets.

---

## 🍏 LiteSlides: Apple Keynote Architecture & Multi-Format Exporter

### 1. Iconic Apple Keynote UI/UX
- **Top Command Toolbar**: Master slide layout adder (Title, 3 Feature Cards, Big Metric KPI, Keynote Quote, Blank), Quick Insert Bar (Typography, Shapes, Pill Badges, Glass Cards, Images), Play presenter button, 14+ Export engine, and Keynote's signature 3-Tab Inspector switcher.
- **Left Slide Navigator Filmstrip**: Drag/reorder slides, thumbnail previews, duplicate (`⌘D`), delete, and transition badges.
- **Center Canvas Stage**: 16:9 Widescreen & 4:3 Standard canvas with zoom controls (75%, 100%), smooth click-and-drag element repositioning with boundaries, and 8-point corner resize handles.
- **Keynote 3-Tab Inspector**:
  - **Format Tab**: Contextual styling for typography (SF Pro, Editorial Serif, Monospace, weights, alignment, colors), shapes/cards (fills, borders, corner radii, shadow, opacity), or 9 Apple Keynote signature theme palettes (including **No Fill (Transparent)** with checkerboard canvas preview, Cupertino Dark, Apple Minimal, Editorial Warm, Aurora Violet, Emerald Tech, Sunset Rose, Deep Space, Swiss Pure) with one-click "Apply to All Slides".
  - **Animate Tab**: Cinematic transitions (Magic Move, Cube 3D, Dissolve, Wipe Right, Push Up, Flip 3D, Iris Zoom) with duration slider and live preview button.
  - **Document Tab**: Deck title, presenter name, aspect ratio toggle (16:9 / 4:3), and presentation statistics (slide count, word count, estimated speaking duration).
- **Apple Keynote Dual Presenter Display**:
  - **Live Digital Clock** with real-world time & seconds.
  - **Stopwatch Timer** with Start, Pause, and Reset controls.
  - **Dual Stage View**: Large high-res current slide alongside **Next Slide Preview** (`NEXT: [Title]`) and resizable **Speaker Notes** drawer (`A-` / `A+`).
  - **Illuminated Red Laser Pointer** with trailing laser glow tracking presenter's mouse.
  - **Live Drawing Annotation Pen** with customizable ink and eraser.
  - **Audience Blackout Mode** (`B` key) to focus audience attention on the presenter.

### 2. Comprehensive 14+ Presentation Export Engine
1. **Interactive Standalone HTML (`.html`)**: Fully self-contained single-file presentation deck with embedded CSS, Keynote transitions, keyboard controls (`Arrow Keys`, `Space`, `L` for laser, `N` for notes, `F` for fullscreen), responsive scaling, and zero dependencies.
2. **Apple Keynote Interchange (`.keynote.json` / `.key`)**: Apple Keynote interchange structure with layer hierarchies, master layouts, geometry, and transitions.
3. **Microsoft PowerPoint Interchange (`.pptx.json`)**: OpenXML presentation deck schema with shapes, text runs, and notes masters.
4. **Printable Handouts & PDF (`.pdf`)**: Formatted multi-page print document with full slides and lined presenter speaker notes boxes.
5. **High-Resolution Slide Image (`.png`)**: 1920×1080 raster rendering of the active slide, with **full transparent alpha channel support** for video lower thirds and graphic overlays.
6. **Compressed JPEG Image (`.jpg`)**: 95% quality compressed JPEG image for sharing.
7. **Modern WebP Image (`.webp`)**: Byte-efficient modern image with optional **alpha-channel transparency**.
8. **Scalable Vector Graphics (`.svg`)**: Clean, scalable XML vector artboard with optional **transparent background** (omits background rect) editable in Illustrator or Figma.
9. **Marp / Remark Markdown Slides (`.md`)**: Marp markdown format with frontmatter, delimiters, and presenter notes.
10. **Plain Text Transcript & Outline (`.txt`)**: Hierarchical outline of headlines, bullet points, and speaker notes.
11. **CSV Metadata & Word Counts (`.csv`)**: Tabular index of slides, word counts, and speaker notes.
12. **Rich Text Format Document (`.rtf`)**: Formatted RTF document readable in Microsoft Word and Apple Pages.
13. **LaTeX Beamer Academic Deck (`.tex`)**: Beamer presentation source with frames, Madrid themes, and academic blocks.
14. **Native OmniSuite Project Deck (`.lslide`)**: Full native JSON project archive for backup and re-editing.

---

## 🚀 Quick Start

### 1. Launch the Application
Run:
```bash
npm run dev
```
Or execute:
```bash
./start.sh
```
Or double-click:
```
Launch_OmniSuite.command
```
Then open your browser at `http://localhost:3000`.

### 2. Build Production Assets
```bash
npm run build
```
Creates an optimized standalone static bundle in `./dist`.
