# iPhone Sensor Hub

A single-file, Apple HIG-compliant SwiftUI hardware telemetry dashboard built for **iPhone 15 Pro** (targeting **iOS 17.0+** and optimized for **iOS 18.6.2+**). **iPhone Sensor Hub** exposes real-time readouts, live scrolling oscilloscope charts, depth bitmaps, and synchronized black-box logging across virtually every accessible sensor and subsystem on your iPhone.

---

## Highlights & Interface Design

* **Self-Contained Architecture:** Everything lives inside one SwiftUI source file (`iPhoneSensorHubApp.swift`) with zero third-party dependencies.
* **Apple HIG Compliant Dark UI:**
  * Minimum `$44\text{ pt} \times 44\text{ pt}$` touch targets across all buttons, menus, and controls.
  * Minimum `$11\text{ pt}$` high-contrast monospaced/system typography with tabular digits.
  * Single-column, full-width responsive layout requiring zero horizontal scrolling or zooming.
  * Undistorted native aspect-ratio rendering for LiDAR depth bitmaps.
* **Customizable Widget Dashboard (Auto-Saved):**
  * Open **Customize Widgets** (via the top-right slider icon or top-left menu) to **drag-and-reorder** sensors into any order, toggle individual widgets On/Off, or switch any card between **Full** and **Mini** compact modes.
  * Every widget card features a quick **`...` action menu** to expand/compact, move up/down, or hide the widget directly.
  * Includes four one-tap **Layout Presets**: *All Sensors*, *Field & Navigation*, *Hardware Lab*, and *Low Power Essentials*.
  * All layout preferences persist automatically via `UserDefaults`.
* **Live Status Header & Master Controls:**
  * Top summary strip displays live **Thermal Tier**, **Average CPU Load**, **Live ProMotion Refresh Rate ($\text{Hz}$)**, and a quick **Log / REC** button.
  * One-tap master **Pause / Resume All Sensors** control in the toolbar to manage battery and thermals instantly.

---

## Sensor & Diagnostic Modules

### 1. Atomic Time & Solar Astronomy
* **SNTP Atomic Clock:** Queries `time.apple.com` over UDP (port `123`) to measure Stratum level, exact local clock drift ($\text{ms}$), and round-trip latency ($\text{ms}$).
* **Monotonic Sub-Millisecond Tracking:** Anchors the NTP offset to `CACurrentMediaTime()` so the dashboard displays smooth `$20\text{ Hz}$` local (`HH:mm:ss.SSS`) and UTC time without continuous network polling.
* **Offline Solar Astronomy:** Computes real-time **Solar Elevation**, **Solar Azimuth**, and **Sky Phase** (*Daylight*, *Golden Hour*, *Civil/Nautical/Astronomical Twilight*, *Night*) purely from live GPS coordinates and atomic time using NOAA orbital equations.

### 2. Power, PMU Wattage & Thermals
* **Dynamic Private PMU Probing (Option B):** Dynamically probes `IOKit` (`AppleSmartBattery` / `IOPMPowerSource`) for live battery voltage ($\text{V}$), instant current ($\text{mA}$), net wattage ($\text{W}$), battery temperature ($^\circ\text{C}$), cycle count, battery health percentage, and USB-C adapter wattage, plus `IOHIDEventSystem` PMU thermal sensors.
* **iOS 18+ Hybrid Sandbox Fallback:** Automatically detects your exact iPhone model and rated battery Watt-hours via `utsname` (e.g., `$12.70\text{ Wh}$` on iPhone 15 Pro, `$17.32\text{ Wh}$` on iPhone 15 Pro Max), tracks the `$5\%$` battery-step timer, computes a live upper-bound wattage ceiling (`< X.X W`), locks in average wattage and estimated time remaining on each step tick, and recalibrates automatically when you plug or unplug a charger.
* **Live Wattage Curve:** Plots a rolling oscilloscope sparkline of net power ($\text{W}$) alongside battery state, Low Power Mode, and `ProcessInfo.ThermalState`.

### 3. Optical, LiDAR & TrueDepth Hub
Groups mutually exclusive camera pipelines behind a single mode menu (**LiDAR**, **4-Lens Lux**, **Dual Live**, **TrueDepth**, **Off**) to avoid hardware session contention:
* **LiDAR Depth Bitmap (`ARKit`):** Streams the iPhone 15 Pro's Float32 scene depth map (`smoothedSceneDepth` / `sceneDepth`) rendered through a custom Turbo heatmap colormap at `$15\text{ fps}$`, complete with a center crosshair displaying exact target distance in meters and millimeters, nearest/farthest bounds, depth buffer resolution, and ARKit ambient light (lumens & Kelvin).
* **4-Lens Lux Photometer Sweep (`AVFoundation`):** Automatically cycles across **Main (24mm)**, **Ultra Wide (13mm)**, **Telephoto (77mm)**, and **Front TrueDepth**, computing live exposure value and approximate scene illuminance from each lens's aperture ($N$), shutter duration ($t$), ISO ($S$), and exposure target offset:
$$EV_{100} = \log_2\left(\frac{N^2}{t}\right) - \log_2\left(\frac{S}{100}\right)$$
$$E_{\text{lux}} \approx 2.5 \times 2^{EV_{100}}$$
  Also reports per-lens ISO, shutter speed, f-stop, and white balance color temperature (Kelvin).
* **Dual Live MultiCam (`AVCaptureMultiCamSession`):** Simultaneously meters Rear Main (24mm) and Front TrueDepth lenses in real time.
* **TrueDepth Front Face Mode (`ARFaceTrackingConfiguration`):** Uses the front infrared dot projector to measure live **eye-to-screen distance** ($\text{mm}$ / $\text{cm}$), face lock state, 3D gaze vector, ambient Kelvin, and 6 live facial blendshape meters (*Left Blink*, *Right Blink*, *Jaw Open*, *Smile*, *Brow Raise*, *Eye Squint*).

### 4. Dual-Frequency GNSS, Compass & Sky Alignment
* Engages `CoreLocation` at `kCLLocationAccuracyBestForNavigation` for 6-decimal Latitude & Longitude, Altitude (MSL), Horizontal & Vertical Accuracy ($\pm\text{m}$), Ground Speed ($\text{m/s}$), True North heading, and Magnetic North heading.
* **Solar Alignment Indicator:** Compares your live True North heading against the calculated Sun Azimuth and alerts you when your iPhone is aimed within `$12^\circ$` of the Sun.

### 5. 9-Axis IMU, EMF Detector & Barometer
* **Fused Motion (`CoreMotion`):** Streams `$20\text{ Hz}$` total $g$-force, 3-axis acceleration ($x, y, z$), chassis user vibration ($g$), and Roll / Pitch / Yaw attitude ($^\circ$).
* **Magnetometer & EMF Alert:** Measures 3-axis magnetic flux magnitude ($\mu\text{T}$) with a live **HIGH SPIKE** alert when fields exceed `$120\ \mu\text{T}$`.
* **Barometer & Pedometer:** Reads live atmospheric pressure ($\text{hPa}$), relative altitude ($\text{m}$), absolute altitude, and session step counts.
* **3-Channel Live Oscilloscope:** Switchable sparkline graph displaying **Seismograph ($g$)**, **Magnetometer EMF ($\mu\text{T}$)**, or **Barometric Pressure Trend ($\text{hPa}$)**.

### 6. AirPods / Headphone Spatial IMU
* Uses `CMHeadphoneMotionManager` to stream a second, independent 9-axis IMU from paired AirPods Pro, AirPods Max, AirPods (3rd gen+), or supported Beats.
* Displays live Head Pitch, Roll, Yaw, Head Acceleration ($g$), and **Relative Yaw vs. iPhone** angle comparison.

### 7. Acoustic 24-Band FFT & Audio Route Inspector
* **Real-Time Spectrum Analyzer:** Uses `AVAudioEngine` and Apple's `Accelerate` (`vDSP`) framework to run a `$1024$`-point Hann-windowed FFT, rendering a live 24-band logarithmic frequency bar graph.
* **Loudness & History:** Measures RMS level ($\text{dBFS}$), peak frequency ($\text{Hz}$), estimated Sound Pressure Level ($\text{dB SPL}$), and a rolling **SPL History** sparkline.
* **Audio Hardware Route Inspector:** Displays active input port, output port, system output volume percentage, and active sample rate ($\text{kHz}$).

### 8. Taptic Engine Resonance Lab
* Powered by `CoreHaptics` (`CHHapticEngine`) with adjustable **Intensity** (`$10\%\text{--}100\%$`) and **Sharpness** (`$0\%\text{--}100\%$`) sliders.
* **Fire Pulse:** Triggers a calibrated transient haptic impulse.
* **1.4s Sweep:** Runs a continuous sharpness curve sweep across the Taptic Engine.
* **Closed-Loop Vibration Graph:** Displays the live accelerometer seismograph sparkline directly below the controls so you can watch the physical vibration wave propagate through the titanium chassis.

### 9. Per-Core CPU, Live Network Speedometer & ProMotion Hz
* **Per-Core CPU Load:** Queries Darwin `host_processor_info` (`PROCESSOR_CPU_LOAD_INFO`) to render live individual bar meters for all 6 A17 Pro cores alongside overall average CPU usage.
* **Live Network Bandwidth Speedometer:** Reads BSD `getifaddrs()` byte counters (`ifi_ibytes` / `ifi_obytes`) every second to compute real-time **Download** and **Upload** throughput ($\text{KB/s}$ or $\text{MB/s}$) with a live download sparkline.
* **Real-Time ProMotion Monitor:** Uses `CADisplayLink` to measure the actual live OLED refresh rate ($\text{Hz}$) compared to the panel's maximum (`$120\text{ Hz}$`).
* **System Health:** Reports system RAM used vs. total (`host_statistics64`), app physical memory footprint (`task_vm_info`), system uptime, free/total storage ($\text{GB}$), and screen brightness percentage.

### 10. Radios, BLE 5.3 Scanner, Local Bonjour Radar & Proximity
* **Network & Cellular:** Displays active interface (`Wi-Fi`, `Cellular`, `USB-C Ethernet`), connection state, local IPv4 address, and active cellular radio tech (`5G Standalone`, `5G NR NSA`, `4G LTE`).
* **Bluetooth 5.3 Scanner (`CoreBluetooth`):** On-demand discovery of nearby BLE peripherals sorted by live RSSI signal strength ($\text{dBm}$) with automatic pruning of stale devices.
* **Local Network Bonjour / Matter / Thread Radar (`NWBrowser`):** Passively scans your local subnet for **AirPlay** (`_airplay._tcp`), **HomeKit** (`_hap._tcp`), **Matter** (`_matter._tcp`), **Thread** (`_meshcop._udp`), and **SSH** (`_ssh._tcp`) services.
* **Opt-In Proximity Sensor Test:** Explicitly disabled by default (to prevent unintended OLED screen blackouts); toggle on to test infrared earpiece object detection.

### 11. Black-Box Telemetry Recorder (CSV & JSON Export)
* Accessible from the top-left menu or the top status strip's **Log / REC** pill.
* Records synchronized `$2\text{ Hz}$` multi-sensor snapshots capturing **19 columns** per row: Atomic ISO-8601 timestamp, clock offset, battery %, net watts, latitude, longitude, altitude, speed, heading, total $g$, vibration $g$, magnetic field ($\mu\text{T}$), pressure ($\text{hPa}$), LiDAR center distance, Main camera Lux, est. SPL, CPU %, network download ($\text{KB/s}$), and live ProMotion Hz.
* Exports immediately via native iOS `ShareLink` to **CSV** (`.csv`) or pretty-printed **JSON** (`.json`) for AirDrop, Files, Python, or spreadsheet analysis.

---

## Setup & Installation (Xcode)

### Prerequisites
* **Hardware:** iPhone 15 Pro / 15 Pro Max recommended (works on other iOS 17+ iPhones with automatic fallbacks for LiDAR/MultiCam).
* **Software:** Xcode 16.4+ (or Xcode 26) and iOS 17.0+ (**Minimum Deployments** set to `iOS 17.0` or `iOS 18.0` under Target $\rightarrow$ **General**).
* **Signing:** Select your personal Apple ID under Target $\rightarrow$ **Signing & Capabilities** $\rightarrow$ **Team** (no paid Apple Developer account required).
* **On-Device:** Enable **Settings $\rightarrow$ Privacy & Security $\rightarrow$ Developer Mode** on your iPhone.

### Required Privacy Keys (`Info.plist` or Build Settings)
Add these six usage descriptions under your Target's **Info** tab (or as `INFOPLIST_KEY_*` User-Defined Build Settings):

| Privacy Key | Purpose |
| :--- | :--- |
| `NSLocationWhenInUseUsageDescription` | Dual-frequency GPS coordinates, altitude, speed, compass heading, and solar alignment. |
| `NSCameraUsageDescription` | Live LiDAR depth bitmaps, 4-lens Lux photometry, Dual MultiCam, and TrueDepth face tracking. |
| `NSMicrophoneUsageDescription` | Real-time loudness ($\text{dBFS}$ / $\text{dB SPL}$) and 24-band FFT spectrum analysis. |
| `NSMotionUsageDescription` | Barometric pressure, relative altitude, pedometer, and AirPods spatial IMU. |
| `NSBluetoothAlwaysUsageDescription` | Nearby Bluetooth 5.3 peripheral scanning and RSSI signal measurement. |
| `NSLocalNetworkUsageDescription` | Local network Bonjour, AirPlay, HomeKit, Matter, and Thread service discovery. |

---

## Platform Notes & Known Limits

* **iOS 18+ Sandbox & PMU Wattage:** On iOS 18 (including iOS 18.6.2), Apple restricts on-device `IOKit`/`IOHID` battery reads for standard Xcode builds. The Power card automatically detects this and switches to its hardware-calibrated `$5\%$`-step wattage estimator without crashing or losing functionality.
* **iOS Simulator / Mac Testing:** Atomic Time, Acoustic FFT, Network Throughput, CPU/RAM/Storage, Bonjour Radar, and UI/Widget customization run live on Mac/Simulator. Physical-only sensors (LiDAR, 4-lens cameras, IMU, Barometer, BLE, Taptic Engine) gracefully display fallback states until deployed to a physical iPhone.
