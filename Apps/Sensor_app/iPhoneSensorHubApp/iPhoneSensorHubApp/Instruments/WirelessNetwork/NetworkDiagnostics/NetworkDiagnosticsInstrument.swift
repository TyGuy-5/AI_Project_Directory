import Foundation
import SwiftUI

extension NetworkDiagnosticsPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.netDiagnostics",
            title: "Network Diagnostics & Speed Test",
            subtitle: "DNS, TCP, TLS, HTTP Waterfall, Speed Test, WoL & Sweep",
            symbol: "network.badge.shield.half.filled",
            accentHex: 0x1459C7,
            category: .wirelessNetwork,
            tags: [.network, .tools],
            resources: [],
            permissions: [.localNetwork],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Unified active network testing suite: DNS lookup timing, TCP port probe, X.509 TLS certificate inspector, HTTP waterfall metrics, multi-payload internet speed & latency benchmark, Wake-on-LAN UDP magic packets, and /24 subnet discovery.",
            hardwareSource: "Network.framework NWConnection | Darwin getaddrinfo | SecTrust | URLSessionTaskMetrics",
            usageTips: "Use Probe & TLS for endpoint checks, Speed Test for throughput/jitter benchmarks, or Sweep & WoL on Wi-Fi. Note: iOS broadcasts to 255.255.255.255 may require a multicast entitlement."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(NetworkDiagnosticsView(plugin: self, context: context, compact: compact))
    }
}
