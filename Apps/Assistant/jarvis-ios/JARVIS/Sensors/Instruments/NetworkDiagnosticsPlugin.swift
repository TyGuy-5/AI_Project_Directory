import SwiftUI
import Combine
import Foundation
import Network
import Security
import CryptoKit
import Darwin
import QuartzCore

struct SubnetHostItem: Identifiable {
    let id: String
    let ip: String
    let openPort: UInt16
    let latencyMs: Double
}

@MainActor
final class NetworkDiagnosticsPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.netDiagnostics"
    let title = "Network Diagnostics Suite"
    let subtitle = "DNS timing, TCP port probe, TLS cert inspector, HTTP waterfall, WoL & subnet sweep"
    let icon = "network.badge.shield.half.filled"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Full active IP diagnostic bench: measures DNS resolution latency, probes arbitrary TCP ports, extracts X.509 TLS certificate subject and SHA-256 fingerprint, breaks down HTTP/HTTPS request timing waterfalls, sends Wake-on-LAN UDP magic packets, and sweeps your local /24 subnet."
    let hardwareSource = "Network.framework NWConnection | Darwin getaddrinfo | Security SecTrust | URLSessionTaskMetrics"
    let usageTips = "Enter a hostname (e.g. apple.com) and tap Run Probe for DNS + TCP + TLS + HTTP waterfall metrics. Use WoL to wake a sleeping LAN workstation by MAC address, or Subnet Sweep to discover active local hosts."

    @Published var targetHost: String = "apple.com"
    @Published var targetPort: Int = 443
    @Published var dnsMs: Double? = nil
    @Published var resolvedIPs: [String] = []
    @Published var tcpProbeMs: Double? = nil
    @Published var tcpStateText: String = "--"
    @Published var httpStatusCode: Int? = nil
    @Published var httpTimingText: String = "--"
    @Published var tlsSummary: String = "--"
    @Published var tlsFingerprint: String = "--"
    @Published var isProbing: Bool = false

    @Published var wolMACAddress: String = "AA:BB:CC:DD:EE:FF"
    @Published var wolStatusText: String = "Ready"

    @Published var isSweeping: Bool = false
    @Published var sweepProgress: Double = 0.0
    @Published var activeHosts: [SubnetHostItem] = []

    private var capturedTLSInfo: (summary: String, fingerprint: String) = ("--", "--")

    func runFullProbe() {
        let host = targetHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }
        isProbing = true
        dnsMs = nil
        tcpProbeMs = nil
        tcpStateText = "Probing..."
        httpTimingText = "Measuring..."
        tlsSummary = "Inspecting..."
        tlsFingerprint = "--"

        Task {
            let dnsResult = await performDNSLookup(host: host)
            self.dnsMs = dnsResult.ms
            self.resolvedIPs = dnsResult.ips

            let tcpResult = await performTCPProbe(host: host, port: UInt16(clamping: targetPort))
            self.tcpProbeMs = tcpResult.ms
            self.tcpStateText = tcpResult.status

            await performHTTPAndTLSProbe(host: host, port: targetPort)
            self.isProbing = false
        }
    }

    private func performDNSLookup(host: String) async -> (ms: Double, ips: [String]) {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let start = CACurrentMediaTime()
                var hints = addrinfo(
                    ai_flags: 0,
                    ai_family: AF_UNSPEC,
                    ai_socktype: SOCK_STREAM,
                    ai_protocol: 0,
                    ai_addrlen: 0,
                    ai_canonname: nil,
                    ai_addr: nil,
                    ai_next: nil
                )
                var res: UnsafeMutablePointer<addrinfo>?
                let status = getaddrinfo(host, nil, &hints, &res)
                let elapsed = (CACurrentMediaTime() - start) * 1000.0
                var ips: [String] = []
                if status == 0, let first = res {
                    var ptr: UnsafeMutablePointer<addrinfo>? = first
                    while let cur = ptr {
                        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if let addr = cur.pointee.ai_addr,
                           getnameinfo(addr, cur.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 {
                            let ip = String(cString: buf)
                            if !ips.contains(ip) { ips.append(ip) }
                        }
                        ptr = cur.pointee.ai_next
                    }
                    freeaddrinfo(first)
                }
                cont.resume(returning: (elapsed, ips))
            }
        }
    }

    private nonisolated final class AtomicGate: @unchecked Sendable {
        private let lock = NSLock()
        private var fired = false
        func tryFire() -> Bool {
            lock.lock(); defer { lock.unlock() }
            if fired { return false }
            fired = true
            return true
        }
    }

    private func performTCPProbe(host: String, port: UInt16) async -> (ms: Double?, status: String) {
        await withCheckedContinuation { cont in
            let endpointPort = NWEndpoint.Port(rawValue: port) ?? .https
            let conn = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: .tcp)
            let start = CACurrentMediaTime()
            let queue = DispatchQueue(label: "com.sensorhub.tcpprobe")
            let gate = AtomicGate()

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard gate.tryFire() else { return }
                    let ms = (CACurrentMediaTime() - start) * 1000.0
                    conn.cancel()
                    cont.resume(returning: (ms, "OPEN"))
                case .failed(let err):
                    guard gate.tryFire() else { return }
                    conn.cancel()
                    cont.resume(returning: (nil, "CLOSED (\(err.localizedDescription))"))
                case .waiting(let err):
                    guard gate.tryFire() else { return }
                    conn.cancel()
                    cont.resume(returning: (nil, "WAIT (\(err.localizedDescription))"))
                default:
                    break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 3.5) {
                guard gate.tryFire() else { return }
                conn.cancel()
                cont.resume(returning: (nil, "TIMEOUT"))
            }
        }
    }

    private func performHTTPAndTLSProbe(host: String, port: Int) async {
        let scheme = (port == 80 || port == 8080) ? "http" : "https"
        guard let url = URL(string: "\(scheme)://\(host):\(port)/") else {
            httpTimingText = "Invalid URL"
            return
        }
        capturedTLSInfo = ("--", "--")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6.0
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"

        do {
            let (_, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse {
                httpStatusCode = http.statusCode
                let server = http.value(forHTTPHeaderField: "Server") ?? "--"
                let ct = http.value(forHTTPHeaderField: "Content-Type") ?? "--"
                httpTimingText = "HTTP \(http.statusCode) | Server: \(server) | \(ct)"
            }
            tlsSummary = capturedTLSInfo.summary
            tlsFingerprint = capturedTLSInfo.fingerprint
        } catch {
            httpTimingText = "HTTP Error: \(error.localizedDescription)"
        }
    }

    func sendWakeOnLAN() {
        let cleaned = wolMACAddress
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count == 12 else {
            wolStatusText = "Enter 6-byte MAC (AA:BB:CC:DD:EE:FF)"
            return
        }
        var macBytes: [UInt8] = []
        for i in stride(from: 0, to: 12, by: 2) {
            let start = cleaned.index(cleaned.startIndex, offsetBy: i)
            let end = cleaned.index(start, offsetBy: 2)
            guard let byte = UInt8(cleaned[start..<end], radix: 16) else {
                wolStatusText = "Invalid hex in MAC"
                return
            }
            macBytes.append(byte)
        }
        var packet = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: macBytes) }
        let magicPacket = packet

        let broadcastHost = NWEndpoint.Host("255.255.255.255")
        let conn = NWConnection(host: broadcastHost, port: 9, using: .udp)
        conn.stateUpdateHandler = { [weak self] state in
            if case .ready = state {
                conn.send(content: magicPacket, completion: .contentProcessed { err in
                    conn.cancel()
                    Task { @MainActor [weak self] in
                        self?.wolStatusText = err == nil ? "Magic packet sent (102 bytes)" : "WoL error: \(err!.localizedDescription)"
                    }
                })
            } else if case .failed(let err) = state {
                conn.cancel()
                Task { @MainActor [weak self] in
                    self?.wolStatusText = "WoL failed: \(err.localizedDescription)"
                }
            }
        }
        conn.start(queue: DispatchQueue(label: "com.sensorhub.wol"))
    }

    func startSubnetSweep(localIP: String) {
        let parts = localIP.split(separator: ".")
        guard parts.count == 4 else {
            tcpStateText = "Connect to Wi-Fi for /24 sweep"
            return
        }
        let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
        isSweeping = true
        sweepProgress = 0
        activeHosts.removeAll()

        Task {
            let ports: [UInt16] = [80, 443, 22, 53, 445, 5000]
            for batchStart in stride(from: 1, through: 254, by: 24) {
                guard self.isSweeping else { break }
                let batchEnd = min(254, batchStart + 23)
                await withTaskGroup(of: SubnetHostItem?.self) { group in
                    for octet in batchStart...batchEnd {
                        let ip = "\(prefix).\(octet)"
                        group.addTask {
                            for p in ports {
                                if let ms = await Self.quickConnect(ip: ip, port: p) {
                                    return SubnetHostItem(id: ip, ip: ip, openPort: p, latencyMs: ms)
                                }
                            }
                            return nil
                        }
                    }
                    for await found in group {
                        if let found {
                            self.activeHosts.append(found)
                        }
                    }
                }
                self.sweepProgress = Double(batchEnd) / 254.0
            }
            self.activeHosts.sort { $0.ip.localizedStandardCompare($1.ip) == .orderedAscending }
            self.isSweeping = false
        }
    }

    nonisolated private static func quickConnect(ip: String, port: UInt16) async -> Double? {
        await withCheckedContinuation { cont in
            let endpointPort = NWEndpoint.Port(rawValue: port) ?? .http
            let conn = NWConnection(host: NWEndpoint.Host(ip), port: endpointPort, using: .tcp)
            let start = CACurrentMediaTime()
            let queue = DispatchQueue(label: "com.sensorhub.sweep")
            let gate = AtomicGate()
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard gate.tryFire() else { return }
                    let ms = (CACurrentMediaTime() - start) * 1000.0
                    conn.cancel()
                    cont.resume(returning: ms)
                case .failed:
                    guard gate.tryFire() else { return }
                    conn.cancel()
                    cont.resume(returning: nil)
                default:
                    break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 0.35) {
                guard gate.tryFire() else { return }
                conn.cancel()
                cont.resume(returning: nil)
            }
        }
    }

    func pause() {
        isSweeping = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(NetworkDiagnosticsView(plugin: self, context: context, compact: compact))
    }
}

extension NetworkDiagnosticsPlugin: URLSessionTaskDelegate {
    nonisolated func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if let trust = challenge.protectionSpace.serverTrust,
           let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
           let leaf = chain.first {
            let subject = SecCertificateCopySubjectSummary(leaf) as String? ?? "Unknown Cert"
            let der = SecCertificateCopyData(leaf) as Data
            let digest = SHA256.hash(data: der)
            let hex = digest.prefix(8).map { String(format: "%02X", $0) }.joined(separator: ":")
            Task { @MainActor [weak self] in
                self?.capturedTLSInfo = ("\(subject) (chain: \(chain.count))", "SHA256 \(hex)...")
            }
        }
        completionHandler(.performDefaultHandling, nil)
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let m = metrics.transactionMetrics.first else { return }
        let dns = (m.domainLookupEndDate?.timeIntervalSince(m.domainLookupStartDate ?? Date()) ?? 0) * 1000
        let tcp = (m.connectEndDate?.timeIntervalSince(m.connectStartDate ?? Date()) ?? 0) * 1000
        let tls = (m.secureConnectionEndDate?.timeIntervalSince(m.secureConnectionStartDate ?? Date()) ?? 0) * 1000
        let ttfb = (m.responseStartDate?.timeIntervalSince(m.requestStartDate ?? Date()) ?? 0) * 1000
        let proto = m.networkProtocolName ?? "http"
        let text = String(format: "%@ | DNS %.0fms | TCP %.0fms | TLS %.0fms | TTFB %.0fms", proto, dns, tcp, tls, ttfb)
        Task { @MainActor [weak self] in
            self?.httpTimingText = text
        }
    }
}

private struct NetworkDiagnosticsView: View {
    @ObservedObject var plugin: NetworkDiagnosticsPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Host or IP", text: $plugin.targetHost)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Port", value: $plugin.targetPort, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 64)
                Button(plugin.isProbing ? "..." : "Probe") { plugin.runFullProbe() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "DNS", value: plugin.dnsMs.map { String(format: "%.1f ms", $0) } ?? "--")
                MetricCell(label: "TCP \(plugin.targetPort)", value: plugin.tcpProbeMs.map { String(format: "%.1f ms", $0) } ?? plugin.tcpStateText)
                MetricCell(label: "HTTP", value: plugin.httpStatusCode.map { "\($0)" } ?? "--")
            }

            if !compact {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WATERFALL: \(plugin.httpTimingText)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text("TLS: \(plugin.tlsSummary) | \(plugin.tlsFingerprint)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    if !plugin.resolvedIPs.isEmpty {
                        Text("IPs: \(plugin.resolvedIPs.prefix(3).joined(separator: ", "))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(LabTheme.teal)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 8) {
                    TextField("WoL MAC", text: $plugin.wolMACAddress)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                    Button("Send WoL") { plugin.sendWakeOnLAN() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(LabTheme.amber.opacity(0.14))
                        .foregroundStyle(LabTheme.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Text("WoL: \(plugin.wolStatusText)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)

                HStack {
                    Button(plugin.isSweeping ? String(format: "Sweeping %.0f%%", plugin.sweepProgress * 100) : "Sweep /24 Subnet") {
                        let ip = context.sysRadio?.localIPv4 ?? "--"
                        plugin.startSubnetSweep(localIP: ip)
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(LabTheme.emerald.opacity(0.14))
                    .foregroundStyle(LabTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    Spacer()
                    Text("\(plugin.activeHosts.count) live hosts")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                }

                if !plugin.activeHosts.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(plugin.activeHosts) { h in
                                HStack {
                                    Text(h.ip)
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    Spacer()
                                    Text(":\(h.openPort) (\(String(format: "%.0fms", h.latencyMs)))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(height: 110)
                }
            }
        }
    }
}
