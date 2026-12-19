import SwiftUI

struct InternetRadioView: View {
    @ObservedObject var radioScanner: RadioStationManager
    @ObservedObject var location: LocationHub
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "STATIONS", value: "\(radioScanner.stations.count)")
                    MetricCell(label: "STATE", value: radioScanner.playingStationID != nil ? "PLAYING" : "IDLE")
                }
            } else {
                radioStationScanSection
            }
        }
    }

private var radioStationScanSection: some View {
    VStack(alignment: .leading, spacing: 8) {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("LOCAL BROADCAST RADIO (\(radioScanner.stations.count))")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.copper)
                Text(radioScanner.statusText).font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button(radioScanner.isScanning ? "..." : "Scan FM") {
                radioScanner.scanNearbyStations(lat: location.latitude, lon: location.longitude, countryCode: location.resolvedCountryCode, state: location.resolvedState)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.copper))
            .disabled(radioScanner.isScanning)
        }
        if !radioScanner.stations.isEmpty {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(radioScanner.stations) { st in
                        let isPlaying = radioScanner.playingStationID == st.id
                        Button { radioScanner.togglePlay(st) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 20)).foregroundStyle(isPlaying ? LabTheme.emerald : LabTheme.copper)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(st.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                                    let distStr = st.distanceKm.map { String(format: "%.0f km · ", $0) } ?? ""
                                    Text("\(distStr)\(st.codec) \(st.bitrate > 0 ? "\(st.bitrate)k" : "") · \(st.state)").font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
                                }
                                Spacer()
                            }
                            .frame(minHeight: 42).padding(.horizontal, 8)
                            .background(isPlaying ? LabTheme.emerald.opacity(0.12) : LabTheme.cardSurface)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            .frame(maxHeight: 200).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
}
