# Google Maps (Web) — Comprehensive UI/UX, Interaction & Functional Architecture Specification
**Document Version:** 4.2.0-PROD  
**Classification:** Complete Reverse-Engineered Technical & Design System Specification  
**Target Viewport:** Desktop Web (Chrome, Safari, Firefox, Edge) with Responsive Tablet/Mobile Web Overviews  
**Authoritative Scope:** Comprehensive breakdown of every visual component, button anatomy, micro-interaction state, event trigger, canvas overlay, and functional subsystem.

---

## Executive Summary & Document Overview

Google Maps for Web represents one of the most sophisticated single-page web applications (SPA) in modern software engineering. It combines high-performance WebGL 3D vector tile rendering with an extensive, highly accessible DOM-based overlay UI following Google's Material Design 3 (Material You) paradigms adapted for dense spatial navigation.

This document serves as an exhaustive, 40-page equivalent technical specification reverse-engineering every element down to its sub-pixel geometry, CSS design tokens, state machine transitions, event listeners, URL parameter synchronization, and underlying DOM/Canvas behaviors.

---

## Table of Contents

1. [Chapter 1: Design System, Cartographic Canvas & Global Shell Architecture](#chapter-1-design-system-cartographic-canvas--global-shell-architecture)
   - 1.1 Web Application Shell & Layout System
   - 1.2 Design Tokens: Color Palette, Typography, Elevation & Motion
   - 1.3 Canvas Rendering Architecture (WebGL, Vector Tiles, 3D Meshes)
   - 1.4 State Serialization & URL Deep-Linking (`/@lat,lng,zoom,pitch,bearing/data=...`)
   - 1.5 Global Z-Index Matrix & Stacking Context
2. [Chapter 2: The Omni-Search Experience & Top-Left Command Bar](#chapter-2-the-omni-search-experience--top-left-command-bar)
   - 2.1 Omni-Box Container Geometry & Elevation
   - 2.2 Hamburger Menu Button (Drawer Trigger)
   - 2.3 Search Input Box & Real-Time Query Tokenizer
   - 2.4 Clear Button (X)
   - 2.5 Quick Directions Button (Blue Navigation Arrow)
   - 2.6 Voice Search Button & Speech Recognition Subsystem
   - 2.7 Search Submit Button (Magnifying Glass)
   - 2.8 Predictive Autocomplete & Suggestion Engine Dropdown
3. [Chapter 3: Category Discovery Carousel & Filter Chips](#chapter-3-category-discovery-carousel--filter-chips)
   - 3.1 Pill Bar Geometry & Horizontal Scroll Physics
   - 3.2 Scroll Navigation Chevrons (Prev / Next with Gradient Masks)
   - 3.3 Default Category Pills Breakdown (Restaurants, Hotels, Things to Do, etc.)
   - 3.4 Dynamic Secondary Filter Chips (Ratings, Hours, Price, Cuisine)
   - 3.5 "More" Categories Modal & Multi-Select Matrix
   - 3.6 Micro-Interactions, Ripple Effects & State Machines
4. [Chapter 4: Left Side Panel: Search Results & Browsing List](#chapter-4-left-side-panel-search-results--browsing-list)
   - 4.1 Side Panel Container Anatomy & Docking / Collapsing States
   - 4.2 Search Results Header & Filter Bar
   - 4.3 Result Item Card (POI List Component Anatomy)
   - 4.4 Hover Synchronization: List-to-Map Bidirectional Pin Highlighting
   - 4.5 Pagination Controls & Infinite Scroll Buffer Mechanics
5. [Chapter 5: Left Side Panel: Place Details (POI) Deep-Dive](#chapter-5-left-side-panel-place-details-poi-deep-dive)
   - 5.1 Hero Media Header, Cover Carousel & Lightbox
   - 5.2 Header Navigation Bar (Back Arrow, Close X, Share)
   - 5.3 Place Identity Block (H1, Stars, Category, Price, Claims)
   - 5.4 Primary Action Cluster:
     - 5.4.1 Directions Button
     - 5.4.2 Save / Bookmark Button & Custom List Modal
     - 5.4.3 Nearby Search Button
     - 5.4.4 Send to Phone Button & Dispatch Modals
     - 5.4.5 Share Button & Responsive Iframe Generator
   - 5.5 Section Tabs (Overview, Reviews, Photos, About)
   - 5.6 Overview Tab: Metadata Rows (Address, Hours, Website, Phone, Plus Code)
   - 5.7 Popular Times & Real-Time Busyness Histogram
   - 5.8 Reviews Tab: Summary, Sentiment Chips, Reviewer Cards & Sorting
   - 5.9 Photos Tab: Categorized Grids & Fullscreen Photosphere Viewer
   - 5.10 "About" Tab: Accessibility, Amenities, Offerings & Payment Matrix
   - 5.11 Related Entities: "People also search for" & Editorial Summaries
6. [Chapter 6: Directions & Multi-Modal Routing Engine](#chapter-6-directions--multi-modal-routing-engine)
   - 6.1 Mode Switcher Bar (Drive, Transit, Walk, Bike, Flight)
   - 6.2 Waypoint Input Management (Origin, Destination, Waypoint Addition, Reordering)
   - 6.3 Scheduling & Departure / Arrival Time Picker
   - 6.4 Route Options Modal (Tolls, Highways, Ferries, Units)
   - 6.5 Route Summary Cards & Fuel-Efficient Eco-Leaf Badging
   - 6.6 Step-by-Step Maneuver List & Turn-by-Turn Previews
   - 6.7 Action Toolbar: Send to Phone, Print & Share Route
7. [Chapter 7: Floating HUD Map Controls (Bottom-Right Cluster)](#chapter-7-floating-hud-map-controls-bottom-right-cluster)
   - 7.1 Zoom Control Cluster (+ / - Buttons)
   - 7.2 Pegman / Street View Interactive Controller
   - 7.3 Show Your Location (Current Location / Geolocation Target)
   - 7.4 3D Tilt & Compass Azimuth Orientation Control
   - 7.5 Scale Indicator & Footer Legal Links
8. [Chapter 8: Layers & Map Style Selector (Bottom-Left Widget)](#chapter-8-layers--map-style-selector-bottom-left-widget)
   - 8.1 Collapsed "Layers" Floating Badge & Hover Flyout
   - 8.2 Base Map Typologies (Default, Satellite, Terrain, Globe View)
   - 8.3 Thematic Overlays (Transit, Traffic, Biking, 3D Buildings, Street View, Wildfires, Air Quality)
   - 8.4 "More" Layers Configuration Modal & Settings
9. [Chapter 9: Main Navigation Drawer (Hamburger Menu)](#chapter-9-main-navigation-drawer-hamburger-menu)
   - 9.1 Drawer Container, Backdrop Dimmer & Slide Physics
   - 9.2 Drawer Header & Account Switcher
   - 9.3 Drawer Menu Items (Saved, Recents, Contributions, Location Sharing, Data, Print, Embed, Add Place, Edit Map, Settings)
10. [Chapter 10: Canvas Direct Manipulation & Right-Click Context Menu](#chapter-10-canvas-direct-manipulation--right-click-context-menu)
    - 10.1 Direct Canvas Gestures (Pan, Zoom, Inertia, Box-Zoom, Tilt/Rotate)
    - 10.2 Right-Click Context Menu Anatomy & Boundary Clamping
    - 10.3 Context Menu Actions: Coordinates, Directions, What's Here, Nearby, Add Place, Report
    - 10.4 Measure Distance Interactive Multi-Point Tool
11. [Chapter 11: Immersive Street View & 360 Experience](#chapter-11-immersive-street-view--360-experience)
    - 11.1 Photosphere Spherical Projection Engine
    - 11.2 Overhead Metadata Bar & Historical Time-Machine Slider
    - 11.3 Canvas Ground Chevron Navigation & Cursor Depth Sensor
    - 11.4 Split-Screen Map Viewport with Synchronized Pegman Field-of-View Cone
    - 11.5 Exit Street View Button & Transition Interpolation
12. [Chapter 12: Accessibility, Keyboard Navigation, Performance & Token Reference](#chapter-12-accessibility-keyboard-navigation-performance--token-reference)
    - 12.1 Keyboard Shortcuts & Focus Management Traps
    - 12.2 ARIA Semantics, Roles & Screen Reader Live Regions
    - 12.3 Responsive Breakpoints & Adaptive Layout Engine
    - 12.4 Performance Budget, Tile Caching & Network Telemetry
    - 12.5 Master Component & Button Quick Reference Table

---

# Chapter 1: Design System, Cartographic Canvas & Global Shell Architecture

### 1.1 Web Application Shell & Layout System

The Google Maps Web client is structured as a full-viewport, zero-margin, fixed-position layout where the root viewport (`100vw` by `100vh`) serves as the coordinate frame for two distinct rendering tiers:
1. **The Cartographic Canvas Tier (Bottom Layer):** A hardware-accelerated WebGL 2.0 / WebGPU context rendering raster/vector map tiles, ground textures, building extrusions, vector polyline routes, traffic vectors, and terrain elevation meshes.
2. **The Overlay HUD & DOM Control Tier (Top Layer):** A non-blocking, event-capturing HTML5/CSS3 layer housing floating search bars, side panels, action chips, HUD controls, modals, context menus, and tooltips.

```
+----------------------------------------------------------------------------------------------------+
|  [Hamburger] [  Omni-Box Search Bar: "Search Google Maps"       ] [Mic] [Search]                   |
|  [Restaurants] [Hotels] [Things to do] [Museums] [Transit] [Pharmacies] [ATMs] [ > ]              |
|                                                                                                    |
|  +---------------------------+                                                                     |
|  | LEFT SIDE PANEL           |                                                                     |
|  | (Search Results /         |                                                                     |
|  |  Place Details /          |                                                                     |
|  |  Directions Workflow)     |                         CARTOGRAPHIC CANVAS                         |
|  |                           |                     (WebGL 2.0 / Vector Tiles)                      |
|  | Width: 408px (fixed)      |                                                                     |
|  | Height: 100vh - header    |                                                                     |
|  | Overflow-Y: auto          |                                                                     |
|  | Box-Shadow: 0 2px 4px...  |                                                                     |
|  +---------------------------+                                                                     |
|                                                                                                    |
|                                                                             [Compass / 3D Reset]   |
|                                                                             [Show Your Location]   |
|  [LAYERS WIDGET]                                                            +------------------+   |
|  [ Thumbnail / ]                                                            | [+] Zoom In      |   |
|  [ "Layers"    ]                                                            | [—] Zoom Out     |   |
|                                                                             +------------------+   |
|                                                                             [ Pegman / St.View ]   |
|                                                                                                    |
|  Terms | Privacy | Send feedback | 500 ft ----------------------= [Scale Bar]                      |
+----------------------------------------------------------------------------------------------------+
```

#### Viewport Layout Math & Responsive CSS Matrix
- **Global Viewport Dimensions:** `width: 100vw; height: 100vh; overflow: hidden; position: fixed; margin: 0; padding: 0;`
- **Side Panel Footprint:** Fixed width `408px` (desktop standard `> 1200px`), collapsing to `360px` (`768px - 1199px`), and transforming into a full-width bottom sheet overlay on mobile/tablet viewports (`< 768px`).
- **Map Camera Center Offset:** When the left side panel is open, the cartographic camera's visual center point is mathematically translated along the X-axis:
  $$\text{Effective Center X} = \frac{\text{Viewport Width} - \text{SidePanel Width}}{2} + \text{SidePanel Width}$$
  This ensures the targeted Point of Interest (POI) pin is centered within the *unobscured* region of the viewport, rather than behind the floating drawer.

---

### 1.2 Design Tokens: Color Palette, Typography, Elevation & Motion

Google Maps adheres to Google Material Design 3 (Material You) with high-contrast cartographic adaptations.

#### Color Tokens (Hex / RGBA)
| Token Name | Value | Semantic Usage |
| :--- | :--- | :--- |
| `--gm3-sys-color-primary` | `#1a73e8` | Primary active states, Directions button background, active tab underlines, focused search ring. |
| `--gm3-sys-color-on-primary` | `#ffffff` | Text and icons rendered over primary blue backgrounds. |
| `--gm3-sys-color-primary-hover` | `#1557b0` | Hover state for filled primary blue buttons. |
| `--gm3-sys-color-surface` | `#ffffff` | Background for omni-search box, side panels, floating control clusters, cards. |
| `--gm3-sys-color-surface-variant` | `#f1f3f4` | Hover fill on icon buttons, chip default backgrounds, table alternating row tints. |
| `--gm3-sys-color-surface-hover` | `#e8eaed` | Active / pressed state for neutral buttons, selected list item highlights. |
| `--gm3-sys-color-outline` | `#dadce0` | Borders around category chips, card dividers, bottom borders on header panels. |
| `--gm3-sys-color-on-surface` | `#202124` | Primary typography (place titles, heading labels, search query text). |
| `--gm3-sys-color-on-surface-variant` | `#5f6368` | Secondary typography (categories, review counts, inactive tab labels, address strings). |
| `--gm3-traffic-green` | `#188038` | Clear traffic corridor, "Open" status badge, eco-friendly route indicator. |
| `--gm3-traffic-orange` | `#e37400` | Medium traffic delay, "Closes soon" warning status. |
| `--gm3-traffic-red` | `#d93025` | Heavy traffic delay, "Closed" status badge, reported road hazard. |
| `--gm3-traffic-dark-red` | `#a50e0e` | Standstill traffic / full road closure. |
| `--gm3-pegman-yellow` | `#fbbc04` | Street View Pegman body fill, Street View active state highlight. |
| `--gm3-transit-blue` | `#4285f4` | Transit route polyline, subway station icon badge. |

#### Typography Tokens
The application loads Google Sans (or Google Sans Text) for headlines, UI controls, and numeric scores, falling back to Roboto and sans-serif:
- **Display Heading (Place Title):** `font-family: 'Google Sans', 'Roboto', sans-serif; font-size: 22px; line-height: 28px; font-weight: 500; letter-spacing: 0px; color: #202124;`
- **Subheading / Section Title:** `font-family: 'Google Sans', 'Roboto', sans-serif; font-size: 16px; line-height: 24px; font-weight: 500; letter-spacing: 0.1px; color: #202124;`
- **Body Regular (Address, Reviews, Descriptions):** `font-family: 'Roboto', Arial, sans-serif; font-size: 14px; line-height: 20px; font-weight: 400; letter-spacing: 0.2px; color: #3c4043;`
- **Body Medium (Buttons, Tabs, Chips):** `font-family: 'Google Sans Text', 'Roboto', sans-serif; font-size: 14px; line-height: 20px; font-weight: 500; letter-spacing: 0.25px;`
- **Caption / Metadata (Timestamps, Distance, Coordinates):** `font-family: 'Roboto', Arial, sans-serif; font-size: 12px; line-height: 16px; font-weight: 400; letter-spacing: 0.3px; color: #70757a;`

#### Elevation & Box-Shadow System
Google Maps employs subtle layered elevation tokens to create optical hierarchy over the active canvas:
- **Elevation Level 1 (Resting Search Bar & Chips):**  
  `box-shadow: 0 1px 2px rgba(60,64,67, 0.3), 0 1px 3px 1px rgba(60,64,67, 0.15);`
- **Elevation Level 2 (Resting Control HUD / Zoom Cluster / Layers Button):**  
  `box-shadow: 0 1px 4px rgba(0,0,0, 0.3); border-radius: 8px;`
- **Elevation Level 3 (Hovered Cards / Active Dropdown Suggestion List):**  
  `box-shadow: 0 2px 6px rgba(60,64,67, 0.3), 0 4px 8px 3px rgba(60,64,67, 0.15);`
- **Elevation Level 4 (Right-Click Context Menu / Floating Info Tooltips):**  
  `box-shadow: 0 4px 8px rgba(0,0,0, 0.12), 0 8px 16px rgba(0,0,0, 0.24); border-radius: 8px;`
- **Elevation Level 5 (Modals / Share Dialog / Fullscreen Lightbox Panels):**  
  `box-shadow: 0 12px 24px 0 rgba(0,0,0, 0.28), 0 0 1px 0 rgba(0,0,0, 0.08);`

#### Motion & Easing Curves
All interactive transitions strictly follow Material Design easing curves:
- **Standard Motion:** `cubic-bezier(0.4, 0.0, 0.2, 1)` — used for panel sliding, pill scrolling, and zoom transitions. Duration: `250ms - 350ms`.
- **Deceleration Motion (Entering):** `cubic-bezier(0.0, 0.0, 0.2, 1)` — used for autocomplete dropdown appearance and modal reveals. Duration: `200ms`.
- **Acceleration Motion (Exiting):** `cubic-bezier(0.4, 0.0, 1, 1)` — used for collapsing drawers and closing context menus. Duration: `150ms`.

---

### 1.3 Canvas Rendering Architecture (WebGL, Vector Tiles, 3D Meshes)

The mapping canvas is instantiated inside a dedicated `<canvas>` element occupying `width: 100%; height: 100%;`. The client-side rendering pipeline executes the following stages:

```
[Server Tile Service] 
       │ (Vector PBF / WebP Raster / DEM Elevation)
       ▼
[Web Worker Decoders] ──► Parse geometry, label layout, road graph
       │
       ▼
[WebGL 2.0 Render Engine]
  ├── Pass 1: Landcover & Water polygons (Stencil buffer clipping)
  ├── Pass 2: Road network vectors & Traffic congestion polylines
  ├── Pass 3: 3D Building volumetric meshes (Extruded height data)
  ├── Pass 4: Dynamic label collision avoidance & icon billboard rendering
  └── Pass 5: Real-time shadow casting (based on solar azimuth and sun altitude)
```

- **Vector Tiles (Protobuf / PBF):** Encodes feature geometries (polygons for parks/water/buildings, linestrings for road networks, points for POIs).
- **Label Collision Engine:** Evaluates priority scores for POI labels, city names, and highway shields in real time at 60 FPS during camera pans and zooms, preventing visual overlap.
- **Continuous 3D Camera Model:** Supports 6 degrees of freedom:
  - Latitude ($\phi \in [-85.0511^{\circ}, 85.0511^{\circ}]$ Web Mercator projection limits)
  - Longitude ($\lambda \in [-180^{\circ}, 180^{\circ}]$)
  - Zoom Level ($z \in [0, 22]$, where each integer increment doubles the pixel-to-meter resolution)
  - Pitch / Tilt ($\theta \in [0^{\circ}, 67.5^{\circ}]$ isometric camera incline)
  - Azimuth / Bearing ($\psi \in [0^{\circ}, 360^{\circ}]$ rotation relative to True North)
  - Roll ($\gamma = 0^{\circ}$ locked)

---

### 1.4 State Serialization & URL Deep-Linking

Google Maps synchronizes client-side UI and camera state with the browser's `window.history` via `pushState` and `replaceState`. The URL structure represents a complete deterministic serialization of the user's view:

$$\text{Format: } \texttt{https://www.google.com/maps/@}\{\text{lat}\}\texttt{,}\{\text{lng}\}\texttt{,}\{\text{zoom}\}\text{z}\texttt{/data=}\{\text{protobuf\_token}\}$$

#### Parameter Breakdown
1. **Latitude & Longitude:** Expressed to 7 decimal places (precision down to $\approx 1.1\text{ cm}$): e.g., `@37.7749295,-122.4194155`.
2. **Zoom Level:** Appended with `z`, supporting fractional values: e.g., `15.4z`.
3. **Pitch & Bearing (when tilted or rotated):**
   - `@37.7749295,-122.4194155,16z,45t,32.4h`
   - `45t` = Tilt angle of $45^{\circ}$.
   - `32.4h` = Heading (azimuth) of $32.4^{\circ}$ East of North.
4. **Data Parameter (`/data=!4m...`):** A Base64/Hex-encoded serialized Protocol Buffer storing:
   - Selected place Feature ID (`ChIJ...`).
   - Active layer overlays (Traffic: `!1e1`, Transit: `!1e2`, Biking: `!1e3`, Satellite: `!1e3!2e1`).
   - Active routing mode, origin, destination, and intermediate waypoints.
   - Street View pano ID, pitch, heading, and field of view (`fov`).

---

### 1.5 Global Z-Index Matrix & Stacking Context

To prevent overlapping artifacts between floating toolbars, contextual popups, autocomplete trees, and interactive maps, Google Maps enforces a strict global stacking order:

| Z-Index Level | DOM Element Component | Functional Purpose |
| :--- | :--- | :--- |
| `z-index: 0` | `<canvas id="scene">` | WebGL Map & Imagery canvas |
| `z-index: 1` | Vector Polyline Overlays & Pins | Canvas SVG fallback markers & hit-boxes |
| `z-index: 2` | Bottom-Right Scale Bar & Copyright | Static footer attribution links |
| `z-index: 3` | Bottom-Right HUD Cluster (Zoom, Location, Pegman) | Floating primary map navigation tools |
| `z-index: 4` | Bottom-Left Layers Switcher Box | Collapsed layer toggle thumbnail |
| `z-index: 5` | Category Filter Chip Carousel Bar | Horizontal scrolling pill container |
| `z-index: 6` | Left Side Panel (Results / Place Details) | Main sliding POI content container |
| `z-index: 7` | Omni-Box Search Container | Top-left primary search input container |
| `z-index: 8` | Autocomplete & Suggestions Dropdown | Active search prediction list |
| `z-index: 9` | Right-Click Context Menu (`#context-menu`) | Spatial right-click canvas actions |
| `z-index: 10` | Main Navigation Drawer (Hamburger Menu) | Sliding left off-canvas menu drawer |
| `z-index: 11` | Modal Dialogs (Share, Embed, Image Lightbox) | Full-screen blocking dialogs with backdrop scrim |
| `z-index: 12` | System Toasts, SnackBar & Floating Tooltips | Non-blocking transient user feedback notices |

---

# Chapter 2: The Omni-Search Experience & Top-Left Command Bar

The Omni-Box is the primary navigational instrument of Google Maps. It floats in the upper-left quadrant of the screen, decoupled from the window boundary, designed to maintain persistent visibility while maximizing cartographic canvas real estate.

```
+---------------------------------------------------------------------------------------------------+
| [ = ] | Search Google Maps                                                 | [ ] | ( ) | [ Q ]    |
|  (A)  | (B)                                                                | (C) | (D) |  (E)     |
+---------------------------------------------------------------------------------------------------+
  (A) Hamburger Menu Button (Main drawer trigger)
  (B) Input Element (`<input type="text">` with autocomplete)
  (C) Clear Button ('X' icon — conditional on input text)
  (D) Voice Search Button (Microphone SVG)
  (E) Search Submission / Directions Button (Magnifying glass or Blue navigation arrow)
```

---

### 2.1 Omni-Box Container Geometry & Elevation

#### Visual Construction & CSS
- **Box Dimensions:** Width: `392px` (matching the interior width of the side panel); Height: `48px`.
- **Margin & Positioning:** `position: absolute; top: 8px; left: 8px; z-index: 7;`
- **Background Color:** `#ffffff` (`--gm3-sys-color-surface`).
- **Border Radius:** `8px` in default state. When the autocomplete dropdown expands, the bottom corners morph to `border-bottom-left-radius: 0px; border-bottom-right-radius: 0px;` to seamlessly fuse with the suggestion container.
- **Border:** `1px solid transparent` in default state; morphs to `1px solid #dadce0` in high-contrast modes.
- **Box Shadow:**
  - Resting: `0 2px 4px rgba(0,0,0,0.2), 0 -1px 0px rgba(0,0,0,0.02)`
  - Active / Typing / Focused: `0 4px 8px rgba(0,0,0,0.28)`
- **Display Flex Architecture:** `display: flex; align-items: center; justify-content: space-between; padding: 0 4px 0 12px;`

---

### 2.2 Hamburger Menu Button (Drawer Trigger)

#### Visual Appearance
- **Location:** Far-left child of the Omni-Box container.
- **Dimensions:** Width: `40px`; Height: `40px`; `border-radius: 50%` (circular hit-target).
- **Icon:** 3 horizontal parallel bars (SVG Hamburger icon), width: `18px`, height: `18px`, path fill: `#5f6368` (`--gm3-sys-color-on-surface-variant`).
- **ARIA Attributes:** `aria-label="Menu"`, `role="button"`, `aria-expanded="false"`, `aria-controls="settings-drawer"`.

#### Interactive States
1. **Default / Idle:** Transparent background (`background: rgba(0,0,0,0)`), icon color `#5f6368`.
2. **Hover:** `background-color: rgba(60,64,67, 0.08); transition: background-color 150ms cubic-bezier(0.4, 0, 0.2, 1);` Tooltip displays below after 500ms delay: "Menu".
3. **Active / Pressed (MouseDown):** `background-color: rgba(60,64,67, 0.16); transform: scale(0.96);` Ripple wave originates from click origin.
4. **Focus-Visible (Keyboard Tab Navigation):** `outline: 2px solid #1a73e8; outline-offset: 2px;`
5. **Action on Click:**
   - Emits custom event `toggle-main-menu`.
   - Slides open the 320px Main Navigation Drawer from the left boundary (`transform: translateX(0)` from `-100%`).
   - Injects a semi-transparent backdrop scrim (`rgba(0,0,0, 0.45)`) over the entire canvas and side panel.
   - Updates `aria-expanded="true"`.
   - Transfers keyboard focus to the first interactive item in the drawer ("Saved").

---

### 2.3 Search Input Box & Keystroke Processing Engine

#### Visual & DOM Characteristics
- **Element:** `<input type="text" autocomplete="off" spellcheck="false" role="combobox">`
- **Dimensions:** Flex-grow: `1`; Height: `24px`; Margin: `0 8px`; Border: `none`; Outline: `none`.
- **Typography:** `font-family: 'Google Sans Text', Roboto, sans-serif; font-size: 15px; font-weight: 400; color: #202124; line-height: 24px;`
- **Placeholder:** `"Search Google Maps"`, placeholder color: `#70757a`.
- **ARIA Properties:** `aria-autocomplete="list"`, `aria-expanded="false"`, `aria-haspopup="listbox"`, `aria-controls="search-suggestions"`.

#### Behavioral Mechanics
- **Debounced Keystroke Listener:** Listens for `input` events debounced at $150\text{ ms}$. If character length $\ge 1$:
  - Shows the Clear ('X') button.
  - Queries Google Suggest API: `GET /maps/suggest?q={query}&ll={lat,lng}&spn={span}&client=maps-web`
  - Expands the Autocomplete Listbox dropdown below the search bar.
- **Escape Key (`Esc`):**
  - If autocomplete is open: closes the dropdown, retains input text.
  - If autocomplete is closed: clears the text input, returns focus to map canvas.
- **Enter Key (`Enter`):**
  - If a suggestion row is active via keyboard highlight: executes navigation to that specific suggestion entity.
  - If no row is selected: executes raw geocoding/POI query for the entered string, closes dropdown, centers map on best match or displays search results list in Left Side Panel.

---

### 2.4 Clear Button (X)

#### Visual Appearance
- **Visibility:** Conditional (`display: none` when input is empty; `display: flex` when input length $> 0$).
- **Dimensions:** Width: `36px`; Height: `36px`; `border-radius: 50%`.
- **Icon:** Standard Material close 'X' (cross) SVG, `16px \times 16px`, fill: `#70757a`.
- **Tooltip:** "Clear search".

#### Interactive States & Behavior
- **Hover:** Background tint `rgba(60,64,67, 0.08)`, icon fill `#202124`.
- **Click:**
  - Clears `input.value = ''`.
  - Re-hides Clear button.
  - Closes suggestion dropdown.
  - Keeps keyboard focus inside `<input>`.
  - Fires `search-cleared` event; if a place was selected, does not necessarily close place card unless user clicks canvas or explicit back arrow.

---

### 2.5 Quick Directions Button (Blue Navigation Arrow)

#### Visual Appearance
- **Location:** Situated between Clear button (or input) and Voice Search button. In empty search state, often renders as a standalone circular blue button on the right, or an interior navigation symbol.
- **Dimensions:** `36px \times 36px` circular button.
- **Icon:** Right-angled route turn arrow pointing northeast, SVG path, fill: `#1a73e8` (or inverted `#ffffff` when rendered as filled blue circle).
- **Tooltip:** "Directions" (Keyboard shortcut: `D`).

#### Interactive Behavior
- **Hover:** Background `#e8f0fe` (light Google blue tint), cursor pointer.
- **Click Action:**
  - Closes search suggestion dropdown.
  - Transitions Omni-Box into the **Directions Routing Widget** (see Chapter 6).
  - Shifts destination into Input Slot B (or leaves blank), sets Origin to "Choose starting point, or click on the map".
  - Slides Directions mode switcher into view.

---

### 2.6 Voice Search Button & Speech Recognition Subsystem

#### Visual Appearance
- **Dimensions:** `36px \times 36px`, `border-radius: 50%`.
- **Icon:** Google Microphone icon (multi-color in modern builds or monochrome `#5f6368` fill), `18px \times 18px`.
- **Tooltip:** "Search by voice".
- **ARIA:** `aria-label="Search by voice"`.

#### Speech Recognition State Machine
```
[Idle Microphone] ──(Click)──► [Browser Permission Prompt]
                                     │
               ┌─────────────────────┴─────────────────────┐
               ▼                                           ▼
      [Permission Granted]                        [Permission Denied]
               │                                           │
               ▼                                           ▼
   [Listening Overlay Active]                     [Error Toast Shown]
   Pulsating 4-color audio wave                   "Microphone blocked"
               │
               ▼ (User speaks: "Coffee near me")
   [Transcribing / Web Speech API]
               │
               ▼ (Final Transcript Received)
   [Populates Input & Executes Search]
```

- **Active Listening Modal:** When clicked and permission is active, darkens viewport with an audio visualizer modal:
  - 4 pulsating animated dots (Google colors: `#4285f4` Blue, `#ea4335` Red, `#fbbc04` Yellow, `#34a853` Green).
  - Text prompt: *"Listening..."* with real-time waveform displacement matching Web Audio API `ByteFrequencyData`.
  - Cancel button: Circular 'X' at bottom to abort voice capture.

---

### 2.7 Search Submit Button (Magnifying Glass)

#### Visual Appearance
- **Location:** Far right of the Omni-Box.
- **Dimensions:** `36px \times 36px`, `border-radius: 50%`.
- **Icon:** Classic 45-degree angled magnifying glass SVG, `18px \times 18px`, fill: `#1a73e8` (Google Blue) or `#5f6368` depending on query presence.
- **Tooltip:** "Search".
- **Action:** Submits current input string, triggering search pipeline.

---

### 2.8 Predictive Autocomplete & Suggestion Engine Dropdown

When the search input receives focus or keystrokes, the suggestion dropdown deploys directly beneath the Omni-Box, seamlessly attached to its lower perimeter.

```
+---------------------------------------------------------------------------------------------------+
| [ = ] | San Francisco                                                      | [X] | ( ) | [ Q ]    |
+---------------------------------------------------------------------------------------------------+
| [Clock]  San Francisco International Airport (SFO)               San Francisco, CA        [ x ]   |
| [Pin]    San Francisco                                            California               [   ]   |
| [Fork]   Restaurants near San Francisco, CA                       Search nearby            [   ]   |
| [Star]   San Francisco Museum of Modern Art                       151 3rd St, San Francisco[   ]   |
+---------------------------------------------------------------------------------------------------+
```

#### Structural & Visual Specifications
- **Container Geometry:** Width: `392px`; Background: `#ffffff`; Border-bottom-left-radius: `8px`; Border-bottom-right-radius: `8px`; `box-shadow: 0 4px 8px rgba(0,0,0,0.25);`
- **Dividers:** `1px solid #f1f3f4` separating each prediction row.
- **Max Height:** `420px` with `overflow-y: hidden` (desktop shows top 5–7 most relevant predictions).

#### Typology of Suggestion Rows
Each row possesses a height of `48px`, padding `0 16px`, `display: flex; align-items: center; cursor: pointer;`.
1. **Query History Row (Recent Search):**
   - **Icon (Left):** Clock / Counter-clockwise arrow (`#70757a`), `18px`.
   - **Text Anatomy:** Primary query string in purple `#681da8` (visited) or black `#202124`.
   - **Action (Right):** Dismiss button ('X' icon, `#70757a`), clicking deletes this entry from user's synced Google Account Maps search history without selecting it.
2. **Geographical / Address Prediction Row:**
   - **Icon (Left):** Red Map Pin (`#d93025`) or Neutral Gray Pin (`#70757a`).
   - **Text Anatomy:** Matched substring bolded: `font-weight: 700; color: #202124;`; secondary address text: `font-size: 13px; color: #70757a; margin-left: 8px;`.
3. **Categorical / Discovery Query:**
   - **Icon (Left):** Category specific icon (e.g., Fork & Knife for restaurants, Bed for hotels, Shopping Cart for groceries).
   - **Text:** "Restaurants in [Current Map Bounds]".
4. **Specific Business / Place of Interest (POI) Row:**
   - Displays Place Title, star rating snippet (e.g., `★ 4.6 (2.4k)`), and street name.

#### Keyboard Traversal Engine
- `ArrowDown`: Moves active selection index down through suggestion rows. Active row receives `background-color: #f1f3f4`, and updates `<input>` text to match the highlighted row's title.
- `ArrowUp`: Moves active selection index upward. If index reaches `-1`, restores original user-typed string.
- `Enter`: Commits active index, invokes `selectPlace(place_id)` or `navigateRoute()`.

---

# Chapter 3: Category Discovery Carousel & Filter Chips

Directly underneath the Omni-Box, floating horizontally across the top of the canvas, lies the Category Discovery Carousel (Filter Chip Bar). This component facilitates zero-query spatial exploration.

```
+-----------------------------------------------------------------------------------------------------+
| [<]  [ (Fork) Restaurants ]  [ (Bed) Hotels ]  [ (Camera) Things to do ]  [ (Bus) Transit ]  [>]    |
+-----------------------------------------------------------------------------------------------------+
```

---

### 3.1 Pill Bar Geometry & Horizontal Scroll Physics

- **Positioning:** `position: absolute; top: 64px; left: 8px; z-index: 5;`
- **Height:** `36px`; Container width dynamically constrained to viewport width minus side panels and padding.
- **Scroll Model:** CSS `overflow-x: scroll; scroll-behavior: smooth; -webkit-overflow-scrolling: touch; scrollbar-width: none;` (scrollbars hidden via `::-webkit-scrollbar { display: none; }`).
- **Gap Between Pills:** `8px`.

---

### 3.2 Scroll Navigation Chevrons (Prev / Next with Gradient Masks)

When the horizontal width of the chip collection exceeds the visible viewport container:
- **Next Chevron Button (`>`):**
  - Renders at far right of pill bar.
  - Circular white button (`28px \times 28px`), `box-shadow: 0 2px 4px rgba(0,0,0,0.2)`.
  - Icon: Chevron right SVG (`#5f6368`).
  - Background Mask: A CSS linear gradient overlay behind the button (`linear-gradient(to right, rgba(255,255,255,0) 0%, rgba(255,255,255,1) 40%)`) preventing visual collision between pills and the button.
  - Click Action: Executes `container.scrollBy({ left: 240, behavior: 'smooth' })`.
- **Prev Chevron Button (`<`):**
  - Renders at far left once `scrollLeft > 20px`.
  - Reverses gradient mask (`linear-gradient(to left, rgba(255,255,255,0) 0%, rgba(255,255,255,1) 40%)`).
  - Click Action: Executes `container.scrollBy({ left: -240, behavior: 'smooth' })`.

---

### 3.3 Default Category Pills Breakdown

Each pill is constructed as an inline-flex button:
- **Geometry:** Height: `32px`; Padding: `0 12px 0 10px`; Border-radius: `16px` (full stadium pill).
- **Styling:** `background-color: #ffffff; border: 1px solid #dadce0; box-shadow: 0 1px 2px rgba(60,64,67,0.3);`
- **Content Layout:** `display: inline-flex; align-items: center; white-space: nowrap; font-family: 'Google Sans Text', Roboto, sans-serif; font-size: 13px; font-weight: 500; color: #3c4043;`
- **Icon Dimensions:** `16px \times 16px`; Margin-right: `6px`.

#### Standard Default Pill Matrix
| Pill Label | Icon Semantic | Underlying Query Trigger |
| :--- | :--- | :--- |
| **Restaurants** | Fork & Knife SVG (`#ea4335` red tint) | `type=restaurant` in active bounding box |
| **Hotels** | Bed SVG (`#4285f4` blue tint) | `type=lodging` with date & rate widget |
| **Things to do** | Ticket / Landmark SVG (`#fbbc04` yellow) | `type=tourist_attraction` |
| **Museums** | Classical Greek Column Temple SVG | `type=museum` |
| **Transit** | Commuter Train / Bus SVG | Activates Public Transit tile layer + stations |
| **Pharmacies** | Rx Mortar & Pestle / Cross SVG | `type=pharmacy` |
| **ATMs** | Dollar Bill / Card ATM Machine SVG | `type=atm` |
| **Groceries** | Shopping Cart / Apple Basket SVG | `type=grocery_or_supermarket` |
| **Gas** | Fuel Pump Dispenser SVG | `type=gas_station` with live fuel prices |

---

### 3.4 Dynamic Secondary Filter Chips

When a primary category pill (e.g., "Restaurants") is activated, the pill bar dynamically swaps its contents to display granular refinement chips:
1. **Rating Chip ("Top rated"):** Filters results to places with rating $\ge 4.0$ or $\ge 4.5$ stars. Displays star icon `★ 4.5+`.
2. **Open Now Chip:** Boolean toggle. In active state, becomes filled blue (`background: #e8f0fe; border-color: #1a73e8; color: #1a73e8;`). Queries places where `opening_hours.open_now == true`.
3. **Price Filter Chip (`$` / `$$` / `$$$` / `$$$$`):** Clicking opens a 4-segment toggle popover allowing selection of budget tiers.
4. **Cuisine Selector Chip ("Cuisine" with dropdown caret):** Opens dropdown containing multi-select checkboxes: Italian, Mexican, Japanese, Thai, Vegetarian, etc.

---

### 3.5 "More" Categories Modal & Multi-Select Matrix

At the tail of the pill bar sits the **"More"** pill (featuring an ellipses or three-dot icon).
- **Trigger:** Clicking opens a modal overlay centered in the viewport or docked over the side panel.
- **Modal Geometry:** Width: `560px`; Max-Height: `80vh`; Background: `#ffffff`; Border-radius: `16px`; Box-shadow: Level 5.
- **Grid Categories:** Groups hundreds of place archetypes into structured columns:
  - *Food & Drink:* Bakeries, Bars, Cafes, Delivery, Dessert, Distilleries, Wineries.
  - *Things to Do:* Art galleries, Historic sites, Movie theaters, Nightlife, Parks, Zoos.
  - *Shopping:* Beauty supply, Bookstores, Clothing, Home goods, Sporting goods.
  - *Services:* Auto repair, Car wash, Dry cleaning, Electric vehicle charging, Post offices.
- **Selection Action:** Selecting an item dismisses the modal, adds that custom category as a temporary pinned pill in the carousel, and instantly executes the bounded spatial query.

---

### 3.6 Micro-Interactions, Ripple Effects & State Machines

Every filter chip operates under a rigorous state machine:

| State | CSS Background | Border | Text Color | Elevation Shadow |
| :--- | :--- | :--- | :--- | :--- |
| **Default** | `#ffffff` | `1px solid #dadce0` | `#3c4043` | `0 1px 2px rgba(60,64,67,0.3)` |
| **Hover** | `#f8f9fa` | `1px solid #dadce0` | `#202124` | `0 1px 3px rgba(60,64,67,0.4)` |
| **Active / Mousedown** | `#f1f3f4` | `1px solid #dadce0` | `#202124` | `0 1px 2px rgba(60,64,67,0.2)` |
| **Selected (Active Filter)** | `#e8f0fe` | `1px solid #1a73e8` | `#1a73e8` | `0 1px 2px rgba(26,115,232,0.3)` |
| **Focus-Visible** | `#ffffff` | `2px solid #1a73e8` | `#1a73e8` | `0 2px 4px rgba(26,115,232,0.4)` |

- **Material Ripple Effect:** On mouse-down, an expanding radial gradient circle (`rgba(0,0,0,0.06)`) expands from the exact cursor coordinate $(x_c, y_c)$ to the outer radius $\sqrt{w^2 + h^2}$, fading out on pointer release.

---
*(Proceed to Chapter 4 for Left Side Panel Search Results & Browsing Mode)*


---

# Chapter 4: Left Side Panel: Search Results & Browsing List

When a user submits a broad search query (such as "coffee shops in Portland") or activates a category filter chip (e.g., "Restaurants"), the Left Side Panel deploys to present an aggregated, scrollable directory of geolocated results.

```
+---------------------------------------------------------------------------------------------------+
|  [ < Results for "coffee shops in Portland" ]                          [ Sort by v ] [ Filter v ] |
|  Showing 1-20 of 120 results                                                                      |
+---------------------------------------------------------------------------------------------------+
|  +---------------------------------------------------------------------------------------------+  |
|  | [ Image ]  Stumptown Coffee Roasters                                     [Bookmark] [Share] |  |
|  | [ Thumb ]  4.6 ★★★★★ (2,412) · $$ · Coffee shop                                             |  |
|  |            1022 SW Stark St, Portland, OR                                                   |  |
|  |            Open · Closes 6 PM · Dine-in · Takeout                                           |  |
|  |            [ Directions ]  [ Website ]  [ Save ]                                            |  |
|  +---------------------------------------------------------------------------------------------+  |
|  +---------------------------------------------------------------------------------------------+  |
|  | [ Image ]  Coava Coffee Roasters                                         [Bookmark] [Share] |  |
|  | [ Thumb ]  4.7 ★★★★★ (1,894) · $$ · Coffee shop                                             |  |
|  |            1300 SE Grand Ave, Portland, OR                                                  |  |
|  |            Open · Closes 5 PM · Spacious roastery with pour-overs                           |  |
|  |            [ Directions ]  [ Website ]  [ Save ]                                            |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                                                                   |
|  [ Collapse Panel Button: < ]                                                                     |
+---------------------------------------------------------------------------------------------------+
```

---

### 4.1 Side Panel Container Anatomy & Docking / Collapsing States

#### Physical Dimensions & Geometry
- **Width:** `408px` (Fixed on desktop viewports $\ge 1200\text{px}$); scales down to `360px` on mid-tier viewports.
- **Height:** `100vh - 64px` (originating directly below the Omni-Box top margin, running to the bottom edge).
- **Positioning:** `position: absolute; top: 0; left: 0; bottom: 0; z-index: 6;`
- **Background Color:** `#ffffff` (`--gm3-sys-color-surface`).
- **Box Shadow:** `0 1px 3px 0 rgba(60,64,67, 0.3), 0 4px 8px 3px rgba(60,64,67, 0.15);`
- **Overflow & Scrolling:** `overflow-y: scroll; overflow-x: hidden; scrollbar-width: thin; scrollbar-color: #dadce0 transparent;`

#### The Collapsing Tab Handle ("Collapse Side Panel")
Anchored to the right-center border of the side panel is a persistent toggle tab:
- **Geometry:** Height: `48px`; Width: `24px`; Background: `#ffffff`; Border-top-right-radius: `8px`; Border-bottom-right-radius: `8px`; `box-shadow: 2px 1px 4px rgba(0,0,0,0.2);`
- **Icon:** Chevron Left SVG (`<`) when open; Chevron Right SVG (`>`) when collapsed.
- **Action:** Clicking animates the panel off-screen via `transform: translateX(-100%); transition: transform 250ms cubic-bezier(0.4, 0.0, 0.2, 1);`.
- **Keyboard Shortcut:** `[` (Left bracket) toggles side panel visibility.

---

### 4.2 Search Results Header & Filter Bar

The top section of the results panel provides contextual feedback and refinement toggles:
- **Query Summary Label:** `font-family: 'Google Sans', Roboto, sans-serif; font-size: 16px; font-weight: 500; color: #202124; line-height: 24px;`
- **Total Hits Counter:** `font-size: 12px; color: #70757a; line-height: 16px;` (e.g., "Showing 1–20 of 85 places").
- **Sort By Dropdown Button:**
  - Geometry: Height: `32px`; Padding: `0 12px`; Border-radius: `8px`; Border: `1px solid #dadce0`.
  - Label: `"Sort by: Relevance v"`.
  - Dropdown Options:
    1. *Relevance* (Algorithmic blend of geographic proximity, search volume, and review authority).
    2. *Distance* (Strict Euclidean / Manhattan routing distance from current map camera center).
    3. *Rating* (Ordered descending by Bayesian weighted star rating).

---

### 4.3 Result Item Card (POI List Component Anatomy)

Each place entry in the list is an interactive card component:
- **Container Styling:** `display: flex; flex-direction: row; padding: 16px; border-bottom: 1px solid #e8eaed; cursor: pointer; transition: background-color 150ms ease;`
- **Hover State:** `background-color: #f8f9fa;`
- **Active / Pressed State:** `background-color: #f1f3f4;`

```
+-----------------------------------------------------------------------------------------------+
|  +------------------+  1. Stumptown Coffee Roasters                        [Bookmark] [Share] |
|  |                  |  4.6 ★★★★★ (2,412) · $$ · Coffee shop                                   |
|  |  PHOTO THUMB     |  1022 SW Stark St                                                       |
|  |  84px x 84px     |  [Open] · Closes 6 PM                                                   |
|  |  Border-Radius:  |  "Iconic roastery known for nitro cold brew & artisanal espresso"       |
|  |  8px             |  ---------------------------------------------------------------------  |
|  +------------------+  [ Directions ]    [ Website ]    [ Save ]                              |
+-----------------------------------------------------------------------------------------------+
```

#### Element-by-Element Sub-Component Breakdown
1. **Numeric Ranking Badge:** Bold integer index (`1.`, `2.`, `...`) matching the numbered red pin on the canvas.
2. **Place Title (H2):** `font-family: 'Google Sans Text', Roboto; font-size: 16px; font-weight: 500; color: #1a73e8; line-height: 20px;` (Displays in primary blue or `#202124` black).
3. **Rating Star Cluster:**
   - Numerical value: `4.6` in bold text.
   - SVG Star Graphic: Rendered with 5 stars (`14px \times 14px`), fractional fill colored `#e37400` (amber/orange).
   - Review Count: `(2,412)` wrapped in parentheses, colored `#70757a`.
4. **Economic Tier & Category:** `$$ · Coffee shop · 0.4 mi`.
5. **Operational Status Badge:**
   - If currently open: Text `"Open"` colored `#188038` (`--gm3-traffic-green`), followed by `· Closes 6 PM`.
   - If closing within 30 minutes: Text `"Closes soon"` colored `#e37400` (`--gm3-traffic-orange`).
   - If closed: Text `"Closed"` colored `#d93025` (`--gm3-traffic-red`), followed by `· Opens 7 AM Thu`.
6. **Editorial Snippet / Review Quote:** Italicized one-line excerpt highlighted from user reviews enclosed in double quotation marks.
7. **Photo Thumbnail:** Width: `84px`; Height: `84px`; `border-radius: 8px; object-fit: cover; aspect-ratio: 1/1; box-shadow: 0 1px 2px rgba(0,0,0,0.1);`.
8. **Inline Quick Actions:**
   - *Directions Button:* Blue arrow icon + "Directions" text pill (`height: 28px; font-size: 12px; border-radius: 14px; background: #e8f0fe; color: #1a73e8;`).
   - *Website Button:* Globe icon + "Website" text pill.

---

### 4.4 Hover Synchronization: List-to-Map Bidirectional Pin Highlighting

Google Maps establishes real-time cross-talk between the DOM list items and the WebGL canvas:
1. **List Card Hover (`mouseenter`):**
   - The corresponding numbered pin on the canvas undergoes an optical transform:
     - Pin scale increases by $25\%$ (`scale(1.25)`).
     - Pin z-index elevates to top of marker stacking context.
     - A bounce spring animation is triggered on the vector marker (`cubic-bezier(0.175, 0.885, 0.32, 1.275)`).
     - Card background tints to `#f8f9fa`.
2. **Canvas Pin Hover:**
   - Hovering over a map marker dispatches a synthetic scroll event to the Left Side Panel:
   - Smoothly auto-scrolls the results panel container until the corresponding card aligns with the top third of the viewport.
   - Card outline briefly pulses with a 2px blue focus border.

---

### 4.5 Pagination Controls & Infinite Scroll Buffer Mechanics

- **Scroll Virtualization:** To maintain 60 FPS performance, off-screen list cards beyond a $1200\text{px}$ vertical buffer are recycled using a virtualized windowing algorithm.
- **"Show more results" Footer Button:**
  - Located at the bottom of the 20-item batch.
  - Dimensions: Width: `calc(100% - 32px)`; Height: `36px`; Margin: `16px`; Background: `#ffffff`; Border: `1px solid #dadce0`; Border-radius: `18px`.
  - Icon: Downward chevron SVG.
  - Click Action: Dispatches asynchronous fetch with next page token: `GET /maps/search?q={query}&start=20&pagetoken={token}`.
  - Spinner: Replaces label with circular indeterminate Material SVG spinner (`20px \times 20px`, rotating $360^{\circ}$ per $1000\text{ms}$).

---

# Chapter 5: Left Side Panel: Place Details (POI) Deep-Dive

When a specific place card or map marker is clicked, the side panel transitions into the Place Details View. This is the single most data-dense interface in Google Maps.

```
+---------------------------------------------------------------------------------------------------+
|  [ < Back ]                             [Stumptown Coffee Roasters]             [Share] [ X Close ]|
+---------------------------------------------------------------------------------------------------+
|  +---------------------------------------------------------------------------------------------+  |
|  |                                  HERO MEDIA CAROUSEL                                        |  |
|  |                           [ High-Res Photos / 360 Tour ]                                    |  |
|  |                           Height: 240px | Width: 100%                                       |  |
|  |                           [ See 842 photos pill ]                                           |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                                                                   |
|  Stumptown Coffee Roasters                                                                        |
|  4.6 ★★★★★ (2,412 reviews) · $$ · Coffee shop                                                     |
|                                                                                                   |
|  +---------------------------------------------------------------------------------------------+  |
|  |   [ (->) ]          [ (Bookmark) ]          [ (Lens) ]        [ (Phone) ]        [ (<) ]   |  |
|  |  Directions             Save                  Nearby         Send to phone        Share     |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                                                                   |
|  [ OVERVIEW ]         [ REVIEWS ]              [ PHOTOS ]              [ ABOUT ]                  |
|  ════════════                                                                                     |
|                                                                                                   |
|  (Pin)      1022 SW Stark St, Portland, OR 97205                             [Copy Address]       |
|  (Clock)    Open · Closes 6 PM v                                             [See weekly hours]   |
|  (Globe)    stumptowncoffee.com                                              [Outbound Icon]      |
|  (Phone)    (503) 224-9060                                                   [Call]               |
|  (PlusCode) 84WV+5M Portland, Oregon                                         [Copy Code]          |
|                                                                                                   |
|  POPULAR TIMES                                                                                    |
|  [ Thursdays v ]                                                                                  |
|  Busy at 12 PM: Usually as busy as it gets                                                        |
|  | | | | █ █ █ █ █ █ | | | | |                                                                    |
|  6a  9a   12p   3p    6p   9p                                                                     |
+---------------------------------------------------------------------------------------------------+
```

---

### 5.1 Hero Media Header, Cover Carousel & Lightbox

#### Media Mosaic Construction
- **Height:** `240px`; Width: `100%`; `position: relative; overflow: hidden;`
- **Layout Grid:** Single panoramic hero image, or dual split-screen tiles (`60% / 40%`).
- **"See All Photos" Pill Badge:**
  - Position: `absolute; bottom: 12px; right: 12px;`
  - Dimensions: Height: `28px`; Padding: `0 12px`; Border-radius: `14px`.
  - Styling: `background: rgba(0, 0, 0, 0.65); backdrop-filter: blur(4px); color: #ffffff; font-size: 12px; font-weight: 500;`
  - Icon: Camera SVG (`14px \times 14px`).
  - Text: e.g., `"See all 842 photos"`.
- **Lightbox Trigger:** Clicking anywhere on the hero image expands the full-viewport photo lightbox overlay.

---

### 5.2 Header Navigation Bar (Back Arrow, Close X, Share)

Positioned directly above the hero image or floating over it:
1. **Back Arrow Button (`<`):** Circular white button (`36px \times 36px`), `box-shadow: 0 2px 4px rgba(0,0,0,0.3)`. Reverts panel to previous search list state.
2. **Close Button (`X`):** Dismisses Place Detail panel completely, unfocuses pin, returns viewport to pure cartographic canvas.
3. **Share Button:** Floating circle button opening the Share Modal.

---

### 5.3 Place Identity Block

- **Place Name (H1):** `font-family: 'Google Sans', Roboto, sans-serif; font-size: 22px; font-weight: 500; line-height: 28px; color: #202124; margin: 16px 16px 4px 16px;`
- **Review Summary Row:**
  - Average Score: `4.6` in bold text.
  - Star Graphic: 5-star cluster with exact fractional fill.
  - Review Count Link: Clickable blue link `2,412 reviews` (`color: #1a73e8; cursor: pointer; text-decoration: none;`). Clicking jumps focus directly to the **Reviews Tab**.
- **Categorization & Economic Tier:** `$$ · Coffee shop`.

---

### 5.4 Primary Action Cluster: The 5 Core Action Buttons

The primary action bar is laid out as a horizontal flex container (`display: flex; justify-content: space-around; padding: 12px 8px; border-bottom: 1px solid #dadce0;`).

```
      [ (->) ]             [ (Bookmark) ]            [ (Lens) ]          [ (Phone) ]          [ (<) ]
     Directions                Save                    Nearby           Send to phone          Share
```

#### 5.4.1 Directions Button
- **Button Shape:** Circular button (`40px \times 40px`) centered over a `12px` text label.
- **Visual Styling:** `background-color: #1a73e8; color: #ffffff; border-radius: 50%; box-shadow: 0 1px 2px rgba(60,64,67,0.3);`
- **Icon:** Curved white navigation arrow pointing right-upward (`20px \times 20px`).
- **Hover State:** `background-color: #1557b0; box-shadow: 0 2px 4px rgba(60,64,67,0.4);`
- **Click Action:** Launches **Directions Routing Mode** (Chapter 6) with current place pre-populated as Destination.

#### 5.4.2 Save / Bookmark Button & Custom List Modal
- **Visual Styling:** Neutral circular button (`40px \times 40px`); `background: #ffffff; border: 1px solid #dadce0; border-radius: 50%;`
- **Icon:** Material Bookmark ribbon SVG (`20px \times 20px`, fill: `#1a73e8` or `#5f6368`).
- **State When Place is Saved:** Icon fills solid `#1a73e8` (or custom list icon such as green heart, yellow star, or pink flag).
- **Click Action (Saved Lists Popover):** Spawns a floating dropdown list with checkboxes:
  1. *Favorites* (Heart icon, `#ea4335`).
  2. *Want to go* (Green ribbon icon, `#34a853`).
  3. *Starred places* (Yellow star icon, `#fbbc04`).
  4. *Travel plans* (Blue suitcase icon, `#4285f4`).
  5. *+ New list* (Button to create a private, shared, or public custom list).

#### 5.4.3 Nearby Search Button
- **Visual Styling:** Neutral circular button (`40px \times 40px`); `border: 1px solid #dadce0; border-radius: 50%;`
- **Icon:** Magnifying glass with centered concentric target circle (`20px \times 20px`, fill: `#1a73e8`).
- **Click Action:** Repositions focus to the Omni-Box, prepopulating `near: "Stumptown Coffee Roasters, Portland, OR"`, allowing user to discover complementary services (e.g., parking, bakeries).

#### 5.4.4 Send to Phone Button & Dispatch Modals
- **Visual Styling:** Neutral circular button (`40px \times 40px`); `border: 1px solid #dadce0; border-radius: 50%;`
- **Icon:** Smartphone outline with outward radiating signal rays (`20px \times 20px`).
- **Click Action:** Triggers the Device Dispatch popover:
  - If user is logged into Google Account with synced Android/iOS devices: displays list of authorized devices (e.g., *"Pixel 8 Pro"*, *"iPhone 15"*). Clicking sends an instantaneous Firebase Cloud Messaging (FCM) push notification to the device opening Google Maps directly.
  - Secondary options: *Send via SMS text message*, *Send via Email*, or *Generate QR Code* for instant camera scanning.

#### 5.4.5 Share Button & Responsive Iframe Generator
- **Visual Styling:** Neutral circular button (`40px \times 40px`); `border: 1px solid #dadce0; border-radius: 50%;`
- **Icon:** 3 connected network nodes / share fork SVG (`20px \times 20px`).
- **Click Action:** Launches the **Share Dialog Modal** (see Chapter 9.3.6).

---

### 5.5 Section Tabs (Overview, Reviews, Photos, About)

Directly beneath the action bar sits a sticky tab navigation strip:
- **Geometry:** Height: `48px`; `display: flex; border-bottom: 1px solid #dadce0; background: #ffffff; position: sticky; top: 0; z-index: 2;`
- **Tab Items:** `OVERVIEW`, `REVIEWS`, `PHOTOS`, `ABOUT`.
- **Active Tab Indicator:** An animated 3px bottom bar colored `#1a73e8` sliding horizontally between active tabs using `transition: transform 200ms cubic-bezier(0.4, 0.0, 0.2, 1)`.
- **Typography:** `font-family: 'Google Sans Text', Roboto; font-size: 14px; font-weight: 500; letter-spacing: 0.25px; text-transform: uppercase;`
  - Active tab text color: `#1a73e8`.
  - Inactive tab text color: `#5f6368`.

---

### 5.6 Overview Tab: Metadata Rows

The Overview tab presents actionable physical attributes organized as row items:
- **Row Anatomy:** `display: flex; align-items: flex-start; padding: 12px 16px; border-bottom: 1px solid #f1f3f4; min-height: 44px;`
- **Icon Column:** Width: `24px`; Margin-right: `16px`; Flex-shrink: `0`; SVG fill: `#5f6368`.

1. **Address Row:**
   - Text: Full formatted mailing address (`1022 SW Stark St, Portland, OR 97205`).
   - Copy Button: Right-aligned copy icon button. Clicking copies string to clipboard and displays toast: *"Address copied to clipboard"*.
2. **Located In Row:** Indicates hierarchical parent facility (e.g., *"Located in: Pioneer Place Mall"*).
3. **Hours & Expandable 7-Day Table:**
   - Summary badge: `"Open · Closes 6 PM"` with a downward expansion chevron (`v`).
   - Clicking expands an animated 7-day schedule grid:
     - Highlights current day with bold font and gray background tint.
     - Displays operational intervals (e.g., `Monday: 7:00 AM – 6:00 PM`).
4. **Website Link Row:**
   - Text: Truncated clean domain (e.g., `stumptowncoffee.com`).
   - Icon: Outbound external link indicator SVG.
   - Security Handling: `target="_blank" rel="noopener noreferrer"`.
5. **Phone Number Row:**
   - Text: `(503) 224-9060`.
   - Action: `href="tel:+15032249060"`.
6. **Plus Code Row:**
   - Text: Open Location Code (e.g., `84WV+5M Portland, Oregon`).
   - Copy icon for geohash sharing.
7. **Merchant Claim & Edit Suggestions:**
   - *"Claim this business"* (link to Google Business Profile verification).
   - *"Suggest an edit"* (opens modal to report permanently closed, moved, or modify hours).

---

### 5.7 Popular Times & Real-Time Busyness Histogram

A distinctive spatial intelligence component rendered inside the Overview tab:

```
POPULAR TIMES
[ Thursdays v ] (Day selector dropdown)
Live: Less busy than usual
  | 
  |                 █                                         
  |               █ █ █                                       
  |           █ █ █ █ █ █ █                                   
  |       █ █ █ █ █ █ █ █ █ █ █ ░                             
  +-----------------------------------------------------------
         6a    9a   12p    3p    6p    9p
```

#### Functional Architecture
- **Day Selector Dropdown:** Selects day of week (Monday through Sunday).
- **Hourly Bars:** 18 vertical bars representing operating hours ($6\text{ AM} - 12\text{ AM}$). Height maps proportionally to aggregated foot-traffic percentile ($0\% - 100\%$).
  - Historical bars fill: `#4285f4` (Google Blue).
- **Live Busyness Real-Time Indicator:**
  - A flashing pink/magenta bar (`#ea4335` or `#d93025`) overlaying the current hour.
  - Text badge: *"Live: A little busy"* or *"Usually not busy at this time"*.
- **Plan Your Visit Metric:** Displays text: *"People typically spend 20 min to 45 min here"*.

---

### 5.8 Reviews Tab: Summary, Sentiment Chips, Reviewer Cards & Sorting

The Reviews tab exposes user-generated critiques and sentiment classification:
- **Summary Header:**
  - Giant numerical score: `4.6` in `44px` Google Sans font.
  - 5-Star distribution horizontal progress bars ($5\bigstar, 4\bigstar, 3\bigstar, 2\bigstar, 1\bigstar$) illustrating relative vote volume.
- **Sentiment Keyword Filter Chips:**
  - Horizontally scrolling chips extracted via Natural Language Processing (NLP):
  - `[ "cold brew" (184) ]`, `[ "baristas" (92) ]`, `[ "atmosphere" (76) ]`, `[ "pastries" (45) ]`.
  - Clicking a chip filters the review stream below to entries containing that keyword.
- **"Write a Review" Button:**
  - Geometry: Height: `36px`; Padding: `0 16px`; Border: `1px solid #dadce0`; Border-radius: `18px`.
  - Icon: Pencil / Star SVG.
  - Click Action: Opens Google Account Review submission dialog (1–5 star picker, photo uploader, text box).
- **Sort Dropdown:** Options for *Most relevant*, *Newest*, *Highest rating*, *Lowest rating*.
- **Review Card Component Anatomy:**
  - User avatar (`36px \times 36px` circle), user display name, Local Guides level badge (e.g., *"Local Guide · Level 7 · 428 reviews"*).
  - Star rating + relative timestamp (e.g., *"3 weeks ago"*).
  - Review text body with auto-truncation beyond 4 lines and a blue `More` expander link.
  - Attached photo gallery thumbnails.
  - Thumbs-up / Helpful vote counter button (`Helpful (14)`).
  - Merchant Response Block: Shaded gray inset card displaying official owner reply.

---

### 5.9 Photos Tab: Categorized Grids & Fullscreen Photosphere Viewer

- **Category Sub-Filter Chips:** `All (842)`, `Inside (142)`, `Menu (38)`, `Food & Drink (310)`, `Vibe (96)`, `Street View & 360 (12)`.
- **Photo Grid Layout:** Responsive CSS Grid (`grid-template-columns: repeat(3, 1fr); gap: 4px;`).
- **Interactive Photo Lightbox:**
  - Clicking any thumbnail launches a full-viewport modal lightbox.
  - Right / Left arrow buttons to step through photo feed.
  - Zoom and Pan controls for high-resolution inspection.
  - Photo attribution overlay: Photographer name, upload date, view count.

---

### 5.10 "About" Tab: Accessibility, Amenities, Offerings & Payment Matrix

The About tab enumerates structured boolean metadata verified by the merchant and Local Guides community:
- **Accessibility:**
  - Wheelchair accessible entrance: Yes (`✓` in green).
  - Wheelchair accessible parking lot: Yes (`✓`).
  - Wheelchair accessible restroom: Yes (`✓`).
  - Wheelchair accessible seating: Yes (`✓`).
- **Service Options:** Dine-in, Takeout, Delivery, Curbside pickup, No-contact delivery.
- **Offerings:** Alcohol, Beer, Cocktails, Coffee, Organic dishes, Vegetarian options.
- **Atmosphere:** Casual, Cozy, Historic, Romantic, Trendy.
- **Crowd:** Family-friendly, LGBTQ+ friendly, Transgender safe space.
- **Payments:** Credit cards, Debit cards, NFC mobile payments (Apple Pay, Google Pay).

---

# Chapter 6: Directions & Multi-Modal Routing Engine

Clicking the Directions button transforms the Left Side Panel into the Routing Engine interface, re-rendering the Omni-Box into a multi-point origin-destination waypoint manager.

```
+---------------------------------------------------------------------------------------------------+
|  [ (Car) ]       [ (Transit) ]       [ (Walk) ]       [ (Bike) ]       [ (Flight) ]               |
|  ═════════                                                                                        |
+---------------------------------------------------------------------------------------------------+
|  ( o ) Choose starting point, or click on the map...                                  [ ^ v Swap ]|
|  ( • ) Stumptown Coffee Roasters, Portland, OR                                                    |
|  [ + Add destination ]                                                                            |
+---------------------------------------------------------------------------------------------------+
|  [ Leave now v ]  [ Depart at ]  [ Arrive by ]               [ Route Options v ]                  |
+---------------------------------------------------------------------------------------------------+
|  +---------------------------------------------------------------------------------------------+  |
|  | [ RECOMMENDED ROUTE ]                                                                       |  |
|  | 18 min (7.4 miles)                                                   [Eco-Leaf] Fastest     |  |
|  | via I-84 W and I-5 S · Typical traffic                                                      |  |
|  | [ DETAILS ]                                                         [ Send to phone ]       |  |
|  +---------------------------------------------------------------------------------------------+  |
|  +---------------------------------------------------------------------------------------------+  |
|  | 22 min (6.8 miles)                                                                          |  |
|  | via US-26 E · Moderate traffic on Grand Ave                                                 |  |
|  +---------------------------------------------------------------------------------------------+  |
+---------------------------------------------------------------------------------------------------+
```

---

### 6.1 Mode Switcher Bar (Drive, Transit, Walk, Bike, Flight)

Positioned at the top of the Directions panel:
- **Geometry:** Height: `48px`; `display: flex; justify-content: space-around; align-items: center; border-bottom: 1px solid #dadce0;`

| Mode Button | Icon Description | Routing Engine Constraints |
| :--- | :--- | :--- |
| **Driving** | Automobile front-view SVG | Follows road network, incorporates real-time traffic speeds, turn restrictions, tolls. |
| **Transit** | Commuter Rail / Bus SVG | Evaluates GTFS scheduled transit, headways, transfers, walking connections. |
| **Walking** | Pedestrian walking SVG | Disregards one-way vehicular streets, utilizes sidewalks, pedestrian trails, footbridges. |
| **Cycling** | Bicycle SVG | Prefers dedicated bike lanes, paved paths, avoids steep elevation climbs. |
| **Flights** | Commercial airplane SVG | Queries Google Flights API for commercial scheduled flights between regional hubs. |

- **Active State:** Icon color `#1a73e8`; animated bottom highlight bar (`3px solid #1a73e8`).

---

### 6.2 Waypoint Input Management System

The directions form manages multiple geographic coordinates:
- **Origin Input (Slot A):** Displays hollow circle marker icon (`o`). Placeholder: *"Choose starting point, or click on the map..."*.
  - Clicking inside reveals shortcuts: *"Your location"*, *"Home"*, *"Work"*, or recent destinations.
- **Destination Input (Slot B):** Displays solid pin marker icon (`•`). Contains target destination.
- **Swap / Invert Button (`^ v`):**
  - Location: Anchored between Origin and Destination inputs on the right.
  - Dimensions: `32px \times 32px` circle.
  - Icon: Opposing vertical arrows.
  - Click Action: Inverts Origin $\leftrightarrow$ Destination values, animates with $180^{\circ}$ spin (`transform: rotate(180deg); transition: transform 200ms;`), immediately recalculates polyline.
- **Add Destination Button (`+ Add destination`):**
  - Adds an intermediate waypoint input row (Slot C, D, ... up to 10 total waypoints).
  - Each waypoint receives a re-order handle on the left (6-dot drag icon) enabling drag-and-drop sequencing.
  - Each additional waypoint includes a remove button (`X`) on the right.

---

### 6.3 Scheduling & Departure / Arrival Time Picker

- **Timing Mode Dropdown:** Selects between:
  1. *Leave now* (Calculates route against live telemetry and instantaneous traffic conditions).
  2. *Depart at* (Enables date and time picker to predict historical traffic patterns).
  3. *Arrive by* (Back-calculates necessary departure time to guarantee arrival by deadline).
- **Date & Time Input Pickers:** HTML5 native or Material styled date calendar popover and 15-minute interval time dropdown.

---

### 6.4 Route Options Modal

Clicking the **"Options"** link button opens a preference matrix:
- **Avoidances (Checkboxes):**
  - `[ ] Avoid highways`
  - `[ ] Avoid tolls`
  - `[ ] Avoid ferries`
- **Distance Units (Radio Buttons):**
  - `(o) Automatic`
  - `( ) Miles`
  - `( ) Kilometers`

---

### 6.5 Route Summary Cards & Fuel-Efficient Eco-Leaf Badging

For any calculated route, the engine presents up to 3 alternative paths:
1. **Primary (Fastest) Route Card:**
   - Shaded with a subtle blue active outline.
   - Travel Duration: Bold typography (`18 min`), color-coded by traffic severity:
     - Green (`#188038`): Free-flowing traffic.
     - Orange (`#e37400`): Moderate slowdowns.
     - Red (`#d93025`): Severe congestion.
   - Distance: `7.4 miles`.
   - Major Corridors: `via I-84 W and I-5 S`.
   - Traffic Descriptor: `Fastest route now due to traffic conditions`.
2. **Eco-Friendly Route Leaf Badge:**
   - A green leaf icon accompanied by text: *"Fuel-efficient route"*.
   - Explains savings: *"9% less fuel than other routes"*.
3. **Alternative Route Cards:** Rendered in neutral gray with shorter summaries. Clicking an alternative card selects it, switches its polyline on the canvas to solid blue, and dims the former primary route to translucent gray.

---

### 6.6 Step-by-Step Maneuver List & Turn-by-Turn Previews

Clicking **"Details"** on a route card expands the turn-by-turn instruction list:
- **Maneuver Item Anatomy:**
  - Turn Icon: Vector glyph illustrating exact physical maneuver (e.g., *Slight right*, *Sharp left*, *Keep left*, *Take exit 302A*, *Enter roundabout and take 2nd exit*).
  - Text Directive: e.g., *"Use the right 2 lanes to take exit 302A for I-5 toward Salem"*.
  - Segment Distance: e.g., `0.8 mi`.
- **Street View Turn Previews:** Hovering or clicking the small camera thumbnail on any turn maneuver pops up an interactive mini-Street View sphere demonstrating the exact optical perspective of that intersection.

---

### 6.7 Action Toolbar: Send to Phone, Print & Share Route

Anchored at the base of the directions panel:
- **Send Directions to Phone:** Pushes the step-by-step navigation directly to user's mobile Google Maps app for turn-by-turn voice guidance.
- **Print Button:** Opens browser print dialog formatted with turn instructions and static map overview.
- **Share Route Link:** Generates an encrypted permalink encoding the exact multi-stop route polyline.

---
*(Proceed to Chapter 7 for Floating HUD Map Controls)*


---

# Chapter 7: Floating HUD Map Controls (Bottom-Right Cluster)

The spatial navigation HUD is anchored in the bottom-right corner of the cartographic viewport. It provides immediate manual overrides for camera altitude, orientation, perspective, user localization, and spherical Street View immersion.

```
                                                                +------------------+
                                                                | (Compass / 3D)   |
                                                                | [Red/White Needle]
                                                                +------------------+
                                                                | (Reticle)        |
                                                                | [Show Location]  |
                                                                +------------------+
                                                                | [+] Zoom In      |
                                                                | ──────────────── |
                                                                | [—] Zoom Out     |
                                                                +------------------+
                                                                | [ Pegman / StVw ]|
                                                                | (Yellow Figurine)|
                                                                +------------------+
  Map data ©2026 Google | Terms | Privacy | Send feedback | 500 ft [Scale Bar]
```

---

### 7.1 Zoom Control Cluster (+ / - Buttons)

#### Physical Architecture & CSS Tokens
- **Container Geometry:** Vertical card anchored at `position: absolute; bottom: 120px; right: 16px; z-index: 3;`.
- **Card Styling:** `display: flex; flex-direction: column; width: 40px; border-radius: 8px; background-color: #ffffff; box-shadow: 0 1px 4px rgba(0,0,0,0.3); overflow: hidden;`
- **Internal Divider:** A `1px solid #dadce0` divider line separating the two buttons.

#### Sub-Button 1: Zoom In (`+`)
- **Dimensions:** Width: `40px`; Height: `40px`; `border-radius: 8px 8px 0px 0px;`
- **Icon:** Material Design Plus (`+`) symbol SVG, centered, `18px \times 18px`, fill: `#3c4043`.
- **States:**
  - *Default:* `#ffffff` background.
  - *Hover:* Background `#f1f3f4`; tooltip displayed after 400ms: *"Zoom in"*.
  - *Active / Pressed:* Background `#e8eaed`; camera instantly interpolates zoom $+1.0$.
  - *Disabled (At Max Zoom $\approx 21.5$):* Icon fill `#bdc1c6`; cursor `default`; `aria-disabled="true"`.
- **Behavior:** Increments camera zoom by $+1$ integer level with smooth momentum curve:
  $$z_{t+1} = \min(z_t + 1, z_{\max})$$
- **Keyboard Shortcut:** `+` or `=` key on main keyboard or numeric keypad.

#### Sub-Button 2: Zoom Out (`—`)
- **Dimensions:** Width: `40px`; Height: `40px`; `border-radius: 0px 0px 8px 8px;`
- **Icon:** Material Design Minus (`—`) horizontal bar SVG, `18px \times 18px`, fill: `#3c4043`.
- **States:**
  - *Default:* `#ffffff` background.
  - *Hover:* Background `#f1f3f4`; tooltip: *"Zoom out"*.
  - *Active / Pressed:* Background `#e8eaed`; camera interpolates zoom $-1.0$.
  - *Disabled (At Global World Zoom $0$):* Icon fill `#bdc1c6`; `aria-disabled="true"`.
- **Behavior:** Decrements camera zoom by $-1$ level until global planetary bounding box is reached ($z=0$).
- **Keyboard Shortcut:** `-` (Hyphen/Minus key).

---

### 7.2 Pegman / Street View Interactive Controller

The Pegman control is Google Maps' signature physical-skeuomorphic bridge between 2D vector cartography and 360-degree street-level photography.

```
       [ Resting Pegman ]        [ Hovered Pegman ]         [ Grabbed / Dragged ]
            (o)                     (o)  ~ wiggles ~              \ (o) /
            /|\                     /|\                           / | \  (Dangling legs)
            / \                     / \                           /   \
         On white card           Body shifts 15°           Shadow casts on map canvas
```

#### Geometry & Styling
- **Positioning:** Mounted directly beneath or adjacent to the Zoom Cluster (`bottom: 64px; right: 16px; z-index: 3;`).
- **Button Container:** Circular or squircle white button (`40px \times 40px`), `background-color: #ffffff; border-radius: 8px; box-shadow: 0 1px 4px rgba(0,0,0,0.3); display: flex; align-items: center; justify-content: center; cursor: grab;`.
- **Icon Artwork:** Iconic yellow humanoid figurine (Pegman), colored `#fbbc04` with dark green collar `#0f9d58`.

#### Interactive State Machine & Drag Physics
1. **Idle / Resting:** Pegman stands upright facing forward.
2. **Hover State (`mouseenter`):**
   - Cursor changes to open grab hand: `cursor: grab;`.
   - Pegman executes an animated idle "look around" wiggle: tilts torso by $12^{\circ}$ toward cursor position.
   - Tooltip deploys: *"Browse Street View images"*.
3. **Drag Initiation (`mousedown` / `dragstart`):**
   - Cursor switches to closed grabbing fist: `cursor: grabbing;`.
   - Pegman lifts off the button, legs dangle with secondary pendulum physics as cursor moves.
   - **WebGL Canvas Transformation (Street View Blue Layer Overlay):**
     - Instantly activates the global Street View raster coverage layer.
     - All mapped vehicular roads illuminate with bold cyan/blue vector lines (`#24a0ed`, width `4px`).
     - Off-road user photospheres render as distinct cyan circular dots (`8px`).
     - High-density indoor business 360 tours render as orange circular dots.
4. **Drag Over Target (`mousemove`):**
   - A drop shadow casts from Pegman's feet onto the cartographic canvas, scaling inversely with virtual drag altitude.
   - When hovering directly over an active blue road segment, Pegman snaps to the road orientation, facing the vector trajectory of the street.
5. **Drop Execution (`mouseup`):**
   - If dropped over an unmapped zone: Pegman springs back to the bottom-right dock via an elastic ease-out curve (`cubic-bezier(0.175, 0.885, 0.32, 1.275)`), Street View layer dismisses.
   - If dropped over valid blue road vector: triggers spherical transition into **Street View Mode** (Chapter 11) centered at dropped coordinate $(lat, lng)$.
6. **Single Click Action (No Drag):**
   - Toggles persistent display of Street View blue lines across the 2D map canvas without plunging into a 360 photosphere.

---

### 7.3 Show Your Location (Current Location / Geolocation Target)

#### Physical Architecture & CSS
- **Positioning:** Floating button at `position: absolute; bottom: 172px; right: 16px; z-index: 3;`.
- **Dimensions:** Width: `40px`; Height: `40px`; `border-radius: 8px; background-color: #ffffff; box-shadow: 0 1px 4px rgba(0,0,0,0.3); display: flex; align-items: center; justify-content: center; cursor: pointer;`.
- **Icon:** Crosshair reticle SVG (`20px \times 20px`), circular outer ring with 4 perpendicular ticks and an inner dot.

#### State Machine & HTML5 Geolocation API

```
[ State 1: Idle Reticle ] ──(Click)──► [ State 2: Requesting Geolocation ]
   Gray crosshair (#5f6368)             Pulsing blue radar ripple animation
                                                      │
                       ┌──────────────────────────────┴──────────────────────────────┐
                       ▼                                                             ▼
         [ State 3: Position Locked ]                                  [ State 4: Geolocation Denied ]
         Filled Google Blue (#1a73e8)                                   Slash across reticle + error toast
         Map centers on (lat, lng)                                      "Maps does not have permission"
         Canvas renders blue pulsing dot
         with translucent accuracy circle
```

- **Accuracy Circle Formula:** If GPS accuracy is $\pm r\text{ meters}$, canvas draws a circle:
  $$\text{Radius in pixels} = \frac{r}{\text{Ground Resolution}(z, \phi)}$$
  filled with `rgba(66, 133, 244, 0.15)` and bounded by `1px solid #4285f4`.
- **Device Orientation API (Compass Cone):** On hardware supporting orientation sensors (laptops with compass/accelerometers or mobile web), projects a $60^{\circ}$ directional blue flashlight cone pointing toward device heading.

---

### 7.4 3D Tilt & Compass Azimuth Orientation Control

#### Physical Architecture & Dual-State Toggle
- **Positioning:** Mounted above the Geolocation button (`bottom: 220px; right: 16px; z-index: 3;`).
- **Dimensions:** Width: `40px`; Height: `40px`; `border-radius: 8px; background-color: #ffffff; box-shadow: 0 1px 4px rgba(0,0,0,0.3);`.

#### Operational Mode A: 2D Flat Perspective State
- **Icon:** Isometric tilted cube graphic or bold text: `"3D"`.
- **Tooltip:** *"Tilt map to 3D"*.
- **Click Action:**
  - Animates camera pitch angle from $\theta = 0^{\circ}$ (straight top-down) to $\theta = 45^{\circ}$ (isometric tilt).
  - WebGL engine extrudes 3D building polygon heights dynamically.
  - Transforms the button into **Mode B: Compass Needle**.

#### Operational Mode B: 3D Isometric & Rotated Compass State
- **Icon:** Circular Compass dial with two opposing magnetic needles:
  - North Needle: Pointed acute triangle colored vivid Red (`#ea4335`).
  - South Needle: Pointed triangle colored Neutral White or Silver (`#bdc1c6`).
- **Dynamic Rotation:** The compass needle continuously rotates in real time to match the inverse of the camera azimuth:
  $$\text{Transform: } \texttt{rotate}(-\psi\text{ deg})$$
- **Drag-to-Rotate Interaction:**
  - Clicking and dragging the compass dial directly rotates the entire 3D world around the camera focal center.
- **Single Click North-Reset:**
  - Clicking the compass needle triggers a spring-damped reset:
    - Pitch smoothly interpolates $\theta \to 0^{\circ}$.
    - Azimuth smoothly interpolates $\psi \to 0^{\circ}$ (True North).
    - Returns button state to Mode A.

---

### 7.5 Scale Indicator & Footer Legal Links

Docked unobtrusively along the bottom-right footer border (`z-index: 2`):
- **Dynamic Scale Bar:**
  - Geometry: A horizontal line with two vertical tick endpoints: `border-bottom: 2px solid #5f6368; border-left: 2px solid #5f6368; border-right: 2px solid #5f6368; height: 4px;`.
  - Dynamic Calculation: Computes real-world distance represented by the bar based on current camera zoom $z$ and camera latitude $\phi$:
    $$\text{Resolution} = 156543.03392 \times \frac{\cos(\phi)}{2^z} \text{ meters/pixel}$$
  - Text Label: Updates dynamically (e.g., `500 ft`, `1000 ft`, `1 mi` / `100 m`, `500 m`, `1 km`).
  - Unit Toggle: Clicking the scale bar flips between Imperial (feet/miles) and Metric (meters/kilometers).
- **Legal Attributions:**
  - Copyright strings: `Map data ©2026 Google`.
  - Satellite imagery source attributions (e.g., `Imagery ©2026 Maxar Technologies, USDA/FPAC/GEO`).
  - Clickable links: `Terms`, `Privacy`, `Send Product Feedback`.

---

# Chapter 8: Layers & Map Style Selector (Bottom-Left Widget)

Positioned at the bottom-left boundary of the viewport (`bottom: 24px; left: 16px; z-index: 4;`), the Layers control allows users to toggle between base cartographic styles and thematic data layers.

```
+----------------------------------------------------------------------------------------------------+
|  EXPANDED LAYERS MENU                                                                 [ X Close ]  |
|  +---------------------+   +---------------------+   +---------------------+                       |
|  | [ Default Map ]     |   | [ Satellite ]       |   | [ Terrain ]         |                       |
|  | (Vector Roadmap)    |   | (Aerial Orthophoto) |   | (Topography Cont.)  |                       |
|  +---------------------+   +---------------------+   +---------------------+                       |
|                                                                                                    |
|  MAP DETAILS                                                                                       |
|  [ (o) Public Transit ]   [ (o) Traffic ]   [ (o) Biking ]   [ (o) 3D Buildings ]                  |
|  [ (o) Street View ]      [ (o) Wildfires ] [ (o) Air Quality ]                                    |
|                                                                                                    |
|  [ Checkbox ] Satellite Labels on/off                        [ More options > ]                    |
+----------------------------------------------------------------------------------------------------+
  ▲
  │ (Hover or Click expands from thumbnail)
+------------------------+
|  [ SATELLITE THUMB ]   |
|  [ Layers pill badge ] |
+------------------------+
```

---

### 8.1 Collapsed "Layers" Floating Badge & Hover Flyout

- **Collapsed State Geometry:** Square container (`75px \times 75px`), `border-radius: 8px; border: 2px solid #ffffff; box-shadow: 0 1px 4px rgba(0,0,0,0.3); overflow: hidden; cursor: pointer;`.
- **Live Preview Thumbnail:** Renders an image thumbnail of the *alternate* base map (e.g., if currently viewing default vector map, thumbnail shows lush satellite photography).
- **"Layers" Pill Overlay:** Centered at the bottom of the square:
  - Height: `20px`; Padding: `0 8px`; Border-radius: `10px`; `background: rgba(0,0,0,0.6); color: #ffffff; font-size: 11px; font-weight: 500;`.
- **Hover Flyout Behavior:**
  - Hovering for $> 300\text{ms}$ smoothly expands a mini-tray horizontally with quick toggles: *Satellite*, *Traffic*, *Transit*, and *More*.

---

### 8.2 Base Map Typologies

Clicking the Layers badge opens the full Layers drawer:
1. **Default Map (Roadmap):**
   - High-contrast vector cartography optimized for wayfinding.
   - Clean land-use tints (parks in `#c8e6c9` green, water bodies in `#a5d6a7` / `#b3d1ff` blue, commercial districts in subtle `#fff3e0` yellow).
2. **Satellite / Aerial Imagery:**
   - Multi-spectral orthorectified satellite and aerial photography down to $15\text{ cm}$ sub-meter resolution.
   - Includes **"Labels On/Off"** checkbox:
     - When *Labels On* is checked: overlays vector road centerlines, street names, highway shields, and POI markers over imagery.
     - When *Labels Off* is checked: strips all DOM/vector annotations for raw photorealistic viewing.
3. **Terrain Mode:**
   - Topographic contour hillshading emphasizing physical geography, mountain ranges, elevation gradients, and hypsometric tinting.
4. **Globe View (3D Spherical Projection):**
   - WebGL 3D spherical Earth projection. At global zoom levels ($z \le 3$), eliminates Web Mercator polar distortion by rendering a full rotating 3D sphere with true geometric landmass proportions.

---

### 8.3 Thematic Overlays (Map Details)

Users can activate multiple concurrent data layers via toggle chips:

#### 1. Public Transit Layer
- Renders color-coded rail networks (subways, light rail, commuter trains, tramlines, bus trunk corridors).
- Station icons with official transit agency brand symbols (e.g., MTA subway discs, London Underground roundels, BART station markers).
- Clicking a station icon reveals live departure schedules and line rosters.

#### 2. Live Traffic Layer
- Injects real-time crowdsourced vehicular speed vectors over road networks:
  - **Green:** Speed $\ge$ posted speed limit (free-flowing).
  - **Orange:** Moderate congestion / speeds reduced by $25\% - 50\%$.
  - **Red:** Severe delay / stop-and-go conditions.
  - **Dark Burgundy / Black:** Standstill traffic or full road closures.
- **Traffic Mode Switcher Floating Widget:**
  - Deploys at bottom-center of canvas:
  - Radio button: *Live traffic* vs *Typical traffic*.
  - When *Typical traffic* is selected: provides Day of Week dropdown and a 24-hour time slider to visualize historical rush-hour models.

#### 3. Biking Layer
- Highlights dedicated cycling infrastructure:
  - **Dark Green solid line:** Dedicated off-street paved multi-use bike trails.
  - **Light Green solid line:** Dedicated painted on-street bike lanes.
  - **Dotted Green line:** Bike-friendly shared roadways (sharrows / neighborhood greenways).
  - **Brown line:** Unpaved dirt trails.

#### 4. 3D Buildings Layer
- Enables/disables volumetric 3D extruded building geometry in WebGL canvas mode.

#### 5. Street View Coverage Layer
- Highlights all accessible roads globally with a cyan/blue stroke overlay.

#### 6. Wildfires Overlay
- Displays real-time wildfire perimeters mapped by NOAA/NASA satellites, showing active fire boundaries, evacuation alerts, and smoke plume dispersion vectors.

#### 7. Air Quality Index (AQI) Layer
- Displays continuous color-coded heatmap based on local EPA/AirNow sensors, ranging from Green ($0–50$, Good) through Yellow, Orange, Red, Purple, to Maroon ($300+$, Hazardous).

---

### 8.4 "More" Layers Configuration Modal

Clicking **"More"** opens a configuration dialog to adjust satellite labels, 3D tilt defaults, and download offline mapping areas.

---

# Chapter 9: Main Navigation Drawer (Hamburger Menu)

Activating the Hamburger Menu button (`=`) in the Omni-Box slides open the master application navigation drawer from the left edge of the viewport.

```
+--------------------------------------------------------------------+
|  [ Google Maps Logo ]                                              |
|  [ User Profile: Tyler Celotta | tyler.celotta@gmail.com v ]       |
+--------------------------------------------------------------------+
|  (Bookmark)    Saved                                               |
|  (Clock)       Recents                                             |
|  (Star)        Your contributions                                  |
|  (Radar)       Location sharing                                    |
|  (Shield)      Your data in Maps                                   |
|  ────────────────────────────────────────────────────────────────  |
|  (Share)       Share or embed map                                  |
|  (Printer)     Print                                               |
|  ────────────────────────────────────────────────────────────────  |
|  (Pin+)        Add a missing place                                 |
|  (Pencil)      Edit the map                                        |
|  (Briefcase)   Add your business                                   |
|  ────────────────────────────────────────────────────────────────  |
|  (Globe)       Language (English)                                  |
|  (Gear)        Search settings                                     |
|  (Compass)     Offline maps                                        |
|  ────────────────────────────────────────────────────────────────  |
|  (Help)        Help                                                |
|  (Message)     Send product feedback                               |
|  Terms of Service · Privacy Policy                                 |
+--------------------------------------------------------------------+
```

---

### 9.1 Drawer Container, Backdrop Dimmer & Slide Physics

- **Geometry:** Width: `320px`; Height: `100vh`; `position: fixed; top: 0; left: 0; z-index: 10; background: #ffffff; overflow-y: auto;`.
- **Entrance Animation:** `transform: translateX(0); transition: transform 250ms cubic-bezier(0.0, 0.0, 0.2, 1);` (slides in from `translateX(-100%)`).
- **Exit Animation:** `transform: translateX(-100%); transition: transform 200ms cubic-bezier(0.4, 0.0, 1, 1);`.
- **Backdrop Scrim:** Semi-transparent dark overlay covering the entire remaining viewport (`position: fixed; inset: 0; background: rgba(0,0,0, 0.5); z-index: 9; opacity: 1; transition: opacity 250ms;`). Clicking the backdrop immediately dismisses the drawer.

---

### 9.2 Drawer Header & Account Switcher

- **Branding Header:** Displays the full-color Google Maps vector wordmark logo (`width: 140px; height: 28px; margin: 16px;`).
- **Account Identification Card:**
  - Displays user avatar (`32px` circle), Full Name (*"Tyler Celotta"*), email address (*"tyler.celotta@gmail.com"*), and Google One membership badge if active.
  - Dropdown caret: Clicking expands the standard Google Account Switcher, allowing account switching or incognito session launch.

---

### 9.3 Drawer Menu Items Deep Dive

Each drawer item is constructed with height: `44px`, padding: `0 24px`, `display: flex; align-items: center; cursor: pointer; transition: background-color 150ms;`.
Hover state: `background-color: #f1f3f4;`.

#### 9.3.1 Saved Places
- **Icon:** Bookmark ribbon SVG (`#5f6368`).
- **Action:** Opens the **Saved Drawer** showcasing tabbed lists:
  - *Favorites* (Heart icons)
  - *Want to go* (Green bookmark ribbons)
  - *Starred places* (Yellow stars)
  - *Labeled* (Home and Work registered addresses)
  - *Custom Lists* (User-created lists with collaborative sharing controls).

#### 9.3.2 Recents
- **Icon:** Clock / Counter-clockwise history arrow.
- **Action:** Displays a chronological feed of recently viewed places, searches, and route calculations grouped by date (*Today*, *Yesterday*, *This week*), with an option to *"Clear all history"*.

#### 9.3.3 Your Contributions
- **Icon:** Local Guides multi-color star badge.
- **Action:** Opens the Local Guides contributor portal:
  - Contributor level, points tally, progress bar to next level.
  - Total reviews written, total photos uploaded, review view counters.
  - Pending questions to answer about visited places (*"Does Stumptown Coffee have outdoor seating?"*).

#### 9.3.4 Location Sharing
- **Icon:** Concentric signal radar / person pin SVG.
- **Action:** Displays list of family members/contacts currently sharing real-time GPS locations with user:
  - Contact avatar on map, street address, battery percentage, distance.
  - Controls to manage sharing own real-time location (duration: *1 hour*, *Until you turn this off*).

#### 9.3.5 Your Data in Maps
- **Icon:** Google Security Shield with lock.
- **Action:** Launches the Google Privacy & Security Center:
  - Toggle Location History on/off.
  - Auto-delete activity after 3, 18, or 36 months.
  - Delete past 15 minutes of Maps search history.

#### 9.3.6 Share or Embed Map (Modal Dialog)
Clicking launches a dual-tab modal (`z-index: 11; width: 520px; background: #ffffff; border-radius: 16px;`):
- **Tab 1: Send a Link:**
  - Displays shortened permalink URL (e.g., `https://maps.app.goo.gl/X9b4Z...`).
  - **"Copy Link" Button:** Copies URL to clipboard with confirmation toast.
  - Social shortcut icons: Facebook, X/Twitter, Gmail, WhatsApp.
- **Tab 2: Embed a Map:**
  - Generates a responsive HTML `<iframe>` snippet:
    `<iframe src="https://www.google.com/maps/embed?..." width="600" height="450" style="border:0;" allowfullscreen="" loading="lazy"></iframe>`
  - Size Selector Dropdown: *Small (400x300)*, *Medium (600x450)*, *Large (800x600)*, *Custom Size (Width x Height inputs)*.
  - Live interactive iframe preview box.
  - **"Copy HTML" Button:** Copies iframe code to clipboard.

#### 9.3.7 Print Functionality
- **Icon:** Printer SVG.
- **Action:** Transforms view into a high-contrast, black-and-white print-optimized layout:
  - Injects a text box at the top: *"Add a note to this printout..."*.
  - Renders vector map framing current view bounds with turn directions or POI details.
  - Invokes `window.print()` browser system dialog.

#### 9.3.8 Add a Missing Place & Edit the Map
- **Add a Missing Place:** Opens a community submission form (Name, Category, Address, Hours, Phone, Photos).
- **Edit the Map:** Sub-menu providing tools to:
  - *Add or fix a road* (Draw missing road segments, report one-way errors, road closures).
  - *Fix an address* (Correct street number coordinates).
  - *Your opinions on Maps* (Feature feedback).

#### 9.3.9 Settings, Language & Offline Maps
- **Language Selector:** Opens dialog with over 80 international language locales; switching updates all cartographic street name transliterations and interface strings.
- **Distance Units:** Forces Imperial (Miles) or Metric (Kilometers).
- **Offline Maps:** Facilitates selecting a bounding box rectangular footprint on the canvas and downloading vector tiles for offline caching.

---
*(Proceed to Chapter 10 for Canvas Direct Manipulation & Right-Click Context Menu)*


---

# Chapter 10: Canvas Direct Manipulation & Right-Click Context Menu

The mapping canvas responds to both direct pointer manipulation and contextual spatial querying via the right-click engine.

```
+----------------------------------------------------------------------------------------------------+
|                                                                                                    |
|                                [ Right-Click Point (x, y) ]                                        |
|                                +-------------------------------------------+                       |
|                                | 45.51887, -122.67931                      | [Copy Coords]         |
|                                | ───────────────────────────────────────── |                       |
|                                | (->)  Directions from here                |                       |
|                                | (<-)  Directions to here                  |                       |
|                                | (?)   What's here?                        |                       |
|                                | (Q)   Search nearby                       |                       |
|                                | (P)   Print...                            |                       |
|                                | ───────────────────────────────────────── |                       |
|                                | (+)   Add a missing place                 |                       |
|                                | (B)   Add your business                   |                       |
|                                | (!)   Report a data problem               |                       |
|                                | ───────────────────────────────────────── |                       |
|                                | (---) Measure distance                    |                       |
|                                +-------------------------------------------+                       |
|                                                                                                    |
+----------------------------------------------------------------------------------------------------+
```

---

### 10.1 Direct Canvas Gestures & Physics

The WebGL canvas captures low-level pointer events to support fluid physical movement:
1. **Left-Click Drag (Pan & Inertia):**
   - Click down captures world coordinates $(x_0, y_0)$.
   - Dragging updates camera center with 1:1 ground-plane tracking.
   - Pointer release computes velocity vector $\vec{v} = \frac{\Delta \vec{x}}{\Delta t}$ over the last 100ms, applying an exponential friction decay function ($e^{-\mu t}$) to produce natural momentum coasting.
2. **Scroll-Wheel Zoom (Focal Point Zooming):**
   - The map zooms *directly into the exact pixel coordinate* of the mouse cursor, rather than the viewport center.
   - Math: The ground coordinate directly under the mouse pointer remains invariant before and after the zoom operation:
     $$\mathbf{P}_{\text{ground}} = \mathbf{C}_0 + \mathbf{M} \cdot 2^{-z_0} = \mathbf{C}_1 + \mathbf{M} \cdot 2^{-z_1}$$
3. **Double-Click Zoom:**
   - Left Double-Click: Centers on mouse coordinate and increments zoom by $+1.0$.
   - Shift + Left Double-Click: Decrements zoom by $-1.0$.
4. **Shift + Drag Box Zoom:**
   - Holding `Shift` while dragging the left mouse button draws an animated bounding box rectangle (`border: 2px dashed #1a73e8; background: rgba(26,115,232,0.15);`).
   - Releasing snaps the camera bounds precisely to frame the drawn rectangle.
5. **Right-Click Drag / Ctrl + Drag (3D Pitch & Rotation):**
   - Vertical drag component modulates camera pitch ($\theta \in [0^{\circ}, 67.5^{\circ}]$).
   - Horizontal drag component modulates camera azimuth/heading ($\psi \in [0^{\circ}, 360^{\circ}]$).

---

### 10.2 Right-Click Context Menu Engine

Triggering a context click (`contextmenu` event) anywhere on the cartographic canvas spawns the Context Menu:
- **Geometry & Elevation:** Width: `240px`; Background: `#ffffff`; Border-radius: `8px`; Box-shadow: Level 4 (`0 4px 8px rgba(0,0,0,0.12), 0 8px 16px rgba(0,0,0,0.24)`); `z-index: 9;`.
- **Screen Boundary Clamping:**
  - If $x_{\text{click}} + \text{width} > \text{viewport width}$, menu anchors from the right edge ($x = x_{\text{click}} - \text{width}$).
  - If $y_{\text{click}} + \text{height} > \text{viewport height}$, menu flips upward ($y = y_{\text{click}} - \text{height}$).

---

### 10.3 Context Menu Actions Breakdown

1. **Latitude, Longitude Row:**
   - Displays exact geographic coordinates: e.g., `45.51887, -122.67931`.
   - Hover state: Background `#f1f3f4`.
   - Click action: Automatically writes coordinate string to system clipboard via `navigator.clipboard.writeText()` and displays a transient black snackbar toast at bottom-left: *"Coordinates copied to clipboard"*.
2. **Directions From Here:**
   - Injects current click coordinate into Routing Engine as **Origin (Waypoint A)**.
   - Opens Directions Side Panel.
3. **Directions To Here:**
   - Injects coordinate into Routing Engine as **Destination (Waypoint B)**.
4. **What's Here? (Reverse Geocoding):**
   - Executes reverse geocode lookup: `GET /maps/api/geocode/json?latlng={lat,lng}`.
   - Spawns a floating information card anchored at bottom-center of the canvas:
     - Displays street address or place name.
     - Small photo thumbnail.
     - Coordinates link.
5. **Search Nearby:**
   - Focuses Omni-Box prepopulated with latitude/longitude bounds.
6. **Print...:**
   - Opens Print preview for current view frame.
7. **Add a Missing Place:**
   - Pre-populates location pin coordinate in place creation form.
8. **Add Your Business:**
   - Routes to Google Business Profile onboarding at specified address.
9. **Report a Data Problem:**
   - Opens vector correction overlay allowing user to select erroneous road geometry, incorrect street names, or improper turn restrictions.
10. **Measure Distance:**
    - Activates the multi-point distance measurement engine.

---

### 10.4 Measure Distance Interactive Multi-Point Tool

When activated, Google Maps converts the canvas into an interactive surveyor workspace:

```
                                          (Point 2)
                                             O
                                            / \
                                           /   \   Total distance: 2,410.5 ft (734.7 m)
                                          /     \
             (Point 1 - Anchor)          /       \
                    O───────────────────O         O (Point 3)
```

#### Behavioral Architecture
- **Vertex 1 (Anchor):** Placed at the right-click coordinate. Rendered as a white circular disc (`12px` diameter) with a `2px solid #202124` border.
- **Subsequent Vertices:** Left-clicking anywhere else on the canvas drops Vertex 2, Vertex 3, etc.
- **Polyline Rendering:** Draws a solid black vector line (`2px solid #202124`) enclosed by an outer white halo casing (`4px #ffffff`) connecting vertices.
- **Dynamic Calculation Box:**
  - Floating card anchored at bottom-center of the screen (`z-index: 5`):
  - Displays: `"Total distance: 2,410.50 ft (734.72 m)"`.
  - Accompanied by a close button (`X`) to terminate measurement.
- **Vertex Manipulation:**
  - *Dragging:* Hovering over any vertex changes cursor to `move`; dragging repositions vertex and recalculates Great-Circle geodesic distance in real time.
  - *Midpoint Insertion:* Hovering over the polyline reveals a faint translucent circle; clicking inserts a new intermediate vertex allowing path routing along curving streets.
  - *Deletion:* Left-clicking an existing vertex removes it from the path.
- **Dismissal:** Right-clicking and selecting *"Clear measurement"* or pressing `Esc` restores normal canvas mode.

---

# Chapter 11: Immersive Street View & 360 Experience

Street View transitions Google Maps from an abstract cartographic model into a 3D equirectangular photographic recreation of the physical world.

```
+----------------------------------------------------------------------------------------------------+
|  [ < Back ]  1022 SW Stark St, Portland, OR                                  [See more dates v]    |
|              Image capture: Sep 2024 · ©2026 Google                          [Share] [More Options]|
+----------------------------------------------------------------------------------------------------+
|                                                                                                    |
|                                                                             [Compass Dial]         |
|                                                                             (Bearing: 274° W)      |
|                                                                                                    |
|                                                                                                    |
|                                      ▲ [Ground Chevron]                                            |
|                                                                                                    |
|                                                                                                    |
|  +-----------------------------+                                                                   |
|  | SPLIT-SCREEN 2D MAP         |                                                                   |
|  | [ Pegman Cone: > ]          |                                                                   |
|  +-----------------------------+                                            [Toggle Split Screen]  |
+----------------------------------------------------------------------------------------------------+
```

---

### 11.1 Photosphere Spherical Projection Engine

- **Projection Pipeline:** Employs WebGL shaders mapping high-resolution multi-tile panoramic photography onto the interior surface of a virtual sphere.
- **Dynamic Level of Detail (LOD):** Tiles stream progressively from low-resolution preview textures ($512\text{px}$) to ultra-high-definition multi-resolution tiles ($16384 \times 8192\text{px}$) based on focal zoom.
- **Viewport Navigation:**
  - Click-and-drag pans viewing angle across $360^{\circ}$ horizontal yaw and $\pm 90^{\circ}$ vertical pitch.
  - Mouse wheel modulates Field of View ($\text{FOV} \in [35^{\circ}, 105^{\circ}]$).

---

### 11.2 Overhead Metadata Bar & Historical Time-Machine Slider

Floating across the top-left of the Street View viewport:
- **Location Address Card:** Semi-transparent dark pill displaying exact street address and municipality.
- **Imagery Date & Copyright:** e.g., *"Image capture: Sep 2024 · ©2026 Google"*.
- **"See More Dates" Historical Slider:**
  - When historical imagery is available, displays a clock icon with dropdown:
  - Clicking deploys a chronological timeline slider revealing historical Street View sweeps dating back to 2007 (e.g., *May 2008*, *Jul 2011*, *Aug 2015*, *Oct 2019*, *Sep 2024*).
  - Selecting an earlier year re-projects the historical panorama at the exact same physical coordinates, allowing architectural and urban evolution tracking.

---

### 11.3 Canvas Ground Chevron Navigation & Cursor Depth Sensor

- **Raycasted Navigation Chevrons:** A floating white arrow chevron projects onto the road surface along available camera drive trajectories.
  - Hovering displays street name on the ground.
  - Clicking triggers an animated forward camera translation with motion blur and depth warping, transitioning smoothly to the adjacent panorama sphere.
- **Cursor Depth Sensor:** The cursor renders as a flattened oval disc hugging the 3D surface geometry (walls, building facades, road slopes) derived from LiDAR/photogrammetric depth maps. Double-clicking any physical facade animates the camera directly toward that architectural point.

---

### 11.4 Split-Screen Map Viewport with Synchronized Pegman Cone

Docked at the bottom-left corner of Street View:
- **Split-Screen Toggle Button:** Circular button with split-card icon. Clicking splits the viewport horizontally (top half Street View, bottom half 2D vector roadmap).
- **Synchronized Pegman Cone:**
  - On the 2D map, Pegman appears with an illuminated $90^{\circ}$ directional translucent beam (field-of-view flashlight cone).
  - Panning the 360 camera rotates Pegman's cone simultaneously.
  - Dragging Pegman on the 2D split map instantaneously transports the 360 camera to new coordinates.

---

### 11.5 Exit Street View Button & Transition Interpolation

- **Exit Button:** High-contrast white circular button with Left Arrow SVG (`<`) located at top-left.
- **Exit Motion:** Camera executes a reverse zoom animation: camera pulls straight upward from ground level back into the sky, transitioning smoothly into the 2D vector map layout at original altitude.

---

# Chapter 12: Accessibility, Keyboard Navigation, Performance & Master Token Reference

---

### 12.1 Keyboard Shortcuts & Focus Management Traps

Google Maps supports complete mouse-free operation via standard hotkeys:

| Key Binding | Target Scope | Functional Action |
| :--- | :--- | :--- |
| `+` / `=` | Global Canvas | Increments camera zoom level by $+1$. |
| `-` / `_` | Global Canvas | Decrements camera zoom level by $-1$. |
| `ArrowUp` | Global Canvas | Pans map camera North by $100\text{px}$. |
| `ArrowDown` | Global Canvas | Pans map camera South by $100\text{px}$. |
| `ArrowLeft` | Global Canvas | Pans map camera West by $100\text{px}$. |
| `ArrowRight` | Global Canvas | Pans map camera East by $100\text{px}$. |
| `Shift + ArrowUp` | Global Canvas | Tilts camera pitch upward ($0^{\circ} \to 45^{\circ}$). |
| `Shift + ArrowDown` | Global Canvas | Flattens camera pitch downward ($45^{\circ} \to 0^{\circ}$). |
| `Shift + ArrowLeft` | Global Canvas | Rotates camera azimuth counter-clockwise. |
| `Shift + ArrowRight` | Global Canvas | Rotates camera azimuth clockwise. |
| `/` | Global | Focuses the Omni-Box search input field. |
| `Esc` | Side Panels / Modals | Closes active dropdown, dismisses modals, clears selection. |
| `[` | Left Side Panel | Toggles side panel collapse / expand state. |
| `Tab` | DOM Overlays | Cycles through interactive buttons in strict logical DOM order. |
| `1` – `9` | Search Results Feed | Selects the corresponding numbered place result card. |

---

### 12.2 ARIA Semantics, Roles & Screen Reader Live Regions

1. **Combobox Pattern:** Omni-Box implements WAI-ARIA 1.2 Combobox with `role="combobox"`, `aria-autocomplete="list"`, `aria-expanded="true/false"`, and `aria-controls="suggestions-list"`.
2. **Carousel Region:** Filter chip bar carries `role="region"`, `roledescription="carousel"`, `aria-label="Available search options for this area"`.
3. **Feed Region:** Search results container implements `role="feed"`, `aria-busy="false"`, with place card children implementing `role="article"`.
4. **Live Regions:** Notifications and state changes are dispatched via hidden `aria-live="polite"` regions announcing dynamic updates (e.g., *"Showing results for coffee in Portland"*, *"Directions calculated: 18 minutes via I-84"*).

---

### 12.3 Responsive Breakpoints & Adaptive Layout Engine

| Viewport Category | Width Range | Layout Transformations |
| :--- | :--- | :--- |
| **Desktop Ultra-Wide** | $\ge 1440\text{px}$ | 408px Side Panel, full HUD controls visible, multi-column place reviews. |
| **Desktop Standard** | $1200\text{px} - 1439\text{px}$ | 408px Side Panel, floating HUD, single-column place details. |
| **Laptop / Compact** | $768\text{px} - 1199\text{px}$ | 360px Side Panel, compact HUD, carousel scroll chevrons active. |
| **Mobile Web / Tablet** | $< 768\text{px}$ | Transforms into a collapsible Bottom Sheet (`height: 35vh` resting, `height: 90vh` expanded). Omni-Box spans 100% width with 12px margin. Floating HUD controls reposition to upper-right. |

---

### 12.4 Performance Budget, Tile Caching & Network Telemetry

- **Tile Decoupling:** Map tiles are delivered via independent HTTP/2 and HTTP/3 edge servers with Cache-Control headers (`max-age=604800` immutable for aerial imagery).
- **GPU Texture Caching:** WebGL context maintains a LRU (Least Recently Used) texture cache bounding memory consumption under $256\text{MB}$ on standard devices.
- **Telemetry & Error Logging:** Client continuously monitors frame rate, reporting WebGL context loss (`webglcontextlost`) and network latency back to Google telemetry clusters.

---

### 12.5 Master Component & Button Quick Reference Table

Below is the authoritative, master reference matrix enumerating all primary visual buttons across Google Maps Web:

| # | Component / Button Name | Selector / DOM Signature | Dimensions | Visual Icon / Glyph | Default State Styling | Hover / Active State | Core Functional Event / Mutation |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | **Hamburger Menu** | `button[aria-label="Menu"]` | $72\text{px} \times 36\text{px}$ | 3 horizontal lines (`#5f6368`) | Transparent bg | Bg `rgba(60,64,67,0.08)` | Opens 320px Main Navigation Drawer |
| 2 | **Search Input** | `input#searchboxinput` | $246\text{px} \times 24\text{px}$ | None (Text caret) | 15px Google Sans Text, color `#1f1f1f` | Blue outline on container | Listens to debounced typing, opens suggestions |
| 3 | **Clear Search** | `button[aria-label="Clear search"]` | $36\text{px} \times 36\text{px}$ | Close cross 'X' (`#70757a`) | Circular transparent | Bg `rgba(60,64,67,0.08)` | Clears search input, restores default map state |
| 4 | **Voice Search** | `button[aria-label="Search by voice"]`| $36\text{px} \times 36\text{px}$ | Multi-color microphone | Circular transparent | Bg `rgba(60,64,67,0.08)` | Triggers Web Speech API listening modal |
| 5 | **Submit Search** | `button[aria-label="Search"]` | $48\text{px} \times 51\text{px}$ | Magnifying glass (`#5e5e5e`) | Borderless icon | Bg `rgba(60,64,67,0.08)` | Submits query, renders results feed |
| 6 | **Directions Trigger**| `button[aria-label="Directions"]` | $54\text{px} \times 48\text{px}$ | Turn arrow (`#007b8b` / `#1a73e8`) | Borderless icon | Bg `rgba(0,123,139,0.08)` | Switches Omni-Box to Routing Engine Mode |
| 7 | **Category Chips** | `[role="carousel"] button` | H: $48\text{px}$, Padding: $0$ | Material Symbols font | Transparent or white pill | Bg `#f1f3f4`, border tint | Fires bounded categorical query (`type=...`) |
| 8 | **Zoom In** | `button[aria-label="Zoom in"]` | $40\text{px} \times 40px$ | Plus '+' (`#1f1f1f`) | White card, top rounded | Bg `#f1f3f4`, active `#e8eaed` | Increments camera zoom level $+1.0$ |
| 9 | **Zoom Out** | `button[aria-label="Zoom out"]` | $40\text{px} \times 40px$ | Minus '—' (`#1f1f1f`) | White card, bottom rounded | Bg `#f1f3f4`, active `#e8eaed` | Decrements camera zoom level $-1.0$ |
| 10 | **Show Location** | `button[aria-label="Show Your Location"]` | $29\text{px} \times 29\text{px}$ | Target reticle (`#000000`) | White card, 8px radius, shadow | Bg `#f1f3f4`, turns blue | Requests GPS, centers map, draws accuracy ring |
| 11 | **Street View Pegman**| `button[aria-label*="Street View"]` | $30\text{px} \times 30\text{px}$ | Yellow Pegman figurine | White card, cursor `grab` | Torso wiggles, drag turns to blue lines | Drag-and-drop or click to enter 360 Street View |
| 12 | **3D / Compass** | `button[aria-label*="Compass"]` | $40\text{px} \times 40\text{px}$ | Red/White Needle or "3D" | White card, 8px radius | Needle rotates with heading | Toggles isometric 45° tilt or resets True North |
| 13 | **Layers Toggle** | `button[aria-label="Layers"]` | $75\text{px} \times 75\text{px}$ | Live satellite thumbnail | 2px white border, 8px radius | Expands quick hover flyout | Opens full Layers drawer (Base + Details) |
| 14 | **POI Directions** | `button[data-value="Directions"]` | $40\text{px} \times 40\text{px}$ | Curved turn arrow (`#ffffff`) | Filled blue circle `#1a73e8` | Hover `#1557b0`, active ripple | Calculates routes to POI coordinates |
| 15 | **POI Save** | `button[data-value="Save"]` | $40\text{px} \times 40\text{px}$ | Bookmark ribbon (`#1a73e8`) | White circle, 1px border | Fill `#1a73e8` when saved | Opens Saved Lists checklist modal |
| 16 | **POI Nearby** | `button[data-value="Nearby"]` | $40\text{px} \times 40\text{px}$ | Lens / Concentric pin | White circle, 1px border | Bg `#f1f3f4` | Pre-populates `near:` search query |
| 17 | **POI Send to Phone**| `button[data-value="Send to phone"]`| $40\text{px} \times 40\text{px}$ | Smartphone outline | White circle, 1px border | Bg `#f1f3f4` | Dispatches push notification, SMS, or QR code |
| 18 | **POI Share** | `button[data-value="Share"]` | $40\text{px} \times 40\text{px}$ | 3-node network fork | White circle, 1px border | Bg `#f1f3f4` | Opens Share Link & Embed Iframe modal |
| 19 | **Copy Metadata** | `button[aria-label*="Copy"]` | $32\text{px} \times 32\text{px}$ | Two overlapping sheets | Neutral icon | Bg `rgba(60,64,67,0.08)` | Copies address/phone/code to clipboard + toast |
| 20 | **Suggest an Edit** | `button[aria-label="Suggest an edit"]` | Text link / button | Pencil edit icon | Neutral text link | Underline / tint | Opens community crowdsource correction form |
| 21 | **Write a Review** | `button[aria-label="Write a review"]` | H: $36\text{px}$, Padding $16\text{px}$ | Star / Pen glyph | 1px border, 18px radius | Bg `#f8f9fa` | Spawns Google review dialog modal |
| 22 | **Swap Waypoints** | `button[aria-label*="Reverse"]` | $32\text{px} \times 32\text{px}$ | Opposing arrows (`^ v`) | Neutral circle | Rotates 180° animation | Swaps Origin $\leftrightarrow$ Destination and recalculates |
| 23 | **Add Destination** | `button[aria-label*="Add destination"]`| Text pill | Plus '+' icon | Neutral text pill | Bg `#f1f3f4` | Injects intermediate waypoint row (up to 10) |
| 24 | **Route Options** | `button[aria-label*="Route options"]` | Text link | Sliders / Cog glyph | Neutral text link | Underline | Deploys Avoid Tolls/Highways/Ferries modal |
| 25 | **Collapse Panel** | `.widget-pane-toggle-button` | $24\text{px} \times 48\text{px}$ | Chevron Left `<` / Right `>` | Half-pill docked right | Shadow elevation increase | Toggles side panel off-screen via translateX |
| 26 | **Scale Bar** | `#scale-button` | Dynamic line | Ticked boundary ruler | Gray line with text | Inverts units on click | Toggles between Imperial (ft/mi) and Metric (m/km) |
| 27 | **Measure Distance**| Context menu item | Row item | Ruler / dashed line | Context menu row | Bg `#f1f3f4` | Activates multi-point interactive surveyor tool |

---

## Conclusion & Architectural Summary

Google Maps Web achieves its world-class balance of spatial fluidity, immense data density, and effortless usability through a separation of concerns:
- A high-throughput **WebGL vector tile graphics pipeline** handling map geometry, hillshades, dynamic lighting, and label placement at 60 frames per second.
- A decoupled, accessible **DOM overlay layout** adhering strictly to Material Design 3, providing touch, keyboard, screen-reader, and mouse interactions.
- A deterministic **URL serialization engine** mapping internal application memory directly to browser address history.

This document stands as the comprehensive functional, visual, and behavioral specification for the Google Maps web client ecosystem.


---

# Appendix A: Live DOM Signature & Google Symbols Unicode Glyph Registry

Extracted directly via Chrome DevTools during live headless browser session:

### A.1 Component DOM Selectors & Verified CSS Classes
- **Omni-Box Container:** `div[role="search"].NaMBUd.e79C0e`
- **Search Form:** `form.NhWQq`
- **Search Input:** `input#searchboxinput.UGojuc.fontBodyMedium.EmSKud.lpggsf` (`role="combobox"`, `aria-haspopup="grid"`)
- **Hamburger Button:** `button[aria-label="Menu"].wR3cXd`
- **Search Submit Button:** `button[aria-label="Search"].mL3xi`
- **Directions Trigger Button:** `button[aria-label="Directions"].hArJGc.vF7Cdb`
- **Category Carousel Bar:** `div.fp2VUc[role="region"][aria-label="Available search options for this area"][roledescription="carousel"]`
- **Category Chips:** `button.e2moi`
- **Suggestions Dropdown Grid:** `div.fontBodyMedium.DAdBuc.kA9KIf[role="grid"]`
- **Results Feed Container:** `div[role="feed"].m6QErb.DxyBCb`
- **Result Item Card:** `div.Nv2PK.THOPZb`
- **POI Heading H1:** `h1.DUwDvf`
- **POI Action Buttons:** `button.S9kvJb` / `button.g88MCb`
- **Metadata Copy Buttons:** `button.mWUh3d` / `button.S9kvJb`
- **Zoom In Button:** `button[aria-label="Zoom in"].rM8v5b.FpkVFf`
- **Zoom Out Button:** `button[aria-label="Zoom out"]`
- **Show Location Button:** `button[aria-label="Show Your Location"].Zf54rc.waIsr`
- **Street View Pegman:** `button[aria-label="Browse Street View images"].sHj5c.a8QCmb` (`cursor: grab`)
- **Layers Switcher Button:** `button[aria-label="Layers"].yHc72.qk5Wte`
- **Settings Drawer Container:** `div[role="menu"][aria-label="Settings"].y77oba`
- **Context Menu Popover:** `div[role="menu"][orientation="vertical"]`
- **Distance Measure Banner:** `div.widget-pane` with heading "Measure distance"

### A.2 Official Google Symbols & Material Font Glyph Registry
Google Maps renders its vector iconography via the custom `google-symbols` icon font. Below are the verified Unicode codepoints utilized by the interface:

| Glyph Codepoint | Icon Semantic | Component Location |
| :--- | :--- | :--- |
| `\ue5d2` | Hamburger Menu (3 Bars) | Omni-Box Top-Left |
| `\ue8b6` | Magnifying Glass | Search Input Submit & Suggestions |
| `\ue52e` | Diamond Turn-Right Arrow | Directions Buttons (Omni-box & POI) |
| `\ue5cd` | Close Cross 'X' | Clear Search, Modals, Drawer Close |
| `\ue866` | Ribbon Bookmark | Save Place & Saved Drawer Menu |
| `\ue8b5` | Clock Counter-Clockwise | Recent History Searches |
| `\ue56c` | Fork & Knife | Restaurants Filter Chip |
| `\ue53a` | Bed | Hotels Filter Chip |
| `\ue412` | Camera / Landmark | Things to do Filter Chip |
| `\uea36` | Classical Temple Columns | Museums Filter Chip |
| `\ue535` | Transit Train / Bus | Transit Filter Chip & Layer |
| `\ue550` | Rx Mortar & Pestle / Cross | Pharmacies Filter Chip |
| `\ue573` | ATM Dollar Dispenser | ATMs Filter Chip |
| `\ue531` | Automobile Front | Driving Routing Mode |
| `\ue570` | Bus / Commuter Rail | Transit Routing Mode |
| `\ue536` | Pedestrian Walking | Walking Routing Mode |
| `\ue52f` | Bicycle | Cycling Routing Mode |
| `\ue539` | Airplane | Flight Routing Mode |
| `\ue5d5` | Vertical Opposing Arrows | Reverse Origin $\leftrightarrow$ Destination |
| `\ue55c` | Target Crosshair | Show Your Location Button |
| `\uf628` | Sparkle Gemini AI | "Ask Maps" Generative Assistant |
| `\ue91f` | Location Person Beacon | Location Sharing Menu |
| `\ue922` | Timeline Compass Calendar | Your Timeline Menu |
| `\uf650` | Security Shield Lock | Your Data in Maps Menu |
| `\ue157` | Link Chain Nodes | Share or Embed Map Modal |
| `\ue8ad` | Desktop Printer | Print Map Action |
| `\ue8d2` | Globe with Gridlines | Language Selection Menu |
| `\ue0c8` | Red Location Pin | Address Metadata Row |
| `\ue14d` | Two Overlapping Sheets | Copy to Clipboard Button |
| `\ue80b` | Globe with Meridian | External Website Link |
| `\ue0b0` | Telephone Handset | Phone Number Click-to-Call |
| `\uf186` | Plus Code Crosshair | Plus Code Geohash Row |
| `\ue3c9` | Pencil Edit | Suggest an Edit Link |
| `\ue560` | Star / Pen | Write a Review Button |
| `\uf05f` | Concentric Lens Pin | Search Nearby Action Button |
| `\ue702` | Smartphone | Send to Phone Action Button |
| `\ue80d` | 3-Node Connected Network | Share Link Action Button |

---
*(End of Appendix A)*
