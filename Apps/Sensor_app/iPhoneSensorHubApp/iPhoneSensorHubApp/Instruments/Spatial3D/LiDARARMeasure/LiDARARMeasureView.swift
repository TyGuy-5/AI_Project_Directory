import SwiftUI
import Combine
import Foundation
import ARKit
import SceneKit
import AVFoundation
import ModelIO
import simd
import UIKit

struct ARSCNContainerView: UIViewRepresentable {
    let view: ARSCNView
    func makeUIView(context: Context) -> ARSCNView { view }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

struct LiDARARMeasureView: View {
    @ObservedObject var plugin: LiDARARMeasurePlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: LiDARARTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            HStack {
                Text(plugin.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(plugin.isSessionActive ? "Stop AR" : "Start AR") { plugin.toggleSession() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isSessionActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isSessionActive))
            }

            if !compact {
                ZStack {
                    ARSCNContainerView(view: plugin.arView)
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    if plugin.activeTab == .caliper {
                        VStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                            if let d = plugin.liveAimDistanceM {
                                Text(String(format: "%.2f m", d))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.72))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }

                if plugin.activeTab == .mesh {
                    HStack(spacing: 8) {
                        MetricCell(label: "ANCHORS", value: "\(plugin.anchorCount)")
                        MetricCell(label: "VERTICES", value: "\(plugin.vertexCount)")
                        MetricCell(label: "TRIANGLES", value: "\(plugin.faceCount)")
                    }
                    HStack(spacing: 6) {
                        ForEach(MeshExportFormat.allCases) { fmt in
                            Button(fmt == .stl ? "STL (mm)" : fmt.rawValue) { plugin.exportMesh(format: fmt) }
                                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                                .disabled(plugin.isExporting || plugin.anchorCount == 0)
                        }
                        Button("Clear") { plugin.clearMesh() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    }
                    if let url = plugin.exportedURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
                    }
                } else {
                    HStack(spacing: 8) {
                        MetricCell(label: "SEGMENT", value: String(format: "%.3f m", plugin.segmentLengthM))
                        MetricCell(label: "PERIMETER", value: String(format: "%.2f m", plugin.totalPerimeterM))
                        MetricCell(label: "AREA", value: String(format: "%.2f m2", plugin.areaM2))
                    }
                    HStack {
                        Text(String(format: "Extrude Height: %.2f m  (Vol: %.2f m3)", plugin.extrudeHeightM, Double(plugin.areaM2) * plugin.extrudeHeightM))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    Slider(value: $plugin.extrudeHeightM, in: 0.1...5.0, step: 0.05)
                    HStack(spacing: 8) {
                        Button("Drop Point (\(plugin.points.count))") { plugin.dropPoint() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, isActive: true))
                            .disabled(!plugin.isSessionActive)
                        Button("Undo") { plugin.undoLastPoint() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
                            .disabled(plugin.points.isEmpty)
                        Button("Clear") { plugin.clearPoints() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    }
                }
            }
        }
    }
}
