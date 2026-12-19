import SwiftUI

struct LocalDataViewerView: View {
    @ObservedObject var logLibrary: LocalLogLibraryManager
    let compact: Bool
    @State private var showSheet: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "LOG FILES", value: "\(logLibrary.files.count)")
                MetricCell(label: "FORMAT", value: "CSV/JSON/GPX")
            }
            if !compact {
                Text("Inspect recorded IMU, Audio FFT, Black-Box Telemetry, GPX/KML tracks, or imported CSV/JSON datasets with finger scrubbing.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Button {
                logLibrary.refreshFiles()
                showSheet = true
            } label: {
                Label("Open Data Viewer", systemImage: "chart.xyaxis.line")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
        }
        .sheet(isPresented: $showSheet) {
            LocalDataViewerSheet(library: logLibrary)
        }
    }
}
