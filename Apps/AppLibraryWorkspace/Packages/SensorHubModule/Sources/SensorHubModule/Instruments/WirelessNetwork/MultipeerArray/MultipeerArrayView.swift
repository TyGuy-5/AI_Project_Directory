import SwiftUI
import Combine
import Foundation
import MultipeerConnectivity
import UIKit

struct MultipeerArrayView: View {
    @ObservedObject var plugin: MultipeerArrayPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.connectedPeerNames.count) Linked Nodes")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Leave" : "Join Array") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.emerald, isActive: plugin.isActive))
            }

            if !compact {
                let localEpoch = context.atomicEpochProvider?() ?? Date().timeIntervalSince1970
                ForEach(Array(plugin.remoteFeeds.values).sorted(by: { $0.deviceID < $1.deviceID })) { feed in
                    let dtMs = (localEpoch - feed.atomicEpoch) * 1000.0
                    let press = feed.pressureHPa.map { String(format: "%.1f hPa", $0) } ?? "-- hPa"
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(feed.deviceID)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(LabTheme.emerald)
                            Spacer()
                            Text(String(format: "Δt %+.0f ms", dtMs))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(LabTheme.cobalt)
                        }
                        Text(String(format: "%.3f g | %.1f µT | %@ | %.0f dB | %d%%", feed.totalG, feed.magUT, press, feed.spl, feed.batteryPct))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(LabTheme.primaryText)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
