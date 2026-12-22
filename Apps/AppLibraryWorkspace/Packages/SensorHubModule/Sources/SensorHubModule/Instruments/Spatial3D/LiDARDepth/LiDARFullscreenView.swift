import SwiftUI
import UIKit

struct LiDARFullscreenView: View {
    @ObservedObject var optical: OpticalDepthManager
    @Environment(\.dismiss) private var dismiss
    @State private var didStartLiDARHere: Bool = false

    var body: some View {
        ZStack {
            VolumeShutterBridge(isEnabled: true) {
                if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
            }
            .frame(width: 0, height: 0)
            Color(red: 0.05, green: 0.07, blue: 0.10).ignoresSafeArea()
            if let img = optical.depthBitmap {
                Image(uiImage: img).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("Streaming LiDAR Depth...").font(.system(size: 14, design: .monospaced)).foregroundStyle(.white.opacity(0.75))
            }
            VStack(spacing: 8) {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 34, height: 34)
                    Rectangle().fill(Color.white).frame(width: 14, height: 1.5)
                    Rectangle().fill(Color.white).frame(width: 1.5, height: 14)
                }
                if let c = optical.centerDistanceM {
                    Text(String(format: "%.3f m (%d mm)", c, Int((c * 1000).rounded())))
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.black.opacity(0.78)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LIDAR DEPTH & 3D POINT CLOUD").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text("Points: \(optical.scannedPointCount) | Near: \(optical.minDistanceM.map { String(format: "%.2fm", $0) } ?? "--") | Far: \(optical.maxDistanceM.map { String(format: "%.2fm", $0) } ?? "--")")
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.white).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16).background(Color.black.opacity(0.55))
                Spacer()
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Button {
                            if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
                        } label: {
                            Label(optical.isScanning3D ? "Stop 3D Scan" : "Start 3D Scan", systemImage: optical.isScanning3D ? "stop.circle.fill" : "cube.transparent")
                                .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity, minHeight: LabTheme.minTap)
                                .background(optical.isScanning3D ? LabTheme.crimson : LabTheme.teal).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        Button { optical.clear3DScan() } label: {
                            Text("Clear").font(.system(size: 13, weight: .bold)).padding(.horizontal, 16).frame(minHeight: LabTheme.minTap)
                                .background(Color.white.opacity(0.18)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(PointCloudExportFormat.allCases) { fmt in
                            Button(fmt.rawValue) { optical.exportPointCloud(format: fmt) }
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .frame(maxWidth: .infinity, minHeight: 38).background(Color.white.opacity(0.16)).foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8)).disabled(optical.scannedPointCount == 0)
                        }
                    }
                    if let url = optical.exportedScanURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity, minHeight: 40)
                                .background(LabTheme.emerald).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(14).background(Color.black.opacity(0.72))
            }
        }
        .onAppear {
            if optical.mode != .lidarAR {
                didStartLiDARHere = true
                optical.setMode(.lidarAR)
            }
        }
        .onDisappear {
            if didStartLiDARHere && optical.mode == .lidarAR {
                optical.setMode(.off)
            }
            didStartLiDARHere = false
        }
    }
}
