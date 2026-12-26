import Foundation
import Observation

// MARK: - Companion API Models

enum CompanionConnectionState: Equatable, Sendable {
    case unpaired
    case offlineFallback
    case connecting
    case connected
    case atsBlocked(String)

    var label: String {
        switch self {
        case .unpaired: return "UNPAIRED (OFFLINE)"
        case .offlineFallback: return "OFFLINE FALLBACK"
        case .connecting: return "SYNCING..."
        case .connected: return "LINKED"
        case .atsBlocked: return "ATS BLOCKED"
        }
    }
}

struct CompanionHealth: Codable, Equatable, Sendable {
    let status: String
    let version: String?
    let provider: String?
    let degradedMode: Bool?
    let schedulerActive: Bool?

    enum CodingKeys: String, CodingKey {
        case status
        case version
        case provider
        case degradedMode = "degraded_mode"
        case schedulerActive = "scheduler_active"
    }
}

struct CompanionToolInfo: Identifiable, Codable, Equatable, Sendable {
    let name: String
    let description: String
    let usage: String?

    var id: String { name }
}

struct CompanionScheduleItem: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let name: String?
    let scheduleType: String?
    let expr: String?
    let prompt: String?
    let enabled: Bool?
    let nextRun: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case scheduleType = "type"
        case expr
        case prompt
        case enabled
        case nextRun = "next_run"
    }
}

enum CompanionEndpointError: LocalizedError, Equatable {
    case emptyURL
    case malformedURL
    case unsupportedScheme(String)
    case insecureRemoteTransport(host: String, suggestedURL: String)

    var errorDescription: String? {
        switch self {
        case .emptyURL:
            return "Enter a macOS Jarvis server URL (e.g. http://macbook.local:5000 or https://mac.tailnet.ts.net)."
        case .malformedURL:
            return "Invalid companion URL format."
        case .unsupportedScheme(let scheme):
            return "Unsupported URL scheme '\(scheme)'. Use https:// (or http:// on local LAN only)."
        case .insecureRemoteTransport(let host, let suggested):
            return "Blocked insecure http:// for non-local/Tailscale host '\(host)' (iOS ATS only allows local LAN HTTP). Enable HTTPS on your Mac with `tailscale serve --bg 5000` and connect via \(suggested)."
        }
    }
}

// MARK: - CompanionLinkService

/// Authenticated HTTP/HTTPS bridge to the macOS J.A.R.V.I.S. Web HUD (`jarvis/web/app.py`).
/// Enforces iOS ATS transport rules (`https://` required for remote & Tailscale CGNAT `100.64.0.0/10` hosts)
/// and falls back transparently to 100% offline `OfflineBrain` / `LocalLLMService` whenever unreachable.
@MainActor
@Observable
final class CompanionLinkService {
    var hostURL: String {
        didSet {
            UserDefaults.standard.set(hostURL, forKey: Self.hostKey)
            revalidateConfiguration()
        }
    }

    var phoneToken: String {
        didSet {
            UserDefaults.standard.set(phoneToken, forKey: Self.tokenKey)
            revalidateConfiguration()
        }
    }

    var companionEnabled: Bool {
        didSet {
            UserDefaults.standard.set(companionEnabled, forKey: Self.enabledKey)
            revalidateConfiguration()
        }
    }

    var preferCompanionForChat: Bool {
        didSet {
            UserDefaults.standard.set(preferCompanionForChat, forKey: Self.preferChatKey)
        }
    }

    private(set) var connectionState: CompanionConnectionState = .unpaired
    private(set) var lastError: String?
    private(set) var lastSyncDate: Date?
    private(set) var health: CompanionHealth?
    private(set) var remoteTools: [CompanionToolInfo] = []
    private(set) var remoteSchedules: [CompanionScheduleItem] = []

    @ObservationIgnored
    private let safetyGuard: SafetyGuard?

    @ObservationIgnored
    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 12
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private static let hostKey = "jarvis.companion.hostURL"
    private static let tokenKey = "jarvis.companion.phoneToken"
    private static let enabledKey = "jarvis.companion.enabled"
    private static let preferChatKey = "jarvis.companion.preferChat"

    init(safetyGuard: SafetyGuard? = nil) {
        self.safetyGuard = safetyGuard
        let defaults = UserDefaults.standard
        self.hostURL = defaults.string(forKey: Self.hostKey) ?? ""
        self.phoneToken = defaults.string(forKey: Self.tokenKey) ?? ""
        self.companionEnabled = defaults.bool(forKey: Self.enabledKey)
        if defaults.object(forKey: Self.preferChatKey) == nil {
            self.preferCompanionForChat = true
        } else {
            self.preferCompanionForChat = defaults.bool(forKey: Self.preferChatKey)
        }
        revalidateConfiguration()
    }

    var isPaired: Bool {
        let hasToken = !phoneToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if case .success = validateEndpointURL(hostURL), hasToken {
            return true
        }
        return false
    }

    var isConnected: Bool {
        if case .connected = connectionState { return true }
        return false
    }

    var maskedTokenPreview: String {
        let trimmed = phoneToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "(not paired)" }
        if trimmed.count <= 8 { return "••••" }
        return "\(trimmed.prefix(4))••••\(trimmed.suffix(4))"
    }

    // MARK: - ATS & Tailscale Validation

    func validateEndpointURL(_ rawInput: String) -> Result<URL, CompanionEndpointError> {
        var raw = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return .failure(.emptyURL) }
        while raw.hasSuffix("/") { raw.removeLast() }

        let lower = raw.lowercased()
        let hasScheme = lower.contains("://")
        if !hasScheme {
            let probe = raw.split(separator: "/").first.map(String.init) ?? raw
            let hostPart = Self.extractHostOnly(fromAuthority: probe)
            let scheme = Self.isLocalNetworkingHost(hostPart) ? "http" : "https"
            raw = "\(scheme)://\(raw)"
        }

        guard let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return .failure(.malformedURL)
        }

        guard scheme == "http" || scheme == "https" else {
            return .failure(.unsupportedScheme(scheme))
        }

        if scheme == "http" && !Self.isLocalNetworkingHost(host) {
            var httpsComponents = components
            httpsComponents.scheme = "https"
            if httpsComponents.port == 5000 {
                httpsComponents.port = nil
            }
            let suggested = httpsComponents.string ?? "https://\(host)"
            return .failure(.insecureRemoteTransport(host: host, suggestedURL: suggested))
        }

        guard let finalURL = components.url else {
            return .failure(.malformedURL)
        }
        return .success(finalURL)
    }

    /// Returns true ONLY for hosts permitted under `NSAllowsLocalNetworking`:
    /// localhost, loopback, `.local` mDNS, and RFC1918 / link-local IPv4 ranges.
    /// Explicitly returns `false` for Tailscale CGNAT `100.64.0.0/10`, `.ts.net`, and public hosts.
    static func isLocalNetworkingHost(_ rawHost: String) -> Bool {
        let host = rawHost
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))

        if host == "localhost" || host == "127.0.0.1" || host == "::1" {
            return true
        }
        if host.hasSuffix(".local") {
            return true
        }
        if host.hasSuffix(".ts.net") {
            return false
        }

        if let ipv4 = parseIPv4(host) {
            // Tailscale CGNAT 100.64.0.0/10 MUST enforce HTTPS via tailscale serve
            if (ipv4 & 0xFFC0_0000) == 0x6440_0000 {
                return false
            }
            // Loopback 127.0.0.0/8
            if (ipv4 & 0xFF00_0000) == 0x7F00_0000 {
                return true
            }
            // RFC1918 10.0.0.0/8
            if (ipv4 & 0xFF00_0000) == 0x0A00_0000 {
                return true
            }
            // RFC1918 172.16.0.0/12
            if (ipv4 & 0xFFF0_0000) == 0xAC10_0000 {
                return true
            }
            // RFC1918 192.168.0.0/16
            if (ipv4 & 0xFFFF_0000) == 0xC0A8_0000 {
                return true
            }
            // Link-local 169.254.0.0/16
            if (ipv4 & 0xFFFF_0000) == 0xA9FE_0000 {
                return true
            }
            return false
        }

        // Unqualified single-label LAN hostnames without dots are treated as non-ATS-safe unless .local
        return false
    }

    private static func extractHostOnly(fromAuthority authority: String) -> String {
        if authority.hasPrefix("["), let end = authority.firstIndex(of: "]") {
            return String(authority[authority.index(after: authority.startIndex)..<end])
        }
        return authority.split(separator: ":").first.map(String.init) ?? authority
    }

    private static func parseIPv4(_ host: String) -> UInt32? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard let octet = UInt8(part) else { return nil }
            value = (value << 8) | UInt32(octet)
        }
        return value
    }

    private func revalidateConfiguration() {
        let trimmedHost = hostURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedHost.isEmpty {
            connectionState = .unpaired
            lastError = nil
            return
        }
        switch validateEndpointURL(trimmedHost) {
        case .failure(let err):
            if case .insecureRemoteTransport = err {
                connectionState = .atsBlocked(err.localizedDescription)
            } else {
                connectionState = .unpaired
            }
            lastError = err.localizedDescription
        case .success:
            lastError = nil
            if phoneToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                connectionState = .unpaired
            } else if !companionEnabled {
                connectionState = .offlineFallback
            } else if case .atsBlocked = connectionState {
                connectionState = .offlineFallback
            } else if case .unpaired = connectionState {
                connectionState = .offlineFallback
            }
        }
    }

    // MARK: - Pairing & Requests

    func configure(hostURL: String, phoneToken: String, enable: Bool = true) -> Result<URL, CompanionEndpointError> {
        let validation = validateEndpointURL(hostURL)
        self.hostURL = hostURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.phoneToken = phoneToken.trimmingCharacters(in: .whitespacesAndNewlines)
        self.companionEnabled = enable
        revalidateConfiguration()
        return validation
    }

    func unpair() {
        companionEnabled = false
        phoneToken = ""
        health = nil
        remoteTools = []
        remoteSchedules = []
        lastError = nil
        connectionState = .unpaired
        safetyGuard?.recordAction(
            channel: "companion",
            tool: "companion_unpair",
            args: hostURL,
            result: "Unpaired companion device",
            outcome: "executed"
        )
    }

    func requestLocalPair() async -> Result<String, Error> {
        let baseURL: URL
        switch validateEndpointURL(hostURL) {
        case .success(let url):
            baseURL = url
        case .failure(let err):
            lastError = err.localizedDescription
            return .failure(err)
        }

        do {
            var req = URLRequest(url: baseURL.appendingPathComponent("api/pair"))
            req.httpMethod = "POST"
            req.timeoutInterval = 5
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let msg = Self.extractErrorMessage(from: data) ?? "Pairing rejected (HTTP \((resp as? HTTPURLResponse)?.statusCode ?? -1))."
                lastError = msg
                return .failure(NSError(domain: "CompanionLink", code: 403, userInfo: [NSLocalizedDescriptionKey: msg]))
            }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let token = obj["token"] as? String, !token.isEmpty {
                self.phoneToken = token
                self.companionEnabled = true
                await syncAll()
                safetyGuard?.recordAction(
                    channel: "companion",
                    tool: "companion_pair",
                    args: baseURL.absoluteString,
                    result: "Paired with macOS J.A.R.V.I.S.",
                    outcome: "synced"
                )
                return .success(token)
            }
            let err = NSError(domain: "CompanionLink", code: 500, userInfo: [NSLocalizedDescriptionKey: "Missing token in /api/pair response."])
            lastError = err.localizedDescription
            return .failure(err)
        } catch {
            lastError = error.localizedDescription
            connectionState = .offlineFallback
            return .failure(error)
        }
    }

    // MARK: - Sync Endpoints

    @discardableResult
    func syncAll() async -> Bool {
        guard companionEnabled else {
            connectionState = isPaired ? .offlineFallback : .unpaired
            return false
        }
        guard let baseURL = validatedBaseURLForRequest() else { return false }

        connectionState = .connecting
        let ok = await fetchHealth(baseURL: baseURL)
        guard ok else {
            connectionState = .offlineFallback
            return false
        }
        await fetchTools(baseURL: baseURL)
        await fetchSchedules(baseURL: baseURL)
        lastSyncDate = Date()
        connectionState = .connected
        return true
    }

    @discardableResult
    func checkHealth() async -> CompanionHealth? {
        guard companionEnabled, let baseURL = validatedBaseURLForRequest() else { return nil }
        connectionState = .connecting
        if await fetchHealth(baseURL: baseURL) {
            lastSyncDate = Date()
            connectionState = .connected
            return health
        }
        connectionState = .offlineFallback
        return nil
    }

    func sendChat(_ message: String) async -> String? {
        guard companionEnabled, isPaired, let baseURL = validatedBaseURLForRequest() else {
            return nil
        }

        let safePayload = safetyGuard?.redact(message) ?? SafetyGuard.redact(message)
        do {
            var req = authorizedRequest(url: baseURL.appendingPathComponent("api/chat"), method: "POST")
            req.timeoutInterval = 18
            req.httpBody = try JSONSerialization.data(withJSONObject: ["message": safePayload])
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let errMsg = Self.extractErrorMessage(from: data) ?? "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? -1)"
                lastError = "Companion chat fallback: \(errMsg)"
                connectionState = .offlineFallback
                return nil
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let reply = json["response"] as? String,
                  !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                connectionState = .offlineFallback
                return nil
            }
            connectionState = .connected
            lastSyncDate = Date()
            lastError = nil
            safetyGuard?.recordAction(
                channel: "companion",
                tool: "api_chat",
                args: safePayload,
                result: reply,
                outcome: "synced"
            )
            return reply
        } catch {
            lastError = "Unreachable — using offline brain (\(error.localizedDescription))"
            connectionState = .offlineFallback
            return nil
        }
    }

    func sendConfirm(decision: String, tokenID: String? = nil) async -> Result<String, Error> {
        guard let baseURL = validatedBaseURLForRequest() else {
            let msg = lastError ?? "Companion not paired or blocked by ATS."
            return .failure(NSError(domain: "CompanionLink", code: 400, userInfo: [NSLocalizedDescriptionKey: msg]))
        }
        var body: [String: Any] = ["decision": decision]
        if let tokenID, !tokenID.isEmpty {
            body["token_id"] = tokenID
        }
        do {
            var req = authorizedRequest(url: baseURL.appendingPathComponent("api/confirm"), method: "POST")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            let detail = Self.extractResponseSummary(from: data) ?? "HTTP \(http.statusCode)"
            guard (200..<300).contains(http.statusCode) else {
                return .failure(NSError(domain: "CompanionLink", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: detail]))
            }
            safetyGuard?.recordAction(
                channel: "companion",
                tool: "api_confirm",
                args: "\(decision) \(tokenID ?? "")".trimmingCharacters(in: .whitespaces),
                result: detail,
                outcome: "synced"
            )
            return .success(detail)
        } catch {
            lastError = error.localizedDescription
            connectionState = .offlineFallback
            return .failure(error)
        }
    }

    private func validatedBaseURLForRequest() -> URL? {
        switch validateEndpointURL(hostURL) {
        case .success(let url):
            guard !phoneToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                connectionState = .unpaired
                lastError = "X-Jarvis-Phone pairing token is required."
                return nil
            }
            return url
        case .failure(let err):
            if case .insecureRemoteTransport = err {
                connectionState = .atsBlocked(err.localizedDescription)
            } else {
                connectionState = .unpaired
            }
            lastError = err.localizedDescription
            return nil
        }
    }

    private func authorizedRequest(url: URL, method: String = "GET") -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 6
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(phoneToken.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Jarvis-Phone")
        return req
    }

    private func fetchHealth(baseURL: URL) async -> Bool {
        do {
            let req = authorizedRequest(url: baseURL.appendingPathComponent("api/health"))
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                lastError = Self.extractErrorMessage(from: data) ?? "Health check failed (HTTP \(code))."
                return false
            }
            let decoded = try JSONDecoder().decode(CompanionHealth.self, from: data)
            self.health = decoded
            self.lastError = nil
            return true
        } catch {
            self.lastError = "Companion unreachable (\(error.localizedDescription)). Operating offline."
            return false
        }
    }

    private func fetchTools(baseURL: URL) async {
        struct ToolsEnvelope: Decodable {
            let tools: [CompanionToolInfo]
        }
        do {
            let req = authorizedRequest(url: baseURL.appendingPathComponent("api/tools"))
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            if let decoded = try? JSONDecoder().decode(ToolsEnvelope.self, from: data) {
                self.remoteTools = decoded.tools
            }
        } catch {
            // Non-fatal
        }
    }

    private func fetchSchedules(baseURL: URL) async {
        struct ScheduleEnvelope: Decodable {
            let tasks: [CompanionScheduleItem]?
            let schedules: [CompanionScheduleItem]?
        }
        do {
            let req = authorizedRequest(url: baseURL.appendingPathComponent("api/schedule"))
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            if let direct = try? JSONDecoder().decode([CompanionScheduleItem].self, from: data) {
                self.remoteSchedules = direct
            } else if let wrapped = try? JSONDecoder().decode(ScheduleEnvelope.self, from: data) {
                self.remoteSchedules = wrapped.tasks ?? wrapped.schedules ?? []
            }
        } catch {
            // Non-fatal
        }
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (obj["error"] as? String) ?? (obj["message"] as? String)
    }

    private static func extractResponseSummary(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(data: data, encoding: .utf8)
        }
        return (obj["message"] as? String)
            ?? (obj["status"] as? String)
            ?? (obj["response"] as? String)
            ?? (obj["error"] as? String)
    }

    func statusSummary() -> String {
        var lines = [
            "── macOS Companion Link ──",
            "• State:      \(connectionState.label)",
            "• Host URL:   \(hostURL.isEmpty ? "(not set)" : hostURL)",
            "• Phone Key:  \(maskedTokenPreview)",
            "• Chat Route: \(preferCompanionForChat ? "Prefer Companion (Offline Fallback)" : "Local iPhone Primary")"
        ]
        if let health {
            lines.append("• Server:     \(health.status) | Provider: \(health.provider ?? "unknown") | Degraded: \(health.degradedMode == true ? "Yes" : "No")")
        }
        lines.append("• Synced:     \(remoteTools.count) tools | \(remoteSchedules.count) scheduled tasks")
        if let err = lastError {
            lines.append("• Notice:     \(err)")
        }
        lines.append("Commands: /companion status | /companion sync | /companion pair <url> <token> | /companion unpair | /companion ask <prompt> | /companion confirm <yes|no>")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Companion Tool

@MainActor
struct CompanionTool: JarvisTool {
    let name = "companion"
    let description = "Manage & query paired macOS J.A.R.V.I.S. server (/companion [status|sync|pair|unpair|ask|confirm])"
    let usage = "/companion [status | sync | pair <url> <token> | unpair | ask <msg> | confirm <yes|no>]"

    let service: CompanionLinkService

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "status"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        switch sub {
        case "sync":
            let ok = await service.syncAll()
            return ToolResult(success: ok, output: service.statusSummary(), error: ok ? nil : service.lastError)

        case "pair":
            let pairParts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard pairParts.count == 2 else {
                return ToolResult(success: false, output: "", error: "Usage: /companion pair <url> <token>")
            }
            let urlStr = String(pairParts[0])
            let token = String(pairParts[1])
            switch service.configure(hostURL: urlStr, phoneToken: token, enable: true) {
            case .failure(let err):
                return ToolResult(success: false, output: "", error: err.localizedDescription)
            case .success(let validURL):
                let ok = await service.syncAll()
                let msg = ok
                    ? "Companion linked and verified at \(validURL.absoluteString)."
                    : "Configured \(validURL.absoluteString) (offline fallback active: \(service.lastError ?? "server unreachable"))."
                return ToolResult(success: true, output: msg)
            }

        case "unpair":
            service.unpair()
            return ToolResult(success: true, output: "Companion unpaired. Operating 100% standalone offline.")

        case "ask":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /companion ask <prompt>")
            }
            if let reply = await service.sendChat(rest) {
                return ToolResult(success: true, output: reply)
            }
            return ToolResult(success: false, output: "", error: service.lastError ?? "Companion unreachable.")

        case "confirm":
            let decision = rest.isEmpty ? "yes" : rest
            switch await service.sendConfirm(decision: decision) {
            case .success(let msg):
                return ToolResult(success: true, output: "Companion confirmation: \(msg)")
            case .failure(let err):
                return ToolResult(success: false, output: "", error: err.localizedDescription)
            }

        default:
            return ToolResult(success: true, output: service.statusSummary())
        }
    }
}
