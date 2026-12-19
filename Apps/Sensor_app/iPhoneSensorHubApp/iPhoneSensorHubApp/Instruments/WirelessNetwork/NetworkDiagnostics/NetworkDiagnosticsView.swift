import SwiftUI
import Combine
import Foundation
import Network
import Security
import CryptoKit
import Darwin
import QuartzCore

struct NetworkDiagnosticsView: View {
    @ObservedObject var plugin: NetworkDiagnosticsPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: NetDiagTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            switch plugin.activeTab {
            case .probe:
                probeSection
            case .speed:
                speedSection
            case .lan:
                lanSection
            }
        }
    }

    private var probeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Host or IP", text: $plugin.targetHost)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Port", text: $plugin.targetPortText)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 64)
                Button(plugin.isProbing ? "..." : "Probe") { plugin.runFullProbe() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: plugin.isProbing))
                    .disabled(plugin.isProbing)
            }

            HStack(spacing: 8) {
                MetricCell(label: "DNS", value: plugin.dnsMs.map { String(format: "%.1f ms", $0) } ?? "--")
                MetricCell(label: "TCP \(plugin.targetPortText)", value: plugin.tcpProbeMs.map { String(format: "%.1f ms", $0) } ?? plugin.tcpStateText)
                MetricCell(label: "HTTP", value: plugin.httpStatusCode.map { "\($0)" } ?? "--")
            }

            if !compact {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WATERFALL: \(plugin.httpWaterfallText)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.httpHeaderText)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Text("TLS: \(plugin.tlsSummary) | \(plugin.tlsFingerprint)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    if !plugin.resolvedIPs.isEmpty {
                        Text("IPs: \(plugin.resolvedIPs.prefix(3).joined(separator: ", "))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(LabTheme.teal)
                    }
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var speedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: SpeedTestFileType.allCases, selection: $plugin.selectedFileType, title: \.shortLabel, accent: LabTheme.teal)

            HStack {
                Text(plugin.selectedFileType.rawValue)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(plugin.isSpeedTesting ? "Testing..." : "Run Speed Test") { plugin.runSpeedTest() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, isActive: plugin.isSpeedTesting))
                    .disabled(plugin.isSpeedTesting)
            }

            if plugin.isSpeedTesting { ProgressView(value: plugin.speedProgress).tint(LabTheme.teal) }

            Text(plugin.speedStatusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.primaryText)

            if let res = plugin.lastSpeedResult {
                HStack(spacing: 8) {
                    MetricCell(label: "THROUGHPUT", value: String(format: "%.1f Mbps", res.downloadMbps))
                    MetricCell(label: "TRANSFER", value: String(format: "%.2f MB/s", res.downloadMBps))
                    MetricCell(label: "PING / JIT", value: String(format: "%.0f / %.1f ms", res.latencyMs, res.jitterMs))
                }
            }

            if !compact && !plugin.speedHistory.isEmpty {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(plugin.speedHistory) { item in
                            HStack {
                                Text(item.fileType.shortLabel).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.teal).frame(width: 56, alignment: .leading)
                                Text(String(format: "%.1f Mbps (%.2f MB/s)", item.downloadMbps, item.downloadMBps)).font(.system(size: 11, design: .monospaced))
                                Spacer()
                                Text(String(format: "%.0f ms", item.latencyMs)).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            }
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(LabTheme.wellSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(maxHeight: 110)
            }
        }
    }

    private var lanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("WoL MAC", text: $plugin.wolMACAddress)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
                    .font(.system(size: 11, design: .monospaced))
                Button("Send WoL") { plugin.sendWakeOnLAN() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
            }
            Text("WoL: \(plugin.wolStatusText)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)

            HStack {
                Button(plugin.isSweeping ? String(format: "Stop (%.0f%%)", plugin.sweepProgress * 100) : "Sweep /24 Subnet") {
                    plugin.toggleSubnetSweep(localIP: context.localIPv4Provider?() ?? "--")
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isSweeping ? LabTheme.crimson : LabTheme.emerald, isActive: plugin.isSweeping))
                Spacer()
                Text(plugin.sweepStatusText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            }

            if !compact && !plugin.activeHosts.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(plugin.activeHosts) { h in
                            HStack {
                                Text(h.ip).font(.system(size: 11, weight: .bold, design: .monospaced))
                                Spacer()
                                Text(":\(h.openPort) (\(String(format: "%.0fms", h.latencyMs)))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(LabTheme.secondaryText)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(LabTheme.wellSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(maxHeight: 130)
            }
        }
    }
}
