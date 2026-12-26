import Foundation
import Observation

// MARK: - Models

struct SafetyAuditEntry: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let timestamp: Date
    let channel: String
    let tool: String
    let args: String
    let result: String
    let outcome: String

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        channel: String,
        tool: String,
        args: String,
        result: String,
        outcome: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.channel = channel
        self.tool = tool
        self.args = args
        self.result = result
        self.outcome = outcome
    }
}

struct PendingConfirmation: Identifiable, Equatable, Sendable {
    let id: UUID
    let tokenID: String
    let actionType: String
    let summary: String
    let toolName: String
    let args: String
    let createdAt: Date
    let expiresAt: Date

    var isExpired: Bool {
        Date() >= expiresAt
    }

    var remainingSeconds: Int {
        max(0, Int(ceil(expiresAt.timeIntervalSinceNow)))
    }
}

// MARK: - SafetyGuard

/// On-device security & safety guard modeled after OpenUltron/OpenJarvis:
/// - Redacts API keys, JWTs, private keys, OTPs, labeled secrets, and Luhn-valid card numbers.
/// - Persists a capped action audit log to `Documents/JARVIS/safety_audit.json`.
/// - Manages TTL-bounded `pendingConfirmation` gates for destructive operations.
@MainActor
@Observable
final class SafetyGuard {
    nonisolated static let maxAuditEntries = 500
    nonisolated static let defaultConfirmationTTL: TimeInterval = 120

    let auditURL: URL
    private(set) var auditLog: [SafetyAuditEntry] = []
    private(set) var pendingConfirmation: PendingConfirmation?

    @ObservationIgnored
    private var pendingCallback: (@MainActor () async -> String)?

    init(workspaceRoot: URL) {
        self.auditURL = workspaceRoot.appendingPathComponent("safety_audit.json")
        loadAuditLog()
    }

    // MARK: - Redaction

    static func redact(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var output = text

        // 1. PEM Private Keys (complete blocks or headers)
        output = replacingMatches(
            in: output,
            pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----"#,
            with: "[REDACTED_PRIVATE_KEY]"
        )
        output = replacingMatches(
            in: output,
            pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"#,
            with: "[REDACTED_PRIVATE_KEY]"
        )

        // 2. Known API key & JWT prefixes
        let prefixPatterns: [(String, String)] = [
            (#"\b(?:sk|rk|pk)[-_](?:live_|test_|proj-|ant-|svcacct-)?[A-Za-z0-9_-]{12,}\b"#, "[REDACTED_API_KEY]"),
            (#"\bnvapi-[A-Za-z0-9_-]{10,}\b"#, "[REDACTED_API_KEY]"),
            (#"\bghp_[A-Za-z0-9]{10,}\b"#, "[REDACTED_GITHUB_TOKEN]"),
            (#"\bAIza[A-Za-z0-9_-]{15,}\b"#, "[REDACTED_GOOGLE_KEY]"),
            (#"\bAKIA[0-9A-Z]{12,}\b"#, "[REDACTED_AWS_KEY]"),
            (#"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"#, "[REDACTED_SLACK_TOKEN]"),
            (#"\beyJ[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}(?:\.[A-Za-z0-9_-]{6,})?\b"#, "[REDACTED_JWT]")
        ]
        for (pattern, replacement) in prefixPatterns {
            output = replacingMatches(in: output, pattern: pattern, with: replacement)
        }

        // 3. Authorization / Bearer headers
        output = replacingMatches(
            in: output,
            pattern: #"(?i)\b(authorization\s*:\s*bearer\s+)[^\s\r\n]+"#,
            template: "$1[REDACTED]"
        )

        // 4. Labeled secrets (password:, api_key=, token:, etc.)
        output = replacingMatches(
            in: output,
            pattern: #"(?i)\b(password|passwd|pwd|api[_-]?key|secret[_-]?key|secret|access[_-]?token|auth[_-]?token|refresh[_-]?token|x-jarvis-phone)\s*([:=])\s*("[^"\n]*"|'[^'\n]*'|[^\s,;\r\n]+)"#,
            template: "$1$2[REDACTED]"
        )

        // 5. OTPs / verification codes
        output = replacingMatches(
            in: output,
            pattern: #"(?i)\b((?:otp|verification\s*code|2fa(?:\s*code)?|two[- ]factor(?:\s*code)?|auth(?:entication)?\s*code|one-time\s*(?:code|password)|passcode)\s*(?:is|:|=|-)?\s*)(\d{4,8})\b"#,
            template: "$1[REDACTED_OTP]"
        )

        // 6. Luhn-valid payment card numbers (13-19 digits, optional space/hyphen separators)
        output = redactLuhnCardNumbers(in: output)

        return output
    }

    static func looksSecret(_ text: String) -> Bool {
        redact(text) != text
    }

    func redact(_ text: String) -> String {
        Self.redact(text)
    }

    func looksSecret(_ text: String) -> Bool {
        Self.looksSecret(text)
    }

    private static func replacingMatches(in text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }

    private static func replacingMatches(in text: String, pattern: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    private static func redactLuhnCardNumbers(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)"#) else {
            return text
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            let candidate = ns.substring(with: match.range)
            let digits = candidate.filter(\.isNumber)
            if (13...19).contains(digits.count), isLuhnValid(digits) {
                mutable.replaceCharacters(in: match.range, with: "[REDACTED_CARD]")
            }
        }
        return mutable as String
    }

    static func isLuhnValid(_ digits: String) -> Bool {
        let nums = digits.compactMap { Int(String($0)) }
        guard nums.count == digits.count, (13...19).contains(nums.count) else { return false }
        var sum = 0
        for (idx, digit) in nums.reversed().enumerated() {
            if idx % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    // MARK: - Audit Log

    func recordAction(
        channel: String,
        tool: String,
        args: String,
        result: String,
        outcome: String = "executed"
    ) {
        let entry = SafetyAuditEntry(
            channel: channel,
            tool: tool,
            args: String(Self.redact(args).prefix(320)),
            result: String(Self.redact(result).prefix(480)),
            outcome: outcome
        )
        auditLog.insert(entry, at: 0)
        if auditLog.count > Self.maxAuditEntries {
            auditLog = Array(auditLog.prefix(Self.maxAuditEntries))
        }
        saveAuditLog()
    }

    func clearAuditLog() {
        auditLog.removeAll()
        saveAuditLog()
    }

    private func loadAuditLog() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: auditURL),
              let decoded = try? decoder.decode([SafetyAuditEntry].self, from: data) else {
            return
        }
        self.auditLog = Array(decoded.prefix(Self.maxAuditEntries))
    }

    private func saveAuditLog() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(auditLog) {
            try? data.write(to: auditURL, options: .atomic)
        }
    }

    // MARK: - Confirmation Gate

    @discardableResult
    func requestConfirmation(
        actionType: String,
        summary: String,
        toolName: String,
        args: String,
        ttl: TimeInterval = SafetyGuard.defaultConfirmationTTL,
        onConfirm: (@MainActor () async -> String)? = nil
    ) -> PendingConfirmation {
        if let existing = pendingConfirmation, existing.isExpired {
            expirePending()
        }
        let id = UUID()
        let token = String(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).lowercased()
        let now = Date()
        let confirmation = PendingConfirmation(
            id: id,
            tokenID: token,
            actionType: actionType,
            summary: Self.redact(summary),
            toolName: toolName,
            args: Self.redact(args),
            createdAt: now,
            expiresAt: now.addingTimeInterval(ttl)
        )
        self.pendingConfirmation = confirmation
        self.pendingCallback = onConfirm
        recordAction(
            channel: "safety_gate",
            tool: toolName,
            args: args,
            result: "Confirmation requested [\(token)]: \(summary)",
            outcome: "pending"
        )
        return confirmation
    }

    @discardableResult
    func hasActivePendingConfirmation() -> Bool {
        guard let pending = pendingConfirmation else { return false }
        if pending.isExpired {
            expirePending()
            return false
        }
        return true
    }

    func confirmPending(tokenID: String? = nil, channel: String = "terminal") async -> (confirmed: Bool, message: String) {
        guard let pending = pendingConfirmation else {
            return (false, "No pending confirmation requires authorization.")
        }
        if pending.isExpired {
            expirePending()
            return (false, "Pending confirmation [\(pending.tokenID)] has expired. Please re-issue the directive.")
        }
        if let token = tokenID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !token.isEmpty,
           token != pending.tokenID {
            return (false, "Confirmation token '\(token)' does not match active token [\(pending.tokenID)].")
        }

        let callback = pendingCallback
        self.pendingConfirmation = nil
        self.pendingCallback = nil

        let outcomeText: String
        if let callback {
            outcomeText = await callback()
        } else {
            outcomeText = "Confirmed action: \(pending.summary)"
        }

        recordAction(
            channel: channel,
            tool: pending.toolName,
            args: pending.args,
            result: outcomeText,
            outcome: "confirmed"
        )
        return (true, outcomeText)
    }

    func cancelPending(tokenID: String? = nil, channel: String = "terminal") -> (cancelled: Bool, message: String) {
        guard let pending = pendingConfirmation else {
            return (false, "No pending action to cancel.")
        }
        if let token = tokenID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !token.isEmpty,
           token != pending.tokenID {
            return (false, "Cancellation token '\(token)' does not match active token [\(pending.tokenID)].")
        }
        self.pendingConfirmation = nil
        self.pendingCallback = nil
        recordAction(
            channel: channel,
            tool: pending.toolName,
            args: pending.args,
            result: "Cancelled by operator: \(pending.summary)",
            outcome: "cancelled"
        )
        return (true, "Action cancelled: \(pending.summary)")
    }

    private func expirePending() {
        guard let expired = pendingConfirmation else { return }
        pendingConfirmation = nil
        pendingCallback = nil
        recordAction(
            channel: "safety_gate",
            tool: expired.toolName,
            args: expired.args,
            result: "Confirmation expired [\(expired.tokenID)]: \(expired.summary)",
            outcome: "expired"
        )
    }

    func isAffirmativeReply(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["yes", "y", "confirm", "proceed", "approve", "do it"].contains(lower)
    }

    func isNegativeReply(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["no", "n", "cancel", "abort", "stop", "deny"].contains(lower)
    }
}

// MARK: - Safety Tools

@MainActor
struct AuditTool: JarvisTool {
    let name = "audit"
    let description = "Inspect or clear the redacted safety action audit log (/audit [count|clear])"
    let usage = "/audit [limit | clear]"

    let safetyGuard: SafetyGuard

    func execute(args: String) async -> ToolResult {
        let clean = args.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean == "clear" {
            safetyGuard.clearAuditLog()
            return ToolResult(success: true, output: "Safety audit log cleared.")
        }
        let limit = Int(clean) ?? 15
        let entries = Array(safetyGuard.auditLog.prefix(max(1, min(limit, 50))))
        if entries.isEmpty {
            return ToolResult(success: true, output: "Safety audit log is currently empty.")
        }
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        let lines = entries.map { e in
            "  [\(df.string(from: e.timestamp))] [\(e.outcome.uppercased())] \(e.tool) (\(e.channel)) → \(e.result)"
        }
        return ToolResult(
            success: true,
            output: "── Safety Audit Log (\(safetyGuard.auditLog.count) total, showing \(entries.count)) ──\n" + lines.joined(separator: "\n")
        )
    }
}

@MainActor
struct ConfirmTool: JarvisTool {
    let name = "confirm"
    let description = "Approve a pending destructive action (/confirm [token])"
    let usage = "/confirm [token_id]"

    let safetyGuard: SafetyGuard

    func execute(args: String) async -> ToolResult {
        let token = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let res = await safetyGuard.confirmPending(tokenID: token.isEmpty ? nil : token)
        return ToolResult(success: res.confirmed, output: res.confirmed ? res.message : "", error: res.confirmed ? nil : res.message)
    }
}

@MainActor
struct CancelTool: JarvisTool {
    let name = "cancel"
    let description = "Cancel a pending destructive action (/cancel [token])"
    let usage = "/cancel [token_id]"

    let safetyGuard: SafetyGuard

    func execute(args: String) async -> ToolResult {
        let token = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let res = safetyGuard.cancelPending(tokenID: token.isEmpty ? nil : token)
        return ToolResult(success: res.cancelled, output: res.cancelled ? res.message : "", error: res.cancelled ? nil : res.message)
    }
}
