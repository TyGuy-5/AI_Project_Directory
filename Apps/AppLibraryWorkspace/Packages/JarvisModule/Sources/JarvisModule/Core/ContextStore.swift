import Foundation

/// Manages J.A.R.V.I.S.'s persistent offline running context dossier (`context.md`)
/// grounded to Tyler Celotta inside the app's user-accessible Documents folder.
@MainActor
final class ContextStore {
    let contextURL: URL
    private(set) var userTitle: String = "Tyler"
    private(set) var content: String = ""

    init(workspaceRoot: URL) {
        self.contextURL = workspaceRoot.appendingPathComponent("context.md")
        ensureDefaultContext()
        reload()
    }

    private func ensureDefaultContext() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: contextURL.path) {
            if let bundled = Bundle.module.url(forResource: "context", withExtension: "md"),
               let data = try? Data(contentsOf: bundled) {
                try? data.write(to: contextURL, options: .atomic)
            } else {
                let fallback = """
                # J.A.R.V.I.S. Global Running Context & Dossier (iOS Mobile Unit)

                ## User Identity & Grounding
                - **Primary User:** Tyler Celotta
                - **Title / Addressing:** Sir (or Tyler)
                - **Role:** Software developer, system builder, and engineer
                - **Critical Persona Clarification:** Tyler is NOT Tony Stark, nor is he affiliated with Stark Industries. You are J.A.R.V.I.S. operating offline on his iPhone 15 Pro (iOS 18.6).
                """
                try? fallback.write(to: contextURL, atomically: true, encoding: .utf8)
            }
        }
    }

    func reload() {
        if let loaded = try? String(contentsOf: contextURL, encoding: .utf8) {
            self.content = loaded.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func appendEntry(_ entry: String) -> Bool {
        let clean = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return false }
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
        let updated = content + "\n- [\(timestamp)] \(clean)\n"
        do {
            try updated.write(to: contextURL, atomically: true, encoding: .utf8)
            self.content = updated.trimmingCharacters(in: .whitespacesAndNewlines)
            return true
        } catch {
            return false
        }
    }

    func setTitle(_ newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            userTitle = trimmed
        }
    }
}
