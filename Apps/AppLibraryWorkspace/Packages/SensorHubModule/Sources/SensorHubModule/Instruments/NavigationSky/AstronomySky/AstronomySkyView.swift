import SwiftUI

struct AstronomySkyView: View {
    @ObservedObject var location: LocationHub
    @ObservedObject var motion: MotionHub
    @ObservedObject var atomicTime: AtomicTimeManager
    let compact: Bool
    @State private var showStarMap: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "CATALOG", value: "\(StarSkyCatalog.stars.count) Stars")
                MetricCell(label: "CONSTELLATIONS", value: "\(StarSkyCatalog.constellations.count)")
                if let sun = location.solarPosition {
                    MetricCell(label: "SKY PHASE", value: sun.phaseLabel, accent: LabTheme.cobalt)
                }
            }
            if !compact {
                Text("Interactive fullscreen planetarium loaded from star_catalog.json using live GNSS coordinates, heading, pitch, and SNTP atomic time.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Button {
                showStarMap = true
            } label: {
                Label("Open Fullscreen Sky Map", systemImage: "star.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: true))
        }
        .fullScreenCover(isPresented: $showStarMap) {
            StarMapView(location: location, motion: motion, atomicTime: atomicTime)
        }
    }
}
