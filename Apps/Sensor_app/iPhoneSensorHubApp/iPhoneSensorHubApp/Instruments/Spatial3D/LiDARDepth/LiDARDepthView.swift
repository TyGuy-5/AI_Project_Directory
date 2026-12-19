import SwiftUI

struct LiDARDepthView: View {
    @ObservedObject var optical: OpticalDepthManager
    let compact: Bool
    @State private var showFullscreen: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    if optical.mode == .lidarAR { optical.setMode(.off) }
                    else { optical.setMode(.lidarAR) }
                } label: {
                    Label(optical.mode == .lidarAR ? "Stop LiDAR" : "Start LiDAR", systemImage: optical.mode == .lidarAR ? "stop.fill" : "viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: optical.mode == .lidarAR))

                Button {
                    if optical.mode != .lidarAR { optical.setMode(.lidarAR) }
                    showFullscreen = true
                } label: {
                    Label("Fullscreen", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.teal))
            }
            if compact {
                lidarBottomMetrics
            } else {
                lidarDepthAndScanSection
            }
        }
        .fullScreenCover(isPresented: $showFullscreen) {
            LiDARFullscreenView(optical: optical)
        }
    }

private var lidarDepthAndScanSection: some View {
    VStack(spacing: 12) {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.08, green: 0.10, blue: 0.13))
                .frame(height: 230)

            if let img = optical.depthBitmap {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 222)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Text("Awaiting LiDAR Float32 Depth Frames...")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.75))
            }

            VStack(spacing: 6) {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 1.5).frame(width: 26, height: 26)
                    Rectangle().fill(Color.white).frame(width: 10, height: 1.5)
                    Rectangle().fill(Color.white).frame(width: 1.5, height: 10)
                }
                if let c = optical.centerDistanceM {
                    Text(String(format: "%.2f m (%d mm)", c, Int((c * 1000).rounded())))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.78))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Button { showFullscreen = true } label: {
                        Label("Fullscreen", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.72))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                Spacer()
            }
            .padding(10)
        }

        lidarBottomMetrics

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("3D OBJECT SCANNER (POINT CLOUD)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(LabTheme.teal)
                Spacer()
                Text("\(optical.scannedPointCount) pts")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(LabTheme.primaryText)
            }

            HStack {
                Text(String(format: "Max Range: %.1f m", optical.scanMaxRangeM))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Slider(value: $optical.scanMaxRangeM, in: 0.5...5.0, step: 0.25)
            }

            HStack(spacing: 8) {
                Button {
                    if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
                } label: {
                    Label(optical.isScanning3D ? "Stop Scan" : "Start 3D Scan", systemImage: optical.isScanning3D ? "stop.circle.fill" : "cube.transparent")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: optical.isScanning3D ? LabTheme.crimson : LabTheme.teal, isActive: true))

                Button("Clear") { optical.clear3DScan() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }

            HStack(spacing: 6) {
                ForEach(PointCloudExportFormat.allCases) { fmt in
                    Button(fmt.rawValue) { optical.exportPointCloud(format: fmt) }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(optical.selectedExportFormat == fmt ? LabTheme.cobalt.opacity(0.14) : LabTheme.cardSurface)
                        .foregroundStyle(optical.selectedExportFormat == fmt ? LabTheme.cobalt : LabTheme.primaryText)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .disabled(optical.scannedPointCount == 0)
                }
            }

            Text(optical.scanStatusText)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)

            if let url = optical.exportedScanURL {
                ShareLink(item: url) {
                    Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
            }
        }
        .padding(12)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private var lidarBottomMetrics: some View {
    let nearText = optical.minDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
    let farText = optical.maxDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
    let lightText = optical.arAmbientLumens.map { String(format: "%.0f lm", $0) } ?? "--"
    let kelvinVal = optical.arColorTempKelvin
    let kelvinText = kelvinVal.map { String(format: "%.0f K", $0) } ?? "--"
    let miredText = kelvinVal.map { String(format: "%.0f MK-1", 1_000_000.0 / Swift.max($0, 1000.0)) } ?? "--"

    return VStack(spacing: 8) {
        HStack(spacing: 8) {
            MetricCell(label: "NEAREST", value: nearText)
            MetricCell(label: "FARTHEST", value: farText)
            MetricCell(label: "AR LIGHT", value: lightText)
        }
        HStack(spacing: 8) {
            MetricCell(label: "COLOR TEMP", value: kelvinText)
            MetricCell(label: "MIREDS", value: miredText)
            MetricCell(label: "SPECTRUM", value: LabFormatters.kelvinDescriptor(kelvinVal ?? 5500))
        }
    }
}
}
