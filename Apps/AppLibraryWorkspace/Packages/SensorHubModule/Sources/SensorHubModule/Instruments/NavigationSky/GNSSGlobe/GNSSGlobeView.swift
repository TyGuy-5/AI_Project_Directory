import SwiftUI
import simd

struct GNSSGlobeView: View {
    @ObservedObject var location: LocationHub
    let compact: Bool
    @State private var globeLockToGPS: Bool = true
    @State private var globeOrientation = WireframeGlobeView.orientationFor(latDeg: 45.14, lonDeg: -93.15)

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
                ZStack(alignment: .topTrailing) {
                    WireframeGlobeView(
                        orientation: $globeOrientation,
                        lockToGPS: $globeLockToGPS,
                        gpsLatDeg: location.latitude,
                        gpsLonDeg: location.longitude,
                        headingDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
                        horizontalAccuracyM: location.horizontalAccuracyM
                    )
                    .frame(height: 270)

                    Button {
                        withAnimation(.snappy) {
                            globeLockToGPS.toggle()
                            if globeLockToGPS, let lat = location.latitude, let lon = location.longitude {
                                globeOrientation = WireframeGlobeView.orientationFor(latDeg: lat, lonDeg: lon)
                            }
                        }
                    } label: {
                        Label(globeLockToGPS ? "GPS Lock" : "Center GPS", systemImage: globeLockToGPS ? "location.fill" : "location")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(globeLockToGPS ? LabTheme.cobalt : LabTheme.wellSurface)
                            .foregroundStyle(globeLockToGPS ? .white : LabTheme.primaryText)
                            .clipShape(Capsule())
                    }
                    .padding(6)
                }
                gnssAccuracyText
                solarAlignmentBanner
            }
        }
        .onChange(of: location.latitude) { _, newLat in
            if globeLockToGPS, let lat = newLat, let lon = location.longitude {
                globeOrientation = WireframeGlobeView.orientationFor(latDeg: lat, lonDeg: lon)
            }
        }
        .onChange(of: location.longitude) { _, newLon in
            if globeLockToGPS, let lat = location.latitude, let lon = newLon {
                globeOrientation = WireframeGlobeView.orientationFor(latDeg: lat, lonDeg: lon)
            }
        }
        .onAppear {
            location.requestLocation(ownerID: "instrument.gnssGlobe", needsHeading: true)
            if globeLockToGPS, let lat = location.latitude, let lon = location.longitude {
                globeOrientation = WireframeGlobeView.orientationFor(latDeg: lat, lonDeg: lon)
            }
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
