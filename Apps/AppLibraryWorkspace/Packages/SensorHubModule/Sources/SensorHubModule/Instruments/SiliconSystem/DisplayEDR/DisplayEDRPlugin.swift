import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class DisplayEDRPlugin: ObservableObject, InstrumentPlugin {
    let descriptor = InstrumentDescriptor(
        id: "plugin.displayEDR",
        title: "XDR EDR & Display Headroom",
        subtitle: "Live HDR stops, brightness, P3 gamut & thermal cap",
        symbol: "sun.max.trianglebadge.exclamationmark",
        accentHex: 0x1459C7,
        category: .siliconSystem,
        tags: [.silicon, .system, .optics, .lowPower, .passive],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Tracks real-time OLED Extended Dynamic Range (EDR) headroom in linear gain and photographic stops alongside display brightness and P3 color gamut — indirectly reflecting iOS's private ambient light and display thermal budget.",
        hardwareSource: "UIWindowScene.screen (currentEDRHeadroom / potentialEDRHeadroom / brightness)",
        usageTips: "Step into bright sunlight or raise screen brightness to watch currentEDRHeadroom compress as OLED peak-nit headroom narrows."
    )

    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var currentHeadroom: CGFloat = 1.0
    @Published var potentialHeadroom: CGFloat = 1.0
    @Published var brightnessPct: Int = 50
    @Published var colorGamutText: String = "sRGB"
    @Published var headroomHistory: [Double] = Array(repeating: 1.0, count: 60)

    private var timer: Timer?

    init() { start() }

    deinit { timer?.invalidate() }

    func start() {
        isActive = true
        poll()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.poll() }
        }
    }

    func pause() {
        isActive = false
        timer?.invalidate()
        timer = nil
    }

    func resume() { start() }

    private func poll() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let scr = scene.screen
        currentHeadroom = scr.currentEDRHeadroom
        potentialHeadroom = scr.potentialEDRHeadroom
        brightnessPct = Int((scr.brightness * 100.0).rounded())
        colorGamutText = scr.traitCollection.displayGamut == .P3 ? "Display P3" : "sRGB"
        headroomHistory.append(Double(currentHeadroom))
        if headroomHistory.count > 60 { headroomHistory.removeFirst() }
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(DisplayEDRView(plugin: self, compact: compact))
    }
}

struct DisplayEDRView: View {
    @ObservedObject var plugin: DisplayEDRPlugin
    let compact: Bool

    var body: some View {
        let stops = Darwin.log2(Swift.max(1.0, Double(plugin.currentHeadroom)))
        let maxStops = Darwin.log2(Swift.max(1.0, Double(plugin.potentialHeadroom)))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "LIVE EDR", value: String(format: "%.2fx (+%.1f EV)", plugin.currentHeadroom, stops), accent: LabTheme.cobalt)
                MetricCell(label: "MAX EDR", value: String(format: "%.2fx (+%.1f EV)", plugin.potentialHeadroom, maxStops))
                MetricCell(label: "BRI / GAMUT", value: "\(plugin.brightnessPct)% · \(plugin.colorGamutText)")
            }
            if !compact {
                SparklineChartView(values: plugin.headroomHistory, color: LabTheme.cobalt, title: "CURRENT EDR HEADROOM (LINEAR)", unit: "x")
            }
        }
    }
}
