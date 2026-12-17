# J.A.R.V.I.S. — Offline iOS Edition (iPhone 15 Pro / iOS 18.6)

A **100% offline**, zero-cloud SwiftUI & Apple Neural Engine adaptation of J.A.R.V.I.S. tailored specifically for **Tyler Celotta's iPhone 15 Pro (iOS 18.6)**.

---

## Key Offline Subsystems

1. **On-Device Neural Brain & Semantic Memory (`NaturalLanguage`):**
   - Grounded to Tyler Celotta via `context.md` (stored in `Files ▸ On My iPhone ▸ J.A.R.V.I.S.`).
   - Uses Apple's on-device `NLEmbedding` and `NLTagger` for fuzzy memory recall, semantic note search, sentiment awareness, and autonomous tool routing.

2. **Tactical Vision Sensor HUD (`AVFoundation` + `Vision`):**
   - **Real-Time Optical Motion Tracking:** Luminance delta analysis isolates movement and draws live targeting brackets (`MOTION Δ X%`).
   - **Real-Time Facial Recognition Reticle:** Neural Engine `VNDetectFaceRectanglesRequest` tracks faces with rotating Stark arc reticles (`TYLER CELOTTA // ALPHA-1`), plus snapshot enrollment (`ENROLL FACE`).
   - **On-Device Object Classification & OCR:** Uses `VNClassifyImageRequest` and `VNRecognizeTextRequest` offline to identify objects and read text on screens or signs.

3. **Hardware Biometrics & Inertial Sensors:**
   - **TrueDepth Face ID (`LocalAuthentication`):** Authenticates ALPHA-1 operator clearance via `/face verify`.
   - **CoreMotion Telemetry (`CMMotionManager`):** Live 3-axis accelerometer, gyroscope, and attitude telemetry via `/motion`.
   - **Device Diagnostics (`/diag`, `/sysinfo`, `/briefing`):** Battery, thermal state, RAM footprint, free storage, and speech/TTS readiness.

4. **100% Offline Voice & British Vocal Synthesis:**
   - **On-Device Dictation (`SFSpeechRecognizer`):** Configured with `requiresOnDeviceRecognition = true` for Airplane-Mode speech recognition, Push-to-Talk, and Continuous Hands-Free Wake-Word (`"Jarvis"` / `"Hey Jarvis"`).
   - **British Vocal Output (`AVSpeechSynthesizer`):** Uses `en-GB` (Daniel) speech synthesis paired with synthesized HUD sound effects (`AVAudioEngine`) and Taptic Engine haptics.

5. **Workspace & Code Tools (Files App Integrated):**
   - `/write`, `/read`, `/ls`, `/mv`, `/mkdir` inside `On My iPhone ▸ J.A.R.V.I.S. ▸ JARVIS ▸ workspace`.
   - `/debug` static delimiter, quote, and JSON validator.
   - `/calc` safe scientific expression evaluator.
   - `/timer` countdown timers with local push banners, HUD chimes, and voice alerts.

---

## Deploying to Your iPhone 15 Pro (iOS 18.6)

1. Open `JARVIS.xcodeproj` in **Xcode**:
   ```bash
   open /Users/tylercelotta/Desktop/AI_Project_Directory/Assistant/jarvis-ios/JARVIS.xcodeproj
   ```
2. Select the **JARVIS** target ▸ **Signing & Capabilities**.
3. Under **Team**, choose your Apple ID (Personal Team works fine; you may update Bundle Identifier from `com.tylercelotta.jarvis` if needed).
4. Connect your **iPhone 15 Pro (iOS 18.6)** via USB-C and select it as the run destination.
5. Press **⌘R (Run)**. Trust your developer certificate on iPhone under *Settings ▸ General ▸ VPN & Device Management* if prompted.
