import SwiftUI
import Combine
import Foundation
import UIKit

/// Instrument domain grouping used for presets and technical guides.
enum InstrumentCategory: String, CaseIterable, Identifiable {
    case rfConnectivity = "RF & Network"
    case opticsVision = "Optics & Vision"
    case acousticsDSP = "Acoustics & DSP"
    case motionPhysics = "Motion & Navigation"
    case siliconSystem = "Silicon & System"

    var id: String { rawValue }
}

/// Shared live data and hardware-coordination hub that plugins can read without tight coupling.
@MainActor
final class SharedSensorContext: ObservableObject {
    weak var atomicTime: AtomicTimeManager?
    weak var location: LocationSensorManager?
    weak var motion: MotionSensorManager?
    weak var power: PowerTelemetryManager?
    weak var temperature: TemperatureTelemetryManager?
    weak var sysRadio: SystemRadioManager?
    weak var audio: AudioSensorManager?
    weak var optical: OpticalDepthManager?
    weak var manualCam: ManualCameraManager?
    weak var flashlight: FlashlightLabManager?
    weak var recorder: TelemetryRecorderManager?

    var isBound: Bool {
        atomicTime != nil && location != nil && motion != nil && power != nil
    }

    func bindIfNeeded(
        atomicTime: AtomicTimeManager,
        location: LocationSensorManager,
        motion: MotionSensorManager,
        power: PowerTelemetryManager,
        temperature: TemperatureTelemetryManager,
        sysRadio: SystemRadioManager,
        audio: AudioSensorManager,
        optical: OpticalDepthManager,
        manualCam: ManualCameraManager,
        flashlight: FlashlightLabManager,
        recorder: TelemetryRecorderManager
    ) {
        guard !isBound else { return }
        self.atomicTime = atomicTime
        self.location = location
        self.motion = motion
        self.power = power
        self.temperature = temperature
        self.sysRadio = sysRadio
        self.audio = audio
        self.optical = optical
        self.manualCam = manualCam
        self.flashlight = flashlight
        self.recorder = recorder
    }

    /// Stops shared audio capture before a plugin claims the AVAudioEngine / AVAudioSession.
    func pauseConflictingAudio() {
        if audio?.isActive == true {
            audio?.stop()
        }
    }

    /// Stops competing camera/ARKit/torch pipelines before a plugin opens a camera or AR session.
    func pauseConflictingCameras() {
        if let optical, optical.mode != .off {
            optical.setMode(.off)
        }
        if manualCam?.isSessionRunning == true {
            manualCam?.stopCamera()
        }
        flashlight?.stopAll()
    }

    /// Stops any active torch strobe or steady beam before a plugin claims the LED torch.
    func pauseConflictingTorch() {
        flashlight?.stopAll()
    }

    /// Captures a single multi-sensor snapshot immediately to the app's Logs directory.
    @discardableResult
    func captureInstantSnapshot(tag: String = "snapshot") -> URL? {
        let now = atomicTime?.atomicDate ?? Date()
        let stamp = Int(now.timeIntervalSince1970)
        let iso = ISO8601DateFormatter().string(from: now)
        let sample = TelemetrySample(
            timestampISO: iso,
            offsetMs: atomicTime?.offsetMs ?? 0,
            batteryPct: power?.batteryPercent ?? 0,
            netWatts: power?.netWatts,
            lat: location?.latitude,
            lon: location?.longitude,
            altM: location?.altitudeMeters,
            speedMps: location?.speedMps,
            headingDeg: location?.trueHeadingDeg,
            totalG: motion?.totalG ?? 1.0,
            vibG: motion?.userVibrationG ?? 0.0,
            magUT: motion?.magMagnitudeUT ?? 0.0,
            pressureHPa: motion?.pressureKPa.map { $0 * 10.0 },
            lidarCenterM: optical?.centerDistanceM,
            mainLux: optical?.lensReadings["back-wide"]?.lux,
            estSPL: audio?.estimatedSPL ?? 0,
            cpuPct: sysRadio?.totalCPUPct ?? 0,
            netDownKBps: sysRadio?.netDownKBps ?? 0,
            liveHz: sysRadio?.liveRefreshHz ?? 60
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode([sample]) else { return nil }
        let safeTag = tag.replacingOccurrences(of: " ", with: "_").lowercased()
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("\(safeTag)_\(stamp).json")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

/// Every drop-in feature conforms to this protocol in its own standalone file inside Instruments/.
@MainActor
protocol InstrumentPlugin: AnyObject {
    var id: String { get }
    var title: String { get }
    var subtitle: String { get }
    var icon: String { get }
    var accent: Color { get }
    var category: InstrumentCategory { get }
    var infoOverview: String { get }
    var hardwareSource: String { get }
    var usageTips: String { get }

    func pause()
    func resume()
    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView
}

// MARK: - Reusable Plugin Card Chrome & Technical Specs Sheet

struct PluginWidgetCard: View {
    let plugin: any InstrumentPlugin
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var context: SharedSensorContext
    let isCompact: Bool
    @State private var showInfoSheet: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: plugin.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(plugin.accent)
                    .frame(width: 26, height: 26)
                    .background(plugin.accent.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 1) {
                    Text(plugin.title.uppercased())
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text(plugin.category.rawValue.uppercased())
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer()

                Menu {
                    Button { showInfoSheet = true } label: {
                        Label("Technical Specs", systemImage: "info.circle")
                    }
                    Divider()
                    Button { layout.toggleCompact(plugin.id) } label: {
                        Label(
                            isCompact ? "Expand Instrument" : "Compact Instrument",
                            systemImage: isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
                        )
                    }
                    Button { layout.moveWidget(plugin.id, direction: -1) } label: {
                        Label("Move Up", systemImage: "arrow.up")
                    }
                    Button { layout.moveWidget(plugin.id, direction: 1) } label: {
                        Label("Move Down", systemImage: "arrow.down")
                    }
                    Divider()
                    Button(role: .destructive) { layout.toggleEnabled(plugin.id) } label: {
                        Label("Hide Instrument", systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: LabTheme.minTap, height: LabTheme.minTap)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(plugin.title) Options")
            }

            plugin.makeBody(compact: isCompact, context: context)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .sheet(isPresented: $showInfoSheet) {
            PluginInfoSheet(plugin: plugin)
        }
    }
}

struct PluginInfoSheet: View {
    let plugin: any InstrumentPlugin
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: plugin.icon)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(plugin.accent)
                            .frame(width: 48, height: 48)
                            .background(plugin.accent.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plugin.title)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(LabTheme.primaryText)
                            Text(plugin.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                    }

                    infoSection(title: "WHAT IT MEASURES", text: plugin.infoOverview)
                    infoSection(title: "HARDWARE & FRAMEWORKS", text: plugin.hardwareSource)
                    infoSection(title: "OPERATING NOTES", text: plugin.usageTips)
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Technical Specifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func infoSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(plugin.accent)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(LabTheme.primaryText)
                .lineSpacing(3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
