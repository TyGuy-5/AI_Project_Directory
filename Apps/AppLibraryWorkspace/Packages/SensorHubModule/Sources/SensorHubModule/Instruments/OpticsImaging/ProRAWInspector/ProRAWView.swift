import SwiftUI

struct ProRAWView: View {
    @ObservedObject var cameraExtras: CameraExtrasManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                MetricCell(label: "PRORAW", value: cameraExtras.isCapturingRAW ? "CAPTURING" : "READY")
            } else {
                proRAWInspectorSection
            }
        }
    }

private var proRAWInspectorSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            Text(cameraExtras.rawStatusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .lineLimit(2)
            Spacer()
            Button(cameraExtras.isCapturingRAW ? "Shooting..." : "Capture DNG") { cameraExtras.captureRAW() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: cameraExtras.isCapturingRAW, filledWhenInactive: true))
                .disabled(cameraExtras.isCapturingRAW || cameraExtras.isBracketing)
        }
        HStack(spacing: 12) {
            Toggle("Prefer ProRAW", isOn: $cameraExtras.preferAppleProRAW).font(.system(size: 12, weight: .semibold))
            Toggle("Save to Photos", isOn: $cameraExtras.saveDNGToPhotos).font(.system(size: 12, weight: .semibold))
        }
        HStack(spacing: 8) {
            MetricCell(label: "DNG SIZE", value: cameraExtras.dngSizeBytes > 0 ? String(format: "%.1f MB", Double(cameraExtras.dngSizeBytes) / 1_048_576.0) : "--")
            MetricCell(label: "BIT DEPTH", value: cameraExtras.bitDepthText)
            MetricCell(label: "TAGS", value: "\(cameraExtras.metadataRows.count)")
        }
        if let url = cameraExtras.dngFileURL {
            ShareLink(item: url) {
                Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
        }
        if !cameraExtras.metadataRows.isEmpty {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(cameraExtras.metadataRows.prefix(60)) { row in
                        HStack(alignment: .top) {
                            Text("[\(row.section)] \(row.key)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy).frame(width: 145, alignment: .leading).lineLimit(1)
                            Text(row.value).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .frame(maxHeight: 140)
        }
    }
}
}
