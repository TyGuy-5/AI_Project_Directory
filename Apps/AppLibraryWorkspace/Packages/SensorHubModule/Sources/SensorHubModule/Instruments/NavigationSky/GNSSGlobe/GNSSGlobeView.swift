import SwiftUI

struct GNSSGlobeView: View {
    @ObservedObject var location: LocationHub
    let compact: Bool
    @State private var globeLockToGPS: Bool = true
    @State private var manualGlobeLat: Double = 45.14
    @State private var manualGlobeLon: Double = -93.15

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MetricCell(label: "LATITUDE", value: location.latitude.map { String(format: "%.5f°", $0) } ?? "--")
                MetricCell(label: "LONGITUDE", value: location.longitude.map { String(format: "%.5f°", $0) } ?? "--")
                MetricCell(label: "ALTITUDE", value: location.altitudeMeters.map { String(format: "%.1f m", $0) } ?? "--")
            }
            HStack(spacing: 8) {
                MetricCell(label: "SPEED", value: location.speedMps.map { String(format: "%.1f m/s", $0) } ?? "--")
                MetricCell(label: "TRUE HDG", value: location.trueHeadingDeg.map { String(format: "%.0f°", $0) } ?? "--")
                MetricCell(label: "MAG HDG", value: location.magneticHeadingDeg.map { String(format: "%.0f°", $0) } ?? "--")
            }
            if !compact {
                WireframeGlobeView(
                    centerLatDeg: globeLockToGPS ? (location.latitude ?? manualGlobeLat) : manualGlobeLat,
                    centerLonDeg: globeLockToGPS ? (location.longitude ?? manualGlobeLon) : manualGlobeLon,
                    gpsLatDeg: location.latitude,
                    gpsLonDeg: location.longitude,
                    headingDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg
                )
                .frame(height: 190)
                gnssAccuracyText
                solarAlignmentBanner
            }
        }
        .onAppear {
            location.requestLocation(ownerID: "instrument.gnssGlobe", needsHeading: true)
        }
        .onDisappear {
            location.releaseLocation(ownerID: "instrument.gnssGlobe")
        }
    }

private var gnssAccuracyText: some View {
    let hAcc = location.horizontalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
    let vAcc = location.verticalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
    let city = location.resolvedCity.map { " · \($0)" } ?? ""
    return Text("H-Acc: \(hAcc) | V-Acc: \(vAcc)\(city)")
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(LabTheme.secondaryText)
}

    @ViewBuilder
    private var solarAlignmentBanner: some View {
    if let sun = location.solarPosition, let heading = location.trueHeadingDeg {
        let rawDiff = abs(sun.azimuthDeg - heading)
        let diff = Swift.min(rawDiff, 360.0 - rawDiff)
        let aligned = diff < 12.0
        HStack(spacing: 8) {
            Image(systemName: aligned ? "sun.max.fill" : "safari").foregroundStyle(aligned ? LabTheme.amber : LabTheme.cobalt)
            Text(aligned ? "Aligned with Solar Azimuth (\(String(format: "%.0f°", sun.azimuthDeg)))" : String(format: "Sun is %.0f° off heading", diff))
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
            Spacer()
        }
        .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
}
