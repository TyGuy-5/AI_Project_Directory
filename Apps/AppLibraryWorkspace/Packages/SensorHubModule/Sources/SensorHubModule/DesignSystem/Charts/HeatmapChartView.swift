import SwiftUI
import UIKit

/// Reusable heatmap container for LiDAR depth maps and 2D intensity fields.
struct HeatmapChartView: View {
    let image: UIImage?
    var placeholder: String = "No Heatmap Frame"

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LabTheme.wellSurface)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(placeholder)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
