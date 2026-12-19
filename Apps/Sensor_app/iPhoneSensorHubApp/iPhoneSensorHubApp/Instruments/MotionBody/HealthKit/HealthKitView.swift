#if HEALTHKIT_ENABLED
import SwiftUI
import Combine
import Foundation
import HealthKit

struct HealthKitPluginView: View {
    @ObservedObject var plugin: HealthKitPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(plugin.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(plugin.isQuerying ? "Reading..." : "Authorize & Read") {
                    plugin.authorizeAndFetch()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                .disabled(!plugin.isAvailable || plugin.isQuerying)
            }

            if !compact {
                if plugin.metrics.isEmpty {
                    Text("Requires HealthKit capability in Signing & Capabilities on a physical iPhone.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(LabTheme.secondaryText)
                } else {
                    VStack(spacing: 5) {
                        ForEach(plugin.metrics) { row in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.label)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(LabTheme.primaryText)
                                    Text(row.sourceNote)
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                                Spacer()
                                Text(row.valueText)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(row.valueText == "--" ? LabTheme.secondaryText : LabTheme.emerald)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
    }
}
#endif
