import SwiftUI

struct AtomicTimeView: View {
    @ObservedObject var atomicTime: AtomicTimeManager
    @ObservedObject var location: LocationHub
    @ObservedObject var motion: MotionHub
    let compact: Bool
    @State private var showStarMap: Bool = false

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    HStack(alignment: .center) {
        VStack(alignment: .leading, spacing: 3) {
            Text(LabFormatters.localClock.string(from: atomicTime.atomicDate))
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(LabTheme.primaryText)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            Text("UTC \(LabFormatters.utcClock.string(from: atomicTime.atomicDate))")
                .font(.system(size: 11.5, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(LabTheme.cobalt)
        }
        Spacer()
        Button {
            if !atomicTime.isActive { atomicTime.start() } else { atomicTime.syncNow() }
        } label: {
            Label("Sync", systemImage: "arrow.clockwise")
        }
        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
    }

    if !compact {
        HStack(spacing: 8) {
            MetricCell(label: "CLOCK DRIFT", value: String(format: "%+.1f ms", atomicTime.offsetMs))
            MetricCell(label: "NETWORK RTT", value: String(format: "%.1f ms", atomicTime.roundTripMs))
            MetricCell(label: "STRATUM", value: atomicTime.stratum > 0 ? "L\(atomicTime.stratum)" : "--")
        }

        Text(atomicTime.syncStatus)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(LabTheme.secondaryText)

        if let sun = location.solarPosition {
            HStack(spacing: 8) {
                MetricCell(label: "SOLAR ELEV", value: String(format: "%.1f°", sun.elevationDeg))
                MetricCell(label: "SOLAR AZ", value: String(format: "%.1f°", sun.azimuthDeg))
                MetricCell(label: "SKY PHASE", value: sun.phaseLabel)
            }
        }

        moonPhaseStrip

        Button { showStarMap = true } label: {
            Label("Launch Celestial Sky Map", systemImage: "star.circle.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: true))
    }
    }
        .fullScreenCover(isPresented: $showStarMap) {
            StarMapView(location: location, motion: motion, atomicTime: atomicTime)
        }
    }

private var moonPhaseStrip: some View {
    let moon = location.moonTelemetry
    let posText: String = {
        if let az = moon.azimuthDeg, let el = moon.elevationDeg {
            return String(format: "Az %.0f° | El %+.1f°", az, el)
        }
        return "Awaiting GPS"
    }()

    return HStack(spacing: 12) {
        Image(systemName: moon.sfSymbol)
            .font(.system(size: 22))
            .foregroundStyle(LabTheme.navy)
            .frame(width: 38, height: 38)
            .background(LabTheme.cardSurface)
            .overlay(Circle().stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(Circle())

        VStack(alignment: .leading, spacing: 2) {
            Text(moon.phaseName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(LabTheme.primaryText)
            Text(String(format: "Illum %.1f%% | Age %.1f d | %@", moon.illuminationPct, moon.ageDays, posText))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
        }
        Spacer(minLength: 0)
    }
    .padding(10)
    .background(LabTheme.wellSurface)
    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
}
}
