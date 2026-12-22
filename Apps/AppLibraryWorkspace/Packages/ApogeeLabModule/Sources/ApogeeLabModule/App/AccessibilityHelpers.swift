import SwiftUI
import RocketCore

enum AccessibilityFormatter {
    static func rocketBlueprintSummary(design: RocketDesign, stats: RocketStats) -> String {
        let stabilityText: String
        if stats.stabilityMarginCalibers < 0 {
            stabilityText = "unstable, center of pressure ahead of center of mass"
        } else if stats.stabilityMarginCalibers < 0.5 {
            stabilityText = "marginally stable"
        } else {
            stabilityText = "stable"
        }

        return "\(design.name), \(design.parts.count) parts. Launch mass \(Int(stats.wetMass)) kilograms. Thrust to weight ratio \(String(format: "%.2f", stats.launchTWR)). Stability margin \(String(format: "%.2f", stats.stabilityMarginCalibers)) calibers, \(stabilityText)."
    }

    static func flightStatusAnnouncement(event: FlightEvent) -> String {
        event.isAnomaly ? "Warning: \(event.message)" : event.message
    }
}

struct AccessibilityBlueprintSummaryModifier: ViewModifier {
    let design: RocketDesign
    let stats: RocketStats

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AccessibilityFormatter.rocketBlueprintSummary(design: design, stats: stats))
    }
}

extension View {
    func rocketAccessibilitySummary(design: RocketDesign, stats: RocketStats) -> some View {
        modifier(AccessibilityBlueprintSummaryModifier(design: design, stats: stats))
    }
}
