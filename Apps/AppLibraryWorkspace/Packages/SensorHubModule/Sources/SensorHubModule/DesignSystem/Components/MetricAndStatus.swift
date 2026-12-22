import SwiftUI

struct MetricCell: View {
    let label: String
    let value: String
    var accent: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(accent ?? LabTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(LabTheme.hairline.opacity(0.7), lineWidth: 0.75))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
            Text(text).font(.system(size: 11, weight: .bold, design: .monospaced)).monospacedDigit().foregroundStyle(LabTheme.primaryText)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(LabTheme.cardSurface)
        .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(Capsule())
    }
}
