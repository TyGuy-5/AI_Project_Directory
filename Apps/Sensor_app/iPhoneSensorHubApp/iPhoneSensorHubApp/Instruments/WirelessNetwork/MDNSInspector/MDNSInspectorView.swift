import SwiftUI
import Combine
import Foundation
import Network

struct MDNSInspectorView: View {
    @ObservedObject var plugin: MDNSInspectorPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.services.count) mDNS Services")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isBrowsing ? "Stop" : "Scan mDNS") { plugin.toggleBrowse() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isBrowsing ? LabTheme.amber : LabTheme.emerald, isActive: plugin.isBrowsing))
            }

            if !compact {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(plugin.services) { svc in
                            Button {
                                plugin.toggleOrResolveService(svc)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(svc.name)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(svc.type)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.emerald)
                                    }

                                    if !svc.resolvedAddresses.isEmpty || svc.resolvedPort != nil {
                                        let addr = svc.resolvedAddresses.isEmpty ? "Host" : svc.resolvedAddresses.joined(separator: ", ")
                                        let port = svc.resolvedPort.map { ":\($0)" } ?? ""
                                        Text("Resolved: \(addr)\(port)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.cobalt)
                                    }

                                    if plugin.selectedServiceID == svc.id {
                                        if svc.txtEntries.isEmpty {
                                            Text("No TXT records advertised")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(LabTheme.secondaryText)
                                        } else {
                                            ForEach(svc.txtEntries, id: \.key) { pair in
                                                Text("\(pair.key) = \(pair.value)")
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(LabTheme.primaryText)
                                            }
                                        }
                                    } else if !svc.txtEntries.isEmpty {
                                        Text("Tap to resolve & inspect \(svc.txtEntries.count) TXT keys")
                                            .font(.system(size: 10))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LabTheme.cardSurface)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 190)
                .padding(6)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}
