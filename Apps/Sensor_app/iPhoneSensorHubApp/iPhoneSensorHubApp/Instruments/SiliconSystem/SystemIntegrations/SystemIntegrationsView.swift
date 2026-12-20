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
                    Text("Requires a Widget Extension target (not included)")
                        .font(.caption.monospaced())
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                    Spacer()
                    Button("Unavailable") { }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate, isActive: false))
                        .disabled(true)
                }
                if !compact {
                    Text("Live Activities require a separate Widget Extension target with ActivityConfiguration to display metrics on the Dynamic Island or Lock Screen.")
                        .font(.footnote)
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
