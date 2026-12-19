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
        Text(satellite.statusText)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(satellite.isAlignedWithTarget ? LabTheme.emerald : LabTheme.navy)
        Text("Modeled representative LEO/MEO ephemeris (not live TLE feeds).")
            .font(.system(size: 10))
            .foregroundStyle(LabTheme.secondaryText)

        HStack(spacing: 12) {
            SatelliteSkyRadarView(
                satellites: satellite.trackedSatellites,
                phoneAzDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
                phonePitchDeg: motion.pitchDeg,
                isAligned: satellite.isAlignedWithTarget
            )
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 8) {
                if let target = satellite.primaryTarget {
                    MetricCell(label: "PRIMARY TARGET", value: target.name)
                    MetricCell(label: "AZ / ELEV", value: String(format: "%.0f° / %.0f°", target.azimuthDeg, target.elevationDeg))
                    MetricCell(label: "SLANT RANGE", value: String(format: "%.0f km", target.slantRangeKm))
                } else {
                    MetricCell(label: "STATUS", value: "Awaiting pass > 5°")
                }
                if let delta = satellite.alignmentDeltaDeg {
                    MetricCell(label: "AIM ERROR", value: String(format: "%.1f°", delta))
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
