import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import CoreImage
import Vision
import UIKit

struct VisionOCRBarcodeView: View {
    @ObservedObject var plugin: VisionOCRBarcodePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headlineText)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Scan") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isActive))
            }

            if !compact {
                LabSegmentBar(items: VisionLabMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.navy)

                if let img = plugin.previewImage {
                    ZStack {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 190)
                        if let pose = plugin.poseOverlay, (plugin.mode == .bodyPose || plugin.mode == .handPose) {
                            Canvas { ctx, size in
                                for (a, b) in pose.segments {
                                    var path = Path()
                                    path.move(to: CGPoint(x: a.x * size.width, y: a.y * size.height))
                                    path.addLine(to: CGPoint(x: b.x * size.width, y: b.y * size.height))
                                    ctx.stroke(path, with: .color(LabTheme.emerald), lineWidth: 2.5)
                                }
                                for p in pose.points {
                                    let r: CGFloat = 4.0
                                    ctx.fill(
                                        Path(ellipseIn: CGRect(x: p.x * size.width - r, y: p.y * size.height - r, width: r * 2, height: r * 2)),
                                        with: .color(LabTheme.amber)
                                    )
                                }
                            }
                            .frame(maxHeight: 190)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                if plugin.mode == .barcodes || plugin.mode == .ocrText {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            if plugin.mode == .barcodes {
                                ForEach(plugin.decodedCodes) { code in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(code.symbology)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.navy)
                                        Text(code.payload)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(LabTheme.primaryText)
                                            .textSelection(.enabled)
                                        Text("UTF-8 HEX: \(code.hexDump)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LabTheme.wellSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            } else {
                                ForEach(Array(plugin.ocrLines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(LabTheme.primaryText)
                                        .textSelection(.enabled)
                                        .padding(6)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(LabTheme.wellSurface)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 130)
                } else if let pose = plugin.poseOverlay {
                    HStack(spacing: 8) {
                        MetricCell(label: "SUBJECTS", value: "\(pose.subjectCount)")
                        MetricCell(label: "JOINTS", value: "\(pose.jointCount)", accent: LabTheme.emerald)
                        MetricCell(label: "BONES", value: "\(pose.segments.count)")
                    }
                }
            }
        }
    }

    private var headlineText: String {
        switch plugin.mode {
        case .barcodes: return "\(plugin.decodedCodes.count) Codes"
        case .ocrText:  return "\(plugin.ocrLines.count) Text Lines"
        case .bodyPose: return "\(plugin.poseOverlay?.jointCount ?? 0) Body Joints"
        case .handPose: return "\(plugin.poseOverlay?.jointCount ?? 0) Hand Joints"
        }
    }
}
