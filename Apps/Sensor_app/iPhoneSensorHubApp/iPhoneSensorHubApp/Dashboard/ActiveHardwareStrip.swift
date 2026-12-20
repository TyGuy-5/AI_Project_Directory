import SwiftUI

struct ActiveHardwareStrip: View {
    @ObservedObject var context: SharedSensorContext

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(context.activeLeases) { lease in
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            context.stopOwner(lease.ownerID)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(LabTheme.emerald)
                                .frame(width: 7, height: 7)
                            Text("\(lease.badgeText) · \(lease.label)")
                                .font(.caption2.monospaced().weight(.semibold))
                                .foregroundStyle(LabTheme.primaryText)
                            Image(systemName: "xmark.circle.fill")
                                .font(.footnote)
                                .foregroundStyle(LabTheme.crimson)
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(LabTheme.cardSurface)
                        .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop \(lease.label)")
                }
            }
            .padding(.vertical, 2)
        }
    }
}
