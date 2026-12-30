import SwiftUI

struct SatelliteRadarView: View {
    @ObservedObject var satellite: SatelliteRadarManager
    @ObservedObject var location: LocationHub
    @ObservedObject var motion: MotionHub
    @ObservedObject var cellular: CellularIPEngine
    let compact: Bool

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    HStack(spacing: 8) {
        MetricCell(label: "SATELLITE HW", value: satellite.hardwareSupportsSatellite ? "Supported" : "Check Model")
        MetricCell(label: "OFF-GRID", value: cellular.isOffline ? "Off-Grid" : "Terrestrial")
        MetricCell(label: "ABOVE 5°", value: "\(satellite.trackedSatellites.count) Sats")
    }

    if !compact {
        VStack(alignment: .leading, spacing: 4) {
            Text("SIMULATION ONLY — NOT FOR EMERGENCY USE")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(LabTheme.crimson)
            Text("Made-up representative LEO/MEO seeds (not live TLE feeds). Do not aim off-grid using this display — use Apple's built-in Emergency SOS via satellite if you need real help.")
                .font(.system(size: 10))
                .foregroundStyle(LabTheme.secondaryText)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.crimson.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.crimson.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))

        Text(satellite.statusText)
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(LabTheme.navy)

        HStack(spacing: 12) {
            SatelliteSkyRadarView(
                satellites: satellite.trackedSatellites
            )
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 8) {
                if let target = satellite.primaryTarget {
                    MetricCell(label: "SIMULATED SAT", value: target.name)
                    MetricCell(label: "MODEL AZ / EL", value: String(format: "%.0f° / %.0f°", target.azimuthDeg, target.elevationDeg))
                    MetricCell(label: "MODEL RANGE", value: String(format: "%.0f km", target.slantRangeKm))
                } else {
                    MetricCell(label: "STATUS", value: "No pass > 5°")
                }
            }
        }

        if !satellite.trackedSatellites.isEmpty {
            ScrollView {
                VStack(spacing: 5) {
                    ForEach(satellite.trackedSatellites) { sat in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(sat.name).font(.system(size: 12, weight: .bold))
                                Text(sat.constellation).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(sat.isEmergencyRelay ? LabTheme.cobalt : LabTheme.secondaryText)
                            }
                            Spacer()
                            Text(String(format: "Az %03.0f° | El %02.0f° | %.0f km", sat.azimuthDeg, sat.elevationDeg, sat.slantRangeKm))
                                .font(.system(size: 10.5, design: .monospaced))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .frame(maxHeight: 130).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
    }
}
