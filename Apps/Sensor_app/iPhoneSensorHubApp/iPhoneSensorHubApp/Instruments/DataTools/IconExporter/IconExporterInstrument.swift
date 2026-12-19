import Foundation
import SwiftUI

@MainActor
final class IconExporterInstrument: InstrumentPlugin {
    let descriptor = InstrumentDescriptor(
        id: "instrument.iconExporter",
        title: "App Icon Exporter",
        subtitle: "1024×1024 flat dial PNG asset generator",
        symbol: "app.badge",
        accentHex: 0x38475E,
        category: .dataTools,
        tags: [.tools, .lowPower, .passive],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Generates and exports a flat 1024×1024 precision instrument dial PNG suitable for Xcode Assets.xcassets -> AppIcon.",
        hardwareSource: "SwiftUI ImageRenderer | PNG Export",
        usageTips: "Export via Share Sheet or Save to Files, then drop into AppIcon.appiconset."
    )

    var isRunning: Bool { false }
    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(IconExporterView(compact: compact))
    }
}
