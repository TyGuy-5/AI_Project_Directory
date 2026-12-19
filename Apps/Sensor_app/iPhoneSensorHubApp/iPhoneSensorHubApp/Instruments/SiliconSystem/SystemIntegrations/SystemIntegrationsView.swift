import SwiftUI
import Combine
import Foundation
import ActivityKit
import AppIntents
import AVFoundation

struct SystemIntegrationsView: View {
    @ObservedObject var plugin: SystemIntegrationsPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: SysIntegrationsTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            if plugin.activeTab == .liveActivity {
                HStack {
                    Text(plugin.activityStatusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                    Spacer()
                    Button(plugin.isActivityActive ? "End" : "Start") { plugin.toggleActivity() }
                        .buttonStyle(LabActionButtonStyle(color: plugin.isActivityActive ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isActivityActive))
                }
                if !compact {
                    Text("Note: Add a Widget Extension target with ActivityConfiguration to display live metrics on Dynamic Island / Lock Screen.")
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else {
                HStack(spacing: 8) {
                    Button { plugin.testSnapshot(context: context) } label: {
                        Label("Capture Snapshot", systemImage: "camera.metering.spot")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                    Button {
                        context.torchToggleHandler?()
                    } label: {
                        Label(context.torchIsActiveProvider?() == true ? "Torch Off" : "Torch On", systemImage: "flashlight.on.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: context.torchIsActiveProvider?() == true))
                }
                if !compact {
                    ShortcutsLink().frame(maxWidth: .infinity, minHeight: 40)
                    if !plugin.recentEvents.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(plugin.recentEvents.prefix(4)) { ev in
                                Text(ev.message)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(LabTheme.primaryText)
                            }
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
}
