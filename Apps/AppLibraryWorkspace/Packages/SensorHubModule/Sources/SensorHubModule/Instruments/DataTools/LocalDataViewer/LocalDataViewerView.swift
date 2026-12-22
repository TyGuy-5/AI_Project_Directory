import SwiftUI

struct LocalDataViewerView: View {
    @ObservedObject var logLibrary: LocalLogLibraryManager
    let compact: Bool
    @State private var showSheet: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "ALL FILES", value: "\(logLibrary.files.count)")
                MetricCell(label: "TYPES", value: "CSV · 3D · USDZ · DNG")
            }
            if !compact {
                Text("Inspect logs (CSV/JSON/GPX/KML), LiDAR point clouds (.ply/.xyz/.asc/.pts), 3D meshes (.obj/.stl/.usdz with AR Quick Look), ProRAW DNG photos, videos, audio, and scripts.")
                    .font(.footnote)
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Button {
                logLibrary.refreshFiles()
                showSheet = true
            } label: {
                Label("Open File Viewer", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
        }
        .onAppear {
            logLibrary.refreshFiles()
        }
        .sheet(isPresented: $showSheet) {
            LocalDataViewerSheet(library: logLibrary)
        }
    }
}
