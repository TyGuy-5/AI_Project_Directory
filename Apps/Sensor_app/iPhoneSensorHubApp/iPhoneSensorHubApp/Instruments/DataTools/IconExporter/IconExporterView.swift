import SwiftUI

struct IconExporterView: View {
    let compact: Bool
    @State private var showExporter: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AppIconArtworkView()
                    .frame(width: compact ? 44 : 60, height: compact ? 44 : 60)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("1024 × 1024 PNG")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text("Flat precision instrument dial artwork for AppIcon.")
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
            Button {
                showExporter = true
            } label: {
                Label("Export App Icon PNG", systemImage: "app.badge")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate, isActive: true))
        }
        .sheet(isPresented: $showExporter) {
            AppIconExporterSheet()
        }
    }
}
