import SwiftUI
import Combine
import Foundation
import Network
import Security
import CryptoKit
import Darwin
import QuartzCore

// MARK: - Unified Network Diagnostics Suite (Probe/TLS + Subnet Sweep + WoL + Speed Test)

enum NetDiagTab: String, CaseIterable, Identifiable {
    case probe = "Probe & TLS"
    case speed = "Speed Test"
    case lan = "Sweep & WoL"
    var id: String { rawValue }
}

struct SubnetHostItem: Identifiable {
    let id: String
    let ip: String
    let openPort: UInt16
    let latencyMs: Double
}

enum SpeedTestFileType: String, CaseIterable, Identifiable {
    case jsonAPI = "JSON / Text (256 KB)"
    case imagePayload = "Image / JPEG (2 MB)"
    case binaryVideo = "Video / Binary (10 MB)"
    case compressedArchive = "Archive / Bulk (25 MB)"
    var id: String { rawValue }
    var byteTarget: Int {
        switch self {
        case .jsonAPI: return 262_144
        case .imagePayload: return 2_097_152
        case .binaryVideo: return 10_485_760
        case .compressedArchive: return 26_214_400
        }
    }
    var shortLabel: String {
        switch self {
        case .jsonAPI: return "JSON"
        case .imagePayload: return "Image"
        case .binaryVideo: return "Video"
        case .compressedArchive: return "Archive"
        }
    }
}

struct SpeedTestResult: Identifiable, Sendable {
    let id = UUID()
    let fileType: SpeedTestFileType
    let downloadMbps: Double
    let downloadMBps: Double
    let latencyMs: Double
    let jitterMs: Double
    let bytesTransferred: Int
    let usedFallback: Bool
}

@MainActor
final class NetworkDiagnosticsPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.netDiagnostics"
    let title = "Network Diagnostics & Speed Test"
    let subtitle = "DNS, TCP, TLS, HTTP Waterfall, Speed Test, WoL & Sweep"
    let icon = "network.badge.shield.half.filled"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Unified active network testing suite: DNS lookup timing, TCP port probe, X.509 TLS certificate inspector, HTTP waterfall metrics, multi-payload internet speed & latency benchmark, Wake-on-LAN UDP magic packets, and /24 subnet discovery."
    let hardwareSource = "Network.framework NWConnection | Darwin getaddrinfo | SecTrust | URLSessionTaskMetrics"
    let usageTips = "Use Probe & TLS for endpoint checks, Speed Test for throughput/jitter benchmarks, or Sweep & WoL on Wi-Fi. Note: iOS broadcasts to 255.255.255.255 may require a multicast entitlement."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isProbing || isSweeping || isSpeedTesting }

    @Published var activeTab: NetDiagTab = .probe

    // Probe / TLS state
    @Published var targetHost: String = "apple.com"
    @Published var targetPortText: String = "443"
    @Published var dnsMs: Double? = nil
    @Published var resolvedIPs: [String] = []
    @Published var tcpProbeMs: Double? = nil
    @Published var tcpStateText: String = "--"
    @Published var httpStatusCode: Int? = nil
    @Published var httpWaterfallText: String = "--"
    @Published var httpHeaderText: String = "--"
    @Published var tlsSummary: String = "--"
    @Published var tlsFingerprint: String = "--"
    @Published var isProbing: Bool = false

    // Speed test state (absorbed from core)
    @Published var selectedFileType: SpeedTestFileType = .imagePayload
    @Published var isSpeedTesting: Bool = false
    @Published var speedProgress: Double = 0
    @Published var speedStatusText: String = "Select a payload profile and run benchmark"
    @Published var lastSpeedResult: SpeedTestResult? = nil
    @Published var speedHistory: [SpeedTestResult] = []

    // WoL & Subnet Sweep state
    @Published var wolMACAddress: String = "AA:BB:CC:DD:EE:FF"
    @Published var wolStatusText: String = "Ready"
    @Published var isSweeping: Bool = false
    @Published var sweepProgress: Double = 0.0
    @Published var sweepStatusText: String = "Tap Sweep to scan local /24 subnet"
    @Published var activeHosts: [SubnetHostItem] = []

    private var capturedTLSInfo: (summary: String, fingerprint: String) = ("--", "--")
    private var probeTask: Task<Void, Never>? = nil
    private var speedTask: Task<Void, Never>? = nil
    private var sweepTask: Task<Void, Never>? = nil
    private var activeURLSession: URLSession? = nil
    private var activeProbeConn: NWConnection? = nil
    nonisolated private static let sharedNetQueue = DispatchQueue(label: "com.sensorhub.netdiag", qos: .userInitiated, attributes: .concurrent)
    private weak var boundContext: SharedSensorContext?

    private var parsedPort: Int {
        max(1, min(65535, Int(targetPortText.filter(\.isNumber)) ?? 443))
    }

    func runFullProbe() {
        guard !isProbing else { return }
        let host = targetHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }
        let port = parsedPort

        isProbing = true
        dnsMs = nil
        resolvedIPs = []
        tcpProbeMs = nil
        tcpStateText = "Probing..."
        httpStatusCode = nil
        httpWaterfallText = "Measuring..."
        httpHeaderText = "--"
        tlsSummary = "Inspecting..."
        tlsFingerprint = "--"
        boundContext?.setPluginActive(id, isActive: true)

        probeTask = Task { [weak self] in
            guard let self else { return }
            let dnsResult = await self.performDNSLookup(host: host)
            if Task.isCancelled { return }
            self.dnsMs = dnsResult.ms
            self.resolvedIPs = dnsResult.ips

            let tcpResult = await self.performTCPProbe(host: host, port: UInt16(port))
            if Task.isCancelled { return }
            self.tcpProbeMs = tcpResult.ms
            self.tcpStateText = tcpResult.status

            await self.performHTTPAndTLSProbe(host: host, port: port)
            self.isProbing = false
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    private func performDNSLookup(host: String) async -> (ms: Double, ips: [String]) {
        await withCheckedContinuation { cont in
            Self.sharedNetQueue.async {
                let start = CACurrentMediaTime()
                var hints = addrinfo(
                    ai_flags: 0, ai_family: AF_UNSPEC, ai_socktype: SOCK_STREAM, ai_protocol: 0,
                    ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil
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
            activeProbeConn = conn
            let start = CACurrentMediaTime()
            let gate = AtomicGate()

            conn.stateUpdateHandler = { [weak conn] state in
                switch state {
                case .ready:
                    guard gate.tryFire() else { return }
                    let ms = (CACurrentMediaTime() - start) * 1000.0
                    conn?.cancel()
                    cont.resume(returning: (ms, "OPEN"))
                case .failed(let err):
                    guard gate.tryFire() else { return }
                    conn?.cancel()
                    cont.resume(returning: (nil, "CLOSED (\(err.localizedDescription))"))
                default:
                    break
                }
            }
            conn.start(queue: Self.sharedNetQueue)
            Self.sharedNetQueue.asyncAfter(deadline: .now() + 3.5) { [weak conn] in
                guard gate.tryFire() else { return }
                conn?.cancel()
                cont.resume(returning: (nil, "TIMEOUT"))
            }
        }
    }

    private func performHTTPAndTLSProbe(host: String, port: Int) async {
        let scheme = (port == 80 || port == 8080) ? "http" : "https"
        let hostForURL = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        guard let url = URL(string: "\(scheme)://\(hostForURL):\(port)/") else {
            httpWaterfallText = "Invalid URL"
            tlsSummary = "--"
            return
        }
        capturedTLSInfo = ("--", "--")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6.0
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        activeURLSession = session
        defer {
            session.invalidateAndCancel()
            if activeURLSession === session { activeURLSession = nil }
        }

        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"

        do {
            let (_, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse {
                httpStatusCode = http.statusCode
                let server = http.value(forHTTPHeaderField: "Server") ?? "--"
                let ct = http.value(forHTTPHeaderField: "Content-Type") ?? "--"
                httpHeaderText = "HTTP \(http.statusCode) | Server: \(server) | \(ct)"
            }
            tlsSummary = capturedTLSInfo.summary
            tlsFingerprint = capturedTLSInfo.fingerprint
        } catch {
            httpHeaderText = "HTTP Error: \(error.localizedDescription)"
            tlsSummary = scheme == "http" ? "Plaintext HTTP (no TLS)" : "TLS unavailable"
        }
    }

    // MARK: Speed Test (Absorbed from Core)

    func runSpeedTest() {
        guard !isSpeedTesting else { return }
        let profile = selectedFileType
        isSpeedTesting = true
        speedProgress = 0.1
        speedStatusText = "Measuring latency and downloading \(profile.rawValue)..."
        boundContext?.setPluginActive(id, isActive: true)

        speedTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isSpeedTesting = false
                self.speedProgress = 1.0
                self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
            }
            let config = URLSessionConfiguration.ephemeral
            config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            config.timeoutIntervalForRequest = 20.0
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }

            var pingsMs: [Double] = []
            if let pingURL = URL(string: "https://speed.cloudflare.com/__down?bytes=1") {
                for _ in 0..<3 {
                    if Task.isCancelled { return }
                    let t0 = CACurrentMediaTime()
                    var req = URLRequest(url: pingURL)
                    req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                    if (try? await session.data(for: req)) != nil {
                        pingsMs.append((CACurrentMediaTime() - t0) * 1000.0)
                    }
                }
            }
            if Task.isCancelled { return }
            let avgLatency = pingsMs.isEmpty ? 0.0 : pingsMs.reduce(0, +) / Double(pingsMs.count)
            let jitter: Double = {
                guard pingsMs.count >= 2 else { return 0.0 }
                var diffs: [Double] = []
                for i in 1..<pingsMs.count { diffs.append(abs(pingsMs[i] - pingsMs[i - 1])) }
                return diffs.reduce(0, +) / Double(diffs.count)
            }()
            self.speedProgress = 0.35

            let endpoints: [(String, Bool)] = [
                ("https://speed.cloudflare.com/__down?bytes=\(profile.byteTarget)", false),
                ("https://proof.ovh.net/files/1Mb.dat", true)
            ]
            var downloadedBytes = 0
            var elapsedSec = 0.0
            var usedFallback = false

            for (ep, isFallback) in endpoints {
                if Task.isCancelled { return }
                guard let url = URL(string: ep) else { continue }
                var req = URLRequest(url: url)
                req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                let start = CACurrentMediaTime()
                if let (data, resp) = try? await session.data(for: req),
                   let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                   !data.isEmpty {
                    elapsedSec = Swift.max(0.001, CACurrentMediaTime() - start)
                    downloadedBytes = data.count
                    usedFallback = isFallback
                    break
                }
            }
            if Task.isCancelled { return }
            guard downloadedBytes > 0, elapsedSec > 0 else {
                self.speedStatusText = "Speed test unreachable (check internet connection)"
                return
            }
            let mbps = (Double(downloadedBytes) * 8.0) / (elapsedSec * 1_000_000.0)
            let mBps = Double(downloadedBytes) / (elapsedSec * 1_048_576.0)
            let res = SpeedTestResult(fileType: profile, downloadMbps: mbps, downloadMBps: mBps, latencyMs: avgLatency, jitterMs: jitter, bytesTransferred: downloadedBytes, usedFallback: usedFallback)
            self.lastSpeedResult = res
            self.speedHistory.insert(res, at: 0)
            if self.speedHistory.count > 12 { self.speedHistory.removeLast() }
            let note = usedFallback ? " (1 MB fallback)" : ""
            self.speedStatusText = String(format: "%@: %.1f Mbps (%.2f MB/s) | %.0f ms ping%@", profile.shortLabel, mbps, mBps, avgLatency, note)
        }
    }

    // MARK: WoL & Subnet Sweep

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

        let conn = NWConnection(host: NWEndpoint.Host("255.255.255.255"), port: 9, using: .udp)
        let gate = AtomicGate()
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            if case .ready = state {
                guard gate.tryFire(), let conn else { return }
                conn.send(content: magicPacket, completion: .contentProcessed { err in
                    conn.cancel()
                    Task { @MainActor [weak self] in
                        self?.wolStatusText = err == nil ? "Magic packet sent (102 bytes)" : "WoL error: \(err!.localizedDescription)"
                    }
                })
            } else if case .failed(let err) = state {
                guard gate.tryFire() else { return }
                conn?.cancel()
                Task { @MainActor [weak self] in
                    self?.wolStatusText = "WoL failed: \(err.localizedDescription)"
                }
            }
        }
        conn.start(queue: Self.sharedNetQueue)
        Self.sharedNetQueue.asyncAfter(deadline: .now() + 2.5) { [weak self, weak conn] in
            guard gate.tryFire() else { return }
            conn?.cancel()
            Task { @MainActor [weak self] in
                self?.wolStatusText = "WoL timed out (broadcast may need entitlement)"
            }
        }
    }

    func toggleSubnetSweep(localIP: String) {
        if isSweeping {
            sweepTask?.cancel()
            isSweeping = false
            sweepStatusText = "Sweep cancelled (\(activeHosts.count) found)"
            boundContext?.setPluginActive(id, isActive: isRunning)
            return
        }
        let parts = localIP.split(separator: ".")
        guard parts.count == 4 else {
            sweepStatusText = "Connect to Wi-Fi IPv4 for /24 sweep"
            return
        }
        let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
        isSweeping = true
        sweepProgress = 0
        activeHosts.removeAll()
        sweepStatusText = "Sweeping \(prefix).1–254..."
        boundContext?.setPluginActive(id, isActive: true)

        sweepTask = Task { [weak self] in
            guard let self else { return }
            let ports: [UInt16] = [80, 443, 22, 53, 445, 5000]
            for batchStart in stride(from: 1, through: 254, by: 24) {
                if Task.isCancelled || !self.isSweeping { break }
                let batchEnd = min(254, batchStart + 23)
                await withTaskGroup(of: SubnetHostItem?.self) { group in
                    for octet in batchStart...batchEnd {
                        let ip = "\(prefix).\(octet)"
                        group.addTask {
                            await Self.probeFirstOpenPort(ip: ip, ports: ports)
                        }
                    }
                    for await found in group {
                        if let found { self.activeHosts.append(found) }
                    }
                }
                self.sweepProgress = Double(batchEnd) / 254.0
            }
            self.activeHosts.sort { $0.ip.localizedStandardCompare($1.ip) == .orderedAscending }
            self.isSweeping = false
            self.sweepStatusText = "\(self.activeHosts.count) active hosts discovered"
            self.boundContext?.setPluginActive(self.id, isActive: self.isRunning)
        }
    }

    nonisolated private static func probeFirstOpenPort(ip: String, ports: [UInt16]) async -> SubnetHostItem? {
        await withTaskGroup(of: SubnetHostItem?.self) { group in
            for p in ports {
                group.addTask {
                    if let ms = await quickConnect(ip: ip, port: p) {
                        return SubnetHostItem(id: ip, ip: ip, openPort: p, latencyMs: ms)
                    }
                    return nil
                }
            }
            for await hit in group {
                if let hit {
                    group.cancelAll()
                    return hit
                }
            }
            return nil
        }
    }

    nonisolated private static func quickConnect(ip: String, port: UInt16) async -> Double? {
        await withCheckedContinuation { cont in
            let endpointPort = NWEndpoint.Port(rawValue: port) ?? .http
            let conn = NWConnection(host: NWEndpoint.Host(ip), port: endpointPort, using: .tcp)
            let start = CACurrentMediaTime()
            let gate = AtomicGate()
            conn.stateUpdateHandler = { [weak conn] state in
                switch state {
                case .ready:
                    guard gate.tryFire() else { return }
                    let ms = (CACurrentMediaTime() - start) * 1000.0
                    conn?.cancel()
                    cont.resume(returning: ms)
                case .failed:
                    guard gate.tryFire() else { return }
                    conn?.cancel()
                    cont.resume(returning: nil)
                default:
                    break
                }
            }
            conn.start(queue: sharedNetQueue)
            sharedNetQueue.asyncAfter(deadline: .now() + 0.35) { [weak conn] in
                guard gate.tryFire() else { return }
                conn?.cancel()
                cont.resume(returning: nil)
            }
        }
    }

    func pause() {
        probeTask?.cancel(); probeTask = nil
        speedTask?.cancel(); speedTask = nil
        sweepTask?.cancel(); sweepTask = nil
        activeProbeConn?.cancel(); activeProbeConn = nil
        activeURLSession?.invalidateAndCancel(); activeURLSession = nil
        isProbing = false
        isSpeedTesting = false
        isSweeping = false
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(NetworkDiagnosticsView(plugin: self, context: context, compact: compact))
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
            let summary = "\(subject) (chain: \(chain.count))"
            let fp = "SHA256 \(hex)..."
            Task { @MainActor [weak self] in
                self?.capturedTLSInfo = (summary, fp)
                self?.tlsSummary = summary
                self?.tlsFingerprint = fp
            }
        }
        completionHandler(.performDefaultHandling, nil)
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let m = metrics.transactionMetrics.first else { return }
        func delta(_ a: Date?, _ b: Date?) -> Double {
            guard let a, let b else { return 0 }
            return Swift.max(0, b.timeIntervalSince(a) * 1000.0)
        }
        let dns = delta(m.domainLookupStartDate, m.domainLookupEndDate)
        let tcp = delta(m.connectStartDate, m.connectEndDate)
        let tls = delta(m.secureConnectionStartDate, m.secureConnectionEndDate)
        let ttfb = delta(m.requestStartDate, m.responseStartDate)
        let proto = m.networkProtocolName ?? "http"
        let text = String(format: "%@ | DNS %.0fms | TCP %.0fms | TLS %.0fms | TTFB %.0fms", proto, dns, tcp, tls, ttfb)
        Task { @MainActor [weak self] in
            self?.httpWaterfallText = text
        }
    }
}

private struct NetworkDiagnosticsView: View {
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
                    plugin.toggleSubnetSweep(localIP: context.sysRadio?.localIPv4 ?? "--")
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
