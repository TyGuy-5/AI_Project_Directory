import SwiftUI
import UIKit

/// Reusable scrolling spectrogram / waterfall display view.
struct WaterfallChartView: View {
    let image: UIImage?
    let maxFreqHz: Float
    let windowSeconds: Double

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LabTheme.wellSurface)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
            } else {
                Text("Waterfall Standby")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(String(format: "%.0f kHz · %.0fs", maxFreqHz / 1000.0, windowSeconds))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.85))
                .foregroundStyle(LabTheme.primaryText)
                .clipShape(Capsule())
                .padding(6)
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
