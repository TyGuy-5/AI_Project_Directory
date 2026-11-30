# iPhone Sensor Hub

A single-file, Apple HIG-compliant SwiftUI hardware telemetry & scientific instrument dashboard built for **iPhone 15 Pro** (targeting **iOS 17.0+** and optimized for **iOS 18.6.2+**). **iPhone Sensor Hub** combines real-time hardware sensors, live DSP analyzers, an interactive celestial star map, persistent local data logging with finger-scrubbing plots, and a customizable widget layout.

---

## Highlights & Interface Design

* **Self-Contained Architecture:** Everything lives inside one SwiftUI source file (`iPhoneSensorHubApp.swift`) with zero third-party dependencies, paired with a custom 1024×1024 vector App Icon (`AppIcon.svg`) and a built-in **1024×1024 PNG App Icon Exporter** in the top-left menu.
* **Apple HIG Compliant Dark UI:**
  * Minimum `$44\text{ pt} \times 44\text{ pt}$` touch targets across all buttons, menus, and controls.
  * Minimum `$11\text{ pt}$` high-contrast monospaced/system typography with tabular digits.
  * Undistorted native aspect-ratio rendering for LiDAR depth bitmaps.
* **Customizable Widget Dashboard & Three-Dot Info Menus:**
  * Drag-and-reorder widgets, toggle sensors On/Off, switch cards between **Full** and **Mini**, or apply one-tap **Layout Presets** (*All Sensors*, *Field & Navigation*, *Hardware Lab*, *Low Power Essentials*).
  * Every widget's **`...` drop-down menu** includes an **About This Sensor** info sheet detailing what it measures, the underlying iPhone hardware/framework, and pro usage tips.
* **Interactive Local CSV / JSON Data Viewer:**
  * Open from the top-left menu, the IMU card, the Acoustic FFT card, or the Black-Box Logger.
  * Reads saved logs from `Documents/SensorLogs/` or imports external `.csv`/`.json` files from the iOS Files app.
  * Pick any numeric column for the Y-axis, view Min/Mean/Max/Span statistics, and **scrub across the Data vs. Time graph with your finger** to inspect exact values for every column at any timestamp.

---

## Sensor & Instrument Modules

### 1. Atomic Time, Solar & Lunar Astronomy
* **SNTP Atomic Clock:** UDP sync against `time.apple.com` with Stratum level, clock drift ($\text{ms}$), RTT latency, and `$20\text{ Hz}$` monotonic local/UTC display.
* **Solar & Moon Phase Telemetry:** Computes real-time **Solar Elevation**, **Azimuth**, and **Sky Phase**, plus **Moon Phase** name, visual phase symbol, **Illumination %**, **Lunar Age (days)**, and live **Moon Azimuth & Elevation**.

### 2. Interactive Star Map & Celestial Sky
* Dedicated widget card launching a full-screen live planetarium (`StarMapView`).
* Fuses **GPS coordinates**, **Atomic Local Sidereal Time**, and CoreMotion's gimbal-lock-free **3D Rotation Matrix** so pointing the back of your iPhone at the sky projects **55 real bright J2000 stars**, **8 major constellations** (Big Dipper, Orion, Cassiopeia, Cygnus, Leo, Pegasus, Gemini, Scorpius), the **Sun**, the **Moon**, and a cardinal **Horizon Line**.
* Includes a center target-identification reticle, toggles for constellation lines/labels, and a **Manual Drag Mode** for indoor/Simulator exploration.

### 3. Power, PMU Wattage & Thermals
* Dynamic `IOKit` (`AppleSmartBattery`) & `IOHID` PMU probing with automatic iOS 18+ hardware-calibrated `$5\%$`-step wattage estimation, live wattage sparkline, and thermal tier tracking.

### 4. Optical, LiDAR & TrueDepth Hub
* **LiDAR Depth Bitmap (`ARKit`):** Float32 depth heatmap with center reticle, nearest/farthest bounds, ambient lumens, **Kelvin**, **Mireds** ($\text{MK}^{-1}$), and spectrum classification.
* **4-Lens Photometer Sweep & Dual MultiCam (`AVFoundation`):** Measures **Lux**, **Foot-Candles ($\text{fc}$)**, **$EV_{100}$**, **ISO**, shutter speed, **Kelvin**, **Green/Magenta Tint**, **Mireds ($\text{MK}^{-1}$)**, **RGB white-balance gains**, and a live color-temperature swatch across Main, Ultra Wide, Telephoto, and Front TrueDepth lenses.
* **TrueDepth Front Face Mode:** Mirror-corrected **Left Eye / Right Eye** blink & squint tracking, eye-to-screen distance ($\text{mm}$ / $\text{cm}$), and corrected X/Y gaze vector.

### 5. Dual-Frequency GNSS, Compass & Sky Alignment
* 6-decimal Latitude/Longitude, MSL Altitude, H/V Accuracy, Ground Speed, True/Magnetic North heading, and solar azimuth alignment banner.

### 6. 9-Axis IMU, EMF Detector, Barometer & 10 Hz Data Collector
* `$20\text{ Hz}$` fused 9-axis IMU, magnetometer EMF spike detector, barometer, relative altitude, pedometer, and a 3-channel live oscilloscope (*Seismograph*, *EMF*, *Barometer*).
* Built-in **Record IMU (10 Hz)** button saves `.csv` and `.json` telemetry locally with one-tap access to the finger-scrubbing **Data Viewer**.

### 7. AirPods / Headphone Spatial IMU
* Independent 9-axis head orientation (Pitch, Roll, Yaw, Head Acceleration) and relative yaw comparison vs. iPhone via `CMHeadphoneMotionManager`.

### 8. Acoustic 48-Band FFT, Lock-In Amplifier, Instrument Tuner & 10 Hz Logger
* **4096-Point High-Resolution FFT:** 48 logarithmic frequency bands with decaying **Peak-Hold Markers**, **Top 3 Harmonic Peaks** (parabolic bin interpolation for sub-Hz accuracy), **Spectral Centroid**, and rolling **dB SPL History**.
* **Digital Quadrature Lock-In Amplifier:** Real-time dual-phase demodulator with adjustable reference frequency (`40–4000 Hz`, quick `60 Hz`/`440 Hz`/`1000 Hz` presets, and **Lock Peak**), adjustable low-pass time constant ($\tau$), live **Phasor Polar Scope** ($X, Y$), magnitude ($\text{dBFS}$), phase ($\theta$), and rolling amplitude graph.
* **Chromatic & Musical Instrument Tuner:** Precision `$-50\text{¢}$` to `$+50\text{¢}$` needle gauge with green `±5¢` IN TUNE indicator, A4 calibration (`432`/`440`/`442 Hz`), and target string presets for **Chromatic**, **Guitar**, **Bass**, and **Ukulele**.
* **Audio Route Inspector & 10 Hz Logger:** Active input/output ports, volume/sample rate, plus **Record Audio (10 Hz)** saving `.csv` & `.json` straight to the **Local Data Viewer**.

### 9. Taptic Engine Resonance Lab (Expanded)
* **Transient Pulse**, **Continuous Real-Time Drive** (live dynamic intensity & sharpness modulation), and **Configurable Resonance Sweep** (`0.5s–5.0s`) with automatic closed-loop **Peak Accelerometer Resonance** detection (records peak $g$ and matching Sharpness %).
* **Calibrated Pattern Bank** (*Heartbeat*, *Double Click*, *Morse SOS*, *Geiger Burst*, *Torque Ramp*) and a live **40–200 BPM Haptic Metronome**, paired with the live chassis vibration graph.

### 10. Per-Core CPU, Live Network Speedometer & ProMotion Hz
* Live 6-core A17 Pro CPU load bars, real-time BSD Download/Upload throughput ($\text{KB/s}$ / $\text{MB/s}$) with sparkline, live `CADisplayLink` ProMotion refresh rate ($\text{Hz}$), RAM usage, system uptime, storage, and brightness.

### 11. Radios, Local Station Scanner, BLE 5.3 & Bonjour Radar
* **Local Radio Station Scanner:** Uses your live GPS coordinates & reverse geocoding to discover nearby FM/AM broadcast stations via the open Radio Browser network and streams them live via `AVPlayer` *(honestly labeled as IP broadcast discovery since iPhones contain no physical FM RF receiver chip)*.
* **Bluetooth 5.3 Scanner**, **Local Bonjour/Matter/Thread Radar**, and opt-in **Infrared Proximity Test**.

---

## Adding the App Icon in Xcode

1. **Fastest way (from inside your running app):** Open the top-left menu $\rightarrow$ **Export 1024×1024 App Icon PNG** $\rightarrow$ AirDrop `AppIcon-1024.png` to your Mac. *(Or convert `AppIcon.svg` to a 1024×1024 PNG.)*
2. In Xcode, click **`Assets`** in the left sidebar $\rightarrow$ click **`AppIcon`**.
3. Drag **`AppIcon-1024.png`** into the single **1024×1024** iOS App Icon slot and press **`⌘R`** to reinstall on your iPhone!
