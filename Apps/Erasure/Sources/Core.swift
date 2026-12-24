import Foundation
import UserNotifications

struct Broker: Decodable { var name: String; var email: String?; var rights_url: String?; var only: [String]? }
private struct BrokerFile: Decodable { var brokers: [String: Broker] }

enum Region: String, Codable, CaseIterable, Identifiable {
    case california = "California", eu = "EU / EEA", uk = "United Kingdom", other = "Elsewhere"
    var id: String { rawValue }
    var law: String {
        switch self {
        case .california: return "the California Consumer Privacy Act (Cal. Civ. Code 1798.105 and 1798.120)"
        case .eu: return "GDPR Articles 17 and 21"
        case .uk: return "UK GDPR Articles 17 and 21"
        case .other: return "applicable privacy law and your privacy policy"
        }
    }
    var replyDays: Int { self == .eu || self == .uk ? 30 : 45 }
    var codes: [String] { switch self { case .california: return ["california", "us"]; case .eu: return ["eu"]; case .uk: return ["uk"]; case .other: return [] } }
}

enum Status: String, Codable, CaseIterable, Identifiable {
    case review = "To review", sent = "Waiting", action = "Needs you", done = "Closed", skipped = "Skipped"
    var id: String { rawValue }
}

struct Request: Codable, Identifiable {
    var id: String, name: String, email: String
    var form: String?
    var status = Status.review
    var sentAt: Date?
    var note = ""
}

struct Profile: Codable {
    var name = ""
    var email = ""
    var region = Region.california
    var remindersEnabled = false
}

private struct Saved: Codable {
    var profile: Profile
    var requests: [Request]
    var lastBrokerSync: Date?
}

@MainActor final class Store: ObservableObject {
    @Published var profile = Profile() { didSet { save() } }
    @Published var requests: [Request] = [] { didSet { save() } }
    @Published var message = ""
    @Published var loading = false
    @Published var lastBrokerSync: Date?

    private var canSave = true
    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("erasure_state.json")

    init() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let s = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: file))
            profile = s.profile
            requests = s.requests
            lastBrokerSync = s.lastBrokerSync
        } catch {
            canSave = false
            message = "Couldn’t read saved data. Changes won’t be saved."
        }
    }

    private func save() {
        guard canSave, let d = try? JSONEncoder().encode(Saved(profile: profile, requests: requests, lastBrokerSync: lastBrokerSync)) else { return }
        do { try d.write(to: file, options: [.atomic, .completeFileProtection]) }
        catch { message = "Couldn’t save: \(error.localizedDescription)" }
    }

    var isProfileReady: Bool {
        !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !profile.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var readyEmailRequests: [Request] {
        requests.filter { $0.status == .review && !$0.email.isEmpty }
    }

    var readyWebFormRequests: [Request] {
        requests.filter { $0.status == .review && $0.email.isEmpty && ($0.form?.isEmpty == false) }
    }

    var overdueEmailRequests: [Request] {
        requests.filter { overdue($0) && !$0.email.isEmpty }
    }

    /// Automatically loads brokers on first launch or if the list is stale (>7 days).
    func autoSyncIfNeeded() async {
        guard !loading else { return }
        let isStale = lastBrokerSync.map { Date().timeIntervalSince($0) > 7 * 86400 } ?? true
        if requests.isEmpty || isStale {
            await loadBrokers()
        }
    }

    func loadBrokers() async {
        loading = true; defer { loading = false }
        let url = URL(string: "https://raw.githubusercontent.com/gary23w/f-ck_data_brokers/main/src/fuck_data_brokers/data/brokers.json")!
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let list = try JSONDecoder().decode(BrokerFile.self, from: data).brokers
            let known = Set(requests.map(\.id))
            let new = list.filter { id, b in
                !id.hasPrefix("app-") && !known.contains(id)
                && (b.only?.contains { profile.region.codes.contains($0.lowercased()) } ?? true)
            }.map { id, b in
                Request(id: id, name: b.name, email: b.email ?? "", form: b.rights_url)
            }
            requests = (requests + new).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            lastBrokerSync = Date()
            save()
            message = new.isEmpty ? "Broker list is up to date (\(requests.count) total)." : "Added \(new.count) brokers."
        } catch {
            message = "Couldn’t load the list: \(error.localizedDescription)"
        }
    }

    func subject(_ r: Request) -> String {
        r.status == .sent
            ? "Follow-up: Delete my personal data [\(r.id)]"
            : "Delete my personal data [\(r.id)]"
    }

    func letter(_ r: Request) -> String {
        let base = """
        To the privacy team at \(r.name),

        Under \(profile.region.law), I ask you to delete all personal data you hold about me, stop selling or sharing it, and confirm in writing when this is done.

        Name: \(profile.name)
        Email: \(profile.email)

        Use these details only to handle this request. Please reply within \(profile.region.replyDays) days.

        \(profile.name)
        """
        return r.status == .sent
            ? "I am following up on my deletion request below, which is now past the \(profile.region.replyDays)-day response window.\n\n" + base
            : base
    }

    func overdue(_ r: Request) -> Bool {
        guard r.status == .sent, let d = r.sentAt else { return false }
        return Date().timeIntervalSince(d) > Double(profile.region.replyDays) * 86400
    }

    func update(_ id: String, _ change: (inout Request) -> Void) {
        if let i = requests.firstIndex(where: { $0.id == id }) {
            change(&requests[i])
        }
    }

    func markSent(_ id: String) {
        update(id) {
            $0.status = .sent
            $0.sentAt = Date()
        }
        scheduleDeadlineReminderIfEnabled()
    }

    func markSkipped(_ id: String) {
        update(id) { $0.status = .skipped }
    }

    func exportQueueText(for items: [Request]) -> String {
        items.map { r in
            """
            ========================================
            BROKER: \(r.name)
            TO: \(r.email.isEmpty ? (r.form ?? "Web Form") : r.email)
            SUBJECT: \(subject(r))
            ----------------------------------------
            \(letter(r))
            """
        }.joined(separator: "\n\n")
    }

    func setRemindersEnabled(_ enabled: Bool) async {
        if enabled {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            profile.remindersEnabled = granted
            if granted { scheduleDeadlineReminderIfEnabled() }
        } else {
            profile.remindersEnabled = false
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["erasure.deadline"])
        }
    }

    func scheduleDeadlineReminderIfEnabled() {
        guard profile.remindersEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["erasure.deadline"])

        let sentDates = requests.filter { $0.status == .sent }.compactMap(\.sentAt)
        guard let earliest = sentDates.min() else { return }
        let deadline = earliest.addingTimeInterval(Double(profile.region.replyDays) * 86400)
        let interval = max(60, deadline.timeIntervalSinceNow)

        let content = UNMutableNotificationContent()
        content.title = "Erasure Follow-Up Ready"
        content.body = "One or more data brokers have passed the \(profile.region.replyDays)-day legal reply window."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let req = UNNotificationRequest(identifier: "erasure.deadline", content: content, trigger: trigger)
        center.add(req)
    }
}

/// A suggestion only. The person confirms it.
func classify(_ reply: String) -> (Status, String) {
    let t = reply.lowercased()
    func has(_ words: [String]) -> Bool { words.contains { t.contains($0) } }
    if has(["driver", "government id", "photo id", "verify your identity", "additional information"]) {
        return (.action, "They want more data. Don’t send ID; reply that you decline to provide it.")
    }
    if has(["web form", "webform", "online form", "click"]) { return (.action, "Check where the link really goes before using it.") }
    if has(["unable to", "cannot", "not able to", "deny", "denied"]) { return (.action, "Looks like a refusal.") }
    if has(["has been deleted", "have been deleted", "have deleted", "no records", "no record of"]) { return (.done, "They report deletion or no records.") }
    return (.sent, "Looks like an acknowledgement. Keep waiting.")
}
