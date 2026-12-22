import SwiftUI

struct TacticalSensorView: View {
    @Bindable var engine: JarvisEngine
    @State private var isScanning = false
    @State private var statusBanner: String?

    var vision: TacticalVisionManager { engine.visionManager }

    var body: some View {
        VStack(spacing: 12) {
            // Top Telemetry Strip
            HStack(spacing: 8) {
                Circle()
                    .fill(vision.isRunning ? HUDTheme.emerald : HUDTheme.amber)
                    .frame(width: 8, height: 8)
                Text(vision.biometricStatus)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                    .lineLimit(1)

                Spacer()

                Text(String(format: "MOTION Δ %.1f%%", vision.motionDeltaPercent))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(vision.motionDeltaPercent > 2.0 ? HUDTheme.cyan.opacity(0.18) : Color.black.opacity(0.4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(HUDTheme.cyan.opacity(0.4), lineWidth: 1))
                    .foregroundStyle(vision.motionDeltaPercent > 2.0 ? HUDTheme.cyan : HUDTheme.dimText)
            }
            .padding(.horizontal)

            // Live Camera Viewport with HUD Reticles & Brackets
            ZStack {
                if vision.cameraPermissionDenied {
                    VStack(spacing: 10) {
                        Image(systemName: "camera.fill")
                            .font(.largeTitle)
                            .foregroundStyle(HUDTheme.crimson)
                        Text("Camera Access Required")
                            .font(.system(.headline, design: .monospaced))
                        Text("Enable camera permissions in iOS Settings to engage optical motion & biometric tracking.")
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(HUDTheme.dimText)
                            .padding(.horizontal)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.85))
                } else {
                    CameraPreviewView(session: vision.captureSession)
                }

                // Grid & Corner Brackets Overlay
                SensorGridOverlay()

                // Optical Motion & Vision Face Tracking Overlays
                GeometryReader { geo in
                    if let motion = vision.motionDetection {
                        let rect = denormalize(motion.normalizedRect, in: geo.size)
                        ZStack(alignment: .topLeading) {
                            Rectangle()
                                .stroke(HUDTheme.amber, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            Text(motion.label)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(HUDTheme.amber)
                                .foregroundStyle(.black)
                                .offset(y: -16)
                        }
                        .frame(width: max(40, rect.width), height: max(40, rect.height))
                        .position(x: rect.midX, y: rect.midY)
                    }

                    ForEach(vision.faceDetections) { face in
                        let rect = denormalize(face.normalizedRect, in: geo.size)
                        FaceReticleOverlay(label: face.label, confidence: face.confidence)
                            .frame(width: max(64, rect.width), height: max(64, rect.height))
                            .position(x: rect.midX, y: rect.midY)
                    }
                }

                if !vision.isRunning && !vision.cameraPermissionDenied {
                    Button {
                        Task { await vision.start() }
                    } label: {
                        Label("ACTIVATE OPTICAL FEED", systemImage: "viewfinder")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(HUDTheme.cyan.opacity(0.2))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan, lineWidth: 1.5))
                            .foregroundStyle(HUDTheme.cyan)
                    }
                }
            }
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.45), lineWidth: 1))
            .padding(.horizontal)

            // Tactical Action Deck
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                SensorActionButton(title: "SCAN SECTOR", icon: "scope", accent: HUDTheme.cyan) {
                    isScanning = true
                    engine.reactorState = .scanning
                    let objs = await vision.classifyLatestFrame()
                    isScanning = false
                    engine.reactorState = .standby
                    if !objs.isEmpty {
                        let spoken = "Sector scan complete. Detected " + objs.prefix(3).map(\.label).joined(separator: ", ")
                        statusBanner = spoken
                        if engine.voiceOutputEnabled { engine.voiceService.speak(spoken) }
                    } else {
                        statusBanner = "No distinct objects isolated in frame."
                    }
                }

                SensorActionButton(title: "OCR READ TEXT", icon: "doc.text.viewfinder", accent: HUDTheme.starkBlue) {
                    isScanning = true
                    let lines = await vision.recognizeTextInLatestFrame()
                    isScanning = false
                    statusBanner = lines.isEmpty ? "No legible text isolated." : "OCR: \(lines.prefix(2).joined(separator: " | "))"
                }

                SensorActionButton(title: "ENROLL FACE", icon: "person.badge.shield.checkmark", accent: HUDTheme.emerald) {
                    statusBanner = await vision.enrollTylerSnapshot()
                    engine.triggerHaptic(.medium)
                }

                SensorActionButton(title: vision.useFrontCamera ? "REAR CAM" : "FRONT CAM", icon: "arrow.triangle.2.circlepath.camera", accent: HUDTheme.amber) {
                    await vision.toggleCamera()
                }
            }
            .padding(.horizontal)
            .disabled(isScanning)

            if let statusBanner {
                Text(statusBanner)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HUDTheme.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal)
            }

            // Classified Object Tags
            if !vision.detectedObjects.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(vision.detectedObjects, id: \.label) { obj in
                            Text("\(obj.label.uppercased()) \(Int(obj.confidence * 100))%")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(HUDTheme.cyan.opacity(0.14))
                                .overlay(Capsule().stroke(HUDTheme.cyan.opacity(0.6), lineWidth: 1))
                                .foregroundStyle(HUDTheme.cyan)
                        }
                    }
                    .padding(.horizontal)
                }
            }

            // Live Sensor Log
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(vision.sensorLog, id: \.self) { line in
                        Text(line)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color(red: 0.48, green: 0.72, blue: 1.0))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(10)
            }
            .background(Color.black.opacity(0.55))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan.opacity(0.2), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .onAppear {
            engine.sensorSuite.pauseOpticalPipelinesForTacticalHUD()
            Task { await vision.start() }
        }
        .onDisappear {
            vision.stop()
        }
    }

    private func denormalize(_ norm: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: norm.minX * size.width,
            y: norm.minY * size.height,
            width: norm.width * size.width,
            height: norm.height * size.height
        )
    }
}

private struct SensorActionButton: View {
    let title: String
    let icon: String
    let accent: Color
    let action: () async -> Void

    var body: some View {
        Button {
            Task { await action() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(accent.opacity(0.12))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.5), lineWidth: 1))
            .foregroundStyle(accent)
        }
    }
}

private struct FaceReticleOverlay: View {
    let label: String
    let confidence: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let deg = (ctx.date.timeIntervalSinceReferenceDate * 45).truncatingRemainder(dividingBy: 360)
            ZStack {
                Circle()
                    .trim(from: 0.05, to: 0.42)
                    .stroke(HUDTheme.cyan, lineWidth: 2)
                    .rotationEffect(.degrees(deg))

                Circle()
                    .trim(from: 0.55, to: 0.92)
                    .stroke(HUDTheme.emerald, lineWidth: 1.5)
                    .rotationEffect(.degrees(-deg * 1.4))

                VStack {
                    Spacer()
                    Text("\(label) (\(Int(confidence * 100))%)")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.75))
                        .foregroundStyle(HUDTheme.cyan)
                        .offset(y: 16)
                }
            }
        }
    }
}

private struct SensorGridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let step: CGFloat = 36
                var x: CGFloat = step
                while x < geo.size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    x += step
                }
                var y: CGFloat = step
                while y < geo.size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    y += step
                }
            }
            .stroke(HUDTheme.cyan.opacity(0.08), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }
}
