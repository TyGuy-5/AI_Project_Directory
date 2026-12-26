# J.A.R.V.I.S. — iOS Edition (iPhone 15 Pro / iOS 18.6)

A **100% offline-capable** native SwiftUI & Apple Neural Engine app for **iPhone 15 Pro (iOS 18.6, `arm64`)**, enhanced with on-device safety redaction/audit/confirmations, offline recurring routines, `SKILL.md` skills, on-device MLX-Swift LLM inference, and an optional authenticated **Companion Link** to macOS J.A.R.V.I.S.

---

## 1. HUD Tabs (7 Views)

1. **`TERMINAL`**: Arc Reactor core, streaming/offline chat, quick-command strip, Push-to-Talk & wake-word (`"Jarvis"` / `"Hey Jarvis"`) voice bar.
2. **`PROJECTS`**: Multi-project conversation threads and workspace sessions.
3. **`FILES`**: On-device file browser/editor inside `On My iPhone ▸ J.A.R.V.I.S. ▸ JARVIS ▸ workspace` (deletions gated by `SafetyGuard`).
4. **`OPS`**: Operations Hub with pending safety confirmation banner, system vitals, Companion Link controls, quick actions, offline **Routine Scheduler**, Voicebox/AVSpeech controls, countdown timers, **Safety Audit Log**, diagnostics, and searchable command directory.
5. **`VISION`**: Live `AVFoundation` camera HUD with optical motion delta brackets, Vision face detection reticles (`TYLER CELOTTA // ALPHA-1`), object classification, and OCR.
6. **`SENSORS`**: 17 core + 34 expansion hardware sensor plugins (`CoreMotion`, GNSS, LiDAR, BLE, UWB/NearbyInteraction, NFC, Barometer, Audio FFT, LAN/Bonjour).
7. **`DOSSIER`**: Companion Link pairing card, installed `SKILL.md` catalog, on-device MLX-Swift model loader (`Llama 3.2 1B/3B`, `Qwen 2.5 1.5B`), Face ID operator verification, `context.md` dossier editor, and persistent notes.

---

## 2. Core & Integrated Subsystems (`jarvis-ios/JARVIS/`)

- **`OfflineBrain` & `LocalLLMService` (`Core/OfflineBrain.swift`, `Core/LocalLLMService.swift`)**:
  - Works 100% offline via Apple `NaturalLanguage` (`NLEmbedding` + `NLTagger`) and optional 4-bit quantized MLX-Swift models (`#if canImport(MLXLLM) && canImport(MLXLMCommon)`) running on the A17 Pro Metal GPU once cached.
- **`SafetyGuard` (`Core/SafetyGuard.swift`)**:
  - Redacts API keys, JWTs, PEM private keys, OTPs, labeled secrets, and Luhn-valid card numbers before logging or sending companion chat requests.
  - Persists a capped audit log (500 entries) to `Documents/JARVIS/safety_audit.json` (`/audit`).
  - Enforces TTL-bounded (`120s`) `pendingConfirmation` prompts on destructive actions (`/delnote`, file deletions in `FilesWorkspaceView`) resolved via `/confirm`, `/cancel`, natural `"yes"`/`"no"`, or the `OPS` tab banner.
- **`CompanionLinkService` (`Core/CompanionLinkService.swift`)**:
  - Optional authenticated bridge (`/companion`) to the macOS Web HUD (`jarvis/web/app.py`) using `X-Jarvis-Phone` header (`phone.key`), syncing `/api/health`, `/api/tools`, `/api/schedule`, `/api/chat`, and `/api/confirm`.
  - **Automatic Offline Fallback**: Whenever the Mac server is unpaired or unreachable, chat and tools transparently fall back to `OfflineBrain` / `LocalLLMService` with zero interruption.
  - **iOS ATS Security Rule**: `Info.plist` enables only `NSAllowsLocalNetworking`. Local LAN/mDNS hosts (`localhost`, `127.0.0.1`, `*.local`, RFC1918 `10/8`, `172.16/12`, `192.168/16`) may use `http://`, while remote hosts and Tailscale CGNAT addresses (`100.64.0.0/10` / `*.ts.net`) **must** use `https://`. Plain `http://` to Tailscale/remote hosts is rejected with guidance to run `tailscale serve`.
- **`RoutineScheduler` (`Core/RoutineScheduler.swift`)**:
  - Offline recurring (`interval`, `daily`) and `once` routines persisted to `Documents/JARVIS/routines.json`, managed via `/routine [list|add|toggle|run|remove]` or the `OPS` tab.
- **`SkillCatalog` (`Core/SkillCatalog.swift`)**:
  - Parses `SKILL.md` (YAML frontmatter + Markdown instructions) from `Documents/JARVIS/skills/`, seeds 4 starter skills (`code-review`, `morning-briefing`, `incident-triage`, `research-synthesis`), detects cyclic dependencies and prompt-injection phrases, injects active skills into `OfflineBrain`, and exposes `/skill [list|show|run|reload]`.

---

## 3. Pairing iOS with macOS J.A.R.V.I.S. (Local LAN or Tailscale HTTPS)

1. On your Mac, start the Web HUD and create a companion key:
   ```bash
   cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant
   PYTHONPATH=. python3 -m jarvis pair create
   PYTHONPATH=. python3 -m jarvis.web.app --host 127.0.0.1 --port 5000
   ```
2. **Remote Access via Tailscale (Recommended)**: Expose the localhost server over HTTPS with a valid Tailscale TLS certificate:
   ```bash
   tailscale serve --bg 5000
   ```
   *(For local Wi-Fi testing only, you may bind `--host 0.0.0.0` on a trusted LAN and connect to `http://<mac-hostname>.local:5000`.)*
3. In the iOS app, open **`OPS`** or **`DOSSIER`** ▸ **Companion Link** (or run `/companion pair https://<mac>.<tailnet>.ts.net <token>`), then tap **Sync**.

---

## 4. Verification & Xcode Deployment

### Swift Syntax Verification (Offline / CLI)
```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant
swiftc -parse $(find jarvis-ios/JARVIS -name "*.swift" | sort)
PYTHONPATH=. python3 -m unittest jarvis/tests/test_ios_integrity.py -v
```

### Simulator Build (Xcode + SwiftPM)
Requires non-sandboxed Xcode with internet access (or cached SwiftPM packages) to resolve `mlx-swift-lm` / `ObservationMacros`:
```bash
cd /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant
xcodebuild -project jarvis-ios/JARVIS.xcodeproj -scheme JARVIS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

### Deploy to iPhone 15 Pro (iOS 18.6)
1. Open the Xcode project:
   ```bash
   open /Users/tylercelotta/Desktop/AI_Project_Directory/Apps/Assistant/jarvis-ios/JARVIS.xcodeproj
   ```
2. Select the **JARVIS** target ▸ **Signing & Capabilities** and choose your Apple Developer Team (update Bundle Identifier from `com.tylercelotta.jarvis` if required).
3. Connect your **iPhone 15 Pro (iOS 18.6)** via USB-C and press **⌘R**.
4. Trust the developer certificate on iPhone under *Settings ▸ General ▸ VPN & Device Management* if prompted.
