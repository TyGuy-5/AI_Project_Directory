import SwiftUI

struct ProximityView: View {
    @ObservedObject var proximity: ProximityEngine
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                MetricCell(label: "IR PROXIMITY", value: proximity.isEnabled ? (proximity.isNear ? "NEAR" : "CLEAR") : "OFF")
            } else {
                proximityToggleSection
            }
        }
    }

private var proximityToggleSection: some View {
    Toggle(isOn: $proximity.isEnabled) {
        VStack(alignment: .leading, spacing: 2) {
            Text("IR Proximity Test (Dims Screen)").font(.system(size: 13, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
            Text(proximity.isEnabled ? (proximity.isNear ? "Object Near Earpiece" : "Clear") : "Off by default to prevent accidental dimming")
                .font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
        }
    }
    .tint(LabTheme.teal)
}

// MARK: Card 14 — NFC & 13.56 MHz RFID Lab
}
