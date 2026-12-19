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
                                .fill(lease.primaryResource.accent)
                                .frame(width: 7, height: 7)
                            Text("\(lease.badgeText) · \(lease.label)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(LabTheme.primaryText)
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(LabTheme.crimson)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(lease.primaryResource.accent.opacity(0.10))
                        .overlay(Capsule().stroke(lease.primaryResource.accent.opacity(0.4), lineWidth: 1))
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
