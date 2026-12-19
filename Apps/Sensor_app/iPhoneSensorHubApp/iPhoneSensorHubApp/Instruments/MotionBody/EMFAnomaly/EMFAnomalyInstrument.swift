import Foundation
import SwiftUI

@MainActor
final class EMFAnomalyInstrument: InstrumentPlugin {
    let engine: EMFAnomalyEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.emfAnomaly",
        title: "EMF Anomaly Scope",
        subtitle: "Baseline-subtracted ΔX/ΔY/ΔZ µT vector",
        symbol: "dot.scope",
        accentHex: 0x0A7D85,
        category: .motionBody,
        tags: [.field, .hardware],
        resources: [],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Subtracts a locked 3-axis magnetometer baseline to measure local ferromagnetic anomalies and electromagnetic gradients in µT with haptic alerts.",
        hardwareSource: "MotionHub (Magnetometer) | UIKit Haptics",
        usageTips: "Tap Zero Baseline away from speakers/magnets, then sweep near electronics or studs."
    )

    init(engine: EMFAnomalyEngine) { self.engine = engine }
    var isRunning: Bool { engine.isMagScopeActive }
    func pause() { engine.stopMagScope() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        engine.sharedContext = context
        return AnyView(EMFAnomalyView(engine: engine, compact: compact))
    }
}
