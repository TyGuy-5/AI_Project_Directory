import SwiftUI

struct TrueDepthView: View {
    @ObservedObject var optical: OpticalDepthManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                if optical.mode == .trueDepthFace { optical.setMode(.off) }
                else { optical.setMode(.trueDepthFace) }
            } label: {
                Label(optical.mode == .trueDepthFace ? "Stop TrueDepth" : "Start TrueDepth Face", systemImage: "faceid")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: optical.mode == .trueDepthFace))
            if !compact {
                trueDepthFaceSection
            }
        }
    }

private var trueDepthFaceSection: some View {
    let distText = optical.faceDistanceMM.map { String(format: "%.0f mm (%.1f cm)", $0, $0 / 10.0) } ?? "--"
    let gazeText = String(format: "X:%+.2f Y:%+.2f", optical.gazeVector.x, optical.gazeVector.y)
    let kelvinText = optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"

    return VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
            MetricCell(label: "EYE DISTANCE", value: optical.faceDetected ? distText : "No Face")
            MetricCell(label: "GAZE VECTOR", value: optical.faceDetected ? gazeText : "--")
            MetricCell(label: "AMBIENT K", value: kelvinText)
        }
        if !optical.blendshapes.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(optical.blendshapes) { shape in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(shape.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
                            Spacer()
                            Text("\(Int((shape.value * 100).rounded()))%").font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.teal)
                        }
                        ProgressView(value: Double(shape.value), total: 1.0).tint(LabTheme.teal)
                    }
                    .padding(9)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
}
