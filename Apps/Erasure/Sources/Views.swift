import SwiftUI
import Charts
import MessageUI
import SafariServices

@main struct ErasureApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            TabView {
                Dashboard().tabItem { Label("Dashboard", systemImage: "square.grid.3x3.fill") }
                RequestList().tabItem { Label("Requests", systemImage: "tray.full") }
                Settings().tabItem { Label("You", systemImage: "person") }
            }.environmentObject(store).tint(.indigo)
        }
    }
}

extension Status {
    var color: Color {
        switch self {
        case .review: return .gray.opacity(0.35)
        case .sent: return .indigo
        case .action: return .orange
        case .done: return .primary
        case .skipped: return .gray.opacity(0.12)
        }
    }
}

struct Dashboard: View {
    @EnvironmentObject var store: Store
    @State private var activeBatchMode: BatchMode?

    enum BatchMode: Identifiable {
        case emailNew
        case emailOverdue
        case webForms

        var id: Self { self }
    }

    var body: some View {
        NavigationStack {
            List {
                let all = store.requests
                Section {
                    Text("\(all.filter { $0.status == .done }.count) of \(all.count) closed")
                        .font(.largeTitle.bold())
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 7), spacing: 2)], spacing: 2) {
                        ForEach(all) { r in Rectangle().fill(r.status.color).frame(height: 7) }
                    }
                    .accessibilityHidden(true)
                }

                // Automated Queues
                Section("Automate") {
                    if !store.isProfileReady {
                        Label("Add your name and email in the You tab to start automated queues.", systemImage: "person.crop.circle.badge.exclamationmark")
                            .foregroundStyle(.orange)
                    } else {
                        let emailCount = store.readyEmailRequests.count
                        let webCount = store.readyWebFormRequests.count
                        let overdueCount = store.overdueEmailRequests.count

                        Button {
                            activeBatchMode = .emailNew
                        } label: {
                            HStack {
                                Label("Auto-Send Email Queue", systemImage: "paperplane.fill")
                                Spacer()
                                Text("\(emailCount)")
                                    .font(.caption.monospacedDigit().bold())
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.indigo.opacity(0.18), in: Capsule())
                            }
                        }
                        .disabled(emailCount == 0)

                        Button {
                            activeBatchMode = .webForms
                        } label: {
                            HStack {
                                Label("Web Form Queue (Auto-Copy)", systemImage: "safari.fill")
                                Spacer()
                                Text("\(webCount)")
                                    .font(.caption.monospacedDigit().bold())
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.teal.opacity(0.18), in: Capsule())
                            }
                        }
                        .disabled(webCount == 0)

                        if overdueCount > 0 {
                            Button {
                                activeBatchMode = .emailOverdue
                            } label: {
                                HStack {
                                    Label("Send Overdue Follow-Ups", systemImage: "clock.badge.exclamationmark.fill")
                                        .foregroundStyle(.orange)
                                    Spacer()
                                    Text("\(overdueCount)")
                                        .font(.caption.monospacedDigit().bold())
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(Color.orange.opacity(0.18), in: Capsule())
                                }
                            }
                        }
                    }
                }

                Section("By status") {
                    Chart(Status.allCases) { s in
                        BarMark(x: .value("Count", all.filter { $0.status == s }.count), y: .value("Status", s.rawValue))
                    }
                    .frame(height: 180)
                }

                Section("Follow up") {
                    let late = all.filter { store.overdue($0) || $0.status == .action }
                    if late.isEmpty { Text("Nothing needs you right now.") }
                    ForEach(late) { r in NavigationLink(r.name) { Detail(id: r.id) } }
                }
            }
            .navigationTitle("Erasure")
            .task {
                await store.autoSyncIfNeeded()
            }
            .sheet(item: $activeBatchMode) { mode in
                switch mode {
                case .emailNew:
                    BatchEmailQueueSheet(title: "Email Queue", initialRequests: store.readyEmailRequests)
                case .emailOverdue:
                    BatchEmailQueueSheet(title: "Overdue Follow-Ups", initialRequests: store.overdueEmailRequests)
                case .webForms:
                    BatchWebFormQueueSheet(initialRequests: store.readyWebFormRequests)
                }
            }
        }
    }
}

// MARK: - Automated Batch Email Queue

private struct BatchEmailQueueSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let title: String
    let initialRequests: [Request]

    @State private var queue: [Request] = []
    @State private var index = 0
    @State private var isAutoRunning = false
    @State private var composing = false
    @State private var sentInSession = 0

    private var current: Request? {
        index < queue.count ? queue[index] : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let r = current {
                    VStack(spacing: 8) {
                        ProgressView(value: Double(index), total: Double(max(1, queue.count)))
                            .tint(.indigo)
                        Text("\(index + 1) of \(queue.count) • \(sentInSession) sent this session")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(r.name)
                            .font(.title2.bold())
                        Text(r.email)
                            .font(.subheadline.monospaced())
                            .foregroundStyle(.secondary)
                        Divider()
                        ScrollView {
                            Text(store.letter(r))
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxHeight: 240)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)

                    VStack(spacing: 10) {
                        if MFMailComposeViewController.canSendMail() {
                            Button {
                                isAutoRunning = true
                                composing = true
                            } label: {
                                Label(isAutoRunning ? "Sending Next…" : "Start Auto-Send Queue", systemImage: "paperplane.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.indigo)
                            .controlSize(.large)
                        } else {
                            Button {
                                openMailto(for: r)
                            } label: {
                                Label("Open in Default Mail App", systemImage: "envelope.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.indigo)
                            .controlSize(.large)
                        }

                        HStack(spacing: 10) {
                            Button("Mark Sent & Next") {
                                store.markSent(r.id)
                                sentInSession += 1
                                advance()
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)

                            Button("Skip") {
                                store.markSkipped(r.id)
                                advance()
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                        }

                        ShareLink("Export Remaining Queue (.txt)", item: store.exportQueueText(for: Array(queue[index...])))
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal)
                } else {
                    ContentUnavailableView {
                        Label("Queue Complete", systemImage: "checkmark.seal.fill")
                    } description: {
                        Text("Processed \(queue.count) brokers (\(sentInSession) marked sent).")
                    } actions: {
                        Button("Done") { dismiss() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                Spacer()
            }
            .padding(.top)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                if queue.isEmpty { queue = initialRequests }
            }
            .sheet(isPresented: $composing) {
                if let r = current {
                    Mail(to: r.email, subject: store.subject(r), body: store.letter(r)) { didSend in
                        composing = false
                        if didSend {
                            store.markSent(r.id)
                            sentInSession += 1
                            advance()
                            if isAutoRunning && index < queue.count {
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(250))
                                    composing = true
                                }
                            }
                        } else {
                            isAutoRunning = false
                        }
                    }
                }
            }
        }
    }

    private func advance() {
        index += 1
    }

    private func openMailto(for r: Request) {
        var comps = URLComponents()
        comps.scheme = "mailto"
        comps.path = r.email
        comps.queryItems = [
            URLQueryItem(name: "subject", value: store.subject(r)),
            URLQueryItem(name: "body", value: store.letter(r))
        ]
        if let url = comps.url {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Automated Web Form Queue (Auto-Copy + In-App Safari)

private struct BatchWebFormQueueSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let initialRequests: [Request]

    @State private var queue: [Request] = []
    @State private var index = 0
    @State private var safariURL: URL?
    @State private var copiedBadge = false

    private var current: Request? {
        index < queue.count ? queue[index] : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let r = current {
                    VStack(spacing: 8) {
                        ProgressView(value: Double(index), total: Double(max(1, queue.count)))
                            .tint(.teal)
                        Text("\(index + 1) of \(queue.count) web-form brokers")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(r.name)
                            .font(.title2.bold())
                        if let form = r.form {
                            Text(form)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        if copiedBadge {
                            Label("Deletion letter & email copied to clipboard", systemImage: "doc.on.clipboard.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.teal)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)

                    VStack(spacing: 10) {
                        if let f = r.form, let url = URL(string: f) {
                            Button {
                                UIPasteboard.general.string = store.letter(r)
                                copiedBadge = true
                                safariURL = url
                            } label: {
                                Label("Copy Letter & Open Form", systemImage: "safari.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.teal)
                            .controlSize(.large)
                        }

                        HStack(spacing: 10) {
                            Button("Copy Email") {
                                UIPasteboard.general.string = store.profile.email
                                copiedBadge = true
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)

                            Button("Copy Name") {
                                UIPasteboard.general.string = store.profile.name
                                copiedBadge = true
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 10) {
                            Button("Mark Sent & Next") {
                                store.markSent(r.id)
                                copiedBadge = false
                                index += 1
                            }
                            .buttonStyle(.borderedProminent)
                            .frame(maxWidth: .infinity)

                            Button("Skip") {
                                store.markSkipped(r.id)
                                copiedBadge = false
                                index += 1
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    ContentUnavailableView {
                        Label("Web Forms Complete", systemImage: "checkmark.seal.fill")
                    } description: {
                        Text("Finished all \(queue.count) web-form brokers.")
                    } actions: {
                        Button("Done") { dismiss() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                Spacer()
            }
            .padding(.top)
            .navigationTitle("Web Form Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                if queue.isEmpty { queue = initialRequests }
            }
            .sheet(isPresented: Binding(
                get: { safariURL != nil },
                set: { if !$0 { safariURL = nil } }
            )) {
                if let url = safariURL {
                    InAppSafariView(url: url)
                }
            }
        }
    }
}

private struct InAppSafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct RequestList: View {
    @EnvironmentObject var store: Store
    @State private var filter = Status.review
    @State private var search = ""
    var body: some View {
        NavigationStack {
            List {
                Picker("Status", selection: $filter) { ForEach(Status.allCases) { Text($0.rawValue).tag($0) } }
                ForEach(store.requests.filter { $0.status == filter && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }) { r in
                    NavigationLink { Detail(id: r.id) } label: {
                        VStack(alignment: .leading) {
                            Text(r.name)
                            Text(store.overdue(r) ? "Overdue, send a reminder" : r.email.isEmpty ? "Web form only" : r.email)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }.searchable(text: $search).navigationTitle("Requests")
        }
    }
}

struct Detail: View {
    @EnvironmentObject var store: Store
    let id: String
    @State private var composing = false
    @State private var reply = ""
    var body: some View {
        if let r = store.requests.first(where: { $0.id == id }) {
            let body = store.letter(r)
            Form {
                Section("Review before sending") {
                    Text(r.email.isEmpty ? "No email listed. Use their form." : "To: \(r.email)")
                    Text(body).font(.callout).textSelection(.enabled)
                }
                Section {
                    if !store.isProfileReady {
                        Text("Add your name and email in the You tab first.")
                    } else {
                        if !r.email.isEmpty && MFMailComposeViewController.canSendMail() {
                            Button("Open in Mail") { composing = true }
                        }
                        ShareLink("Share letter", item: body)
                        Button("Mark as sent") { sent() }
                    }
                    if let f = r.form, let u = URL(string: f) { Link("Open privacy page", destination: u) }
                    Button("Skip this broker") { store.update(id) { $0.status = .skipped } }
                }
                Section("Paste their reply") {
                    TextEditor(text: $reply).frame(minHeight: 90)
                    if !reply.isEmpty {
                        let guess = classify(reply)
                        Text(guess.1)
                        Button("Set to “\(guess.0.rawValue)”") { store.update(id) { $0.status = guess.0; $0.note = guess.1 }; reply = "" }
                    }
                }
                Picker("Status", selection: Binding(get: { r.status }, set: { v in store.update(id) { $0.status = v } })) {
                    ForEach(Status.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            .navigationTitle(r.name)
            .sheet(isPresented: $composing) {
                Mail(to: r.email, subject: store.subject(r), body: body) { didSend in composing = false; if didSend { sent() } }
            }
        }
    }
    private func sent() { store.markSent(id) }
}

struct Mail: UIViewControllerRepresentable {
    let to: String, subject: String, body: String
    let finish: (Bool) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }
    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let c = MFMailComposeViewController()
        c.setToRecipients([to]); c.setSubject(subject); c.setMessageBody(body, isHTML: false)
        c.mailComposeDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: MFMailComposeViewController, context: Context) {}
    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let finish: (Bool) -> Void
        init(finish: @escaping (Bool) -> Void) { self.finish = finish }
        func mailComposeController(_ c: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            finish(result == .sent)
        }
    }
}

struct Settings: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            Form {
                Section("Sent in your letters") {
                    TextField("Full name", text: $store.profile.name).textContentType(.name)
                    TextField("Email", text: $store.profile.email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    Picker("Where you live", selection: $store.profile.region) { ForEach(Region.allCases) { Text($0.rawValue).tag($0) } }
                }
                Section("Automation") {
                    Toggle("Overdue Follow-Up Reminders", isOn: Binding(
                        get: { store.profile.remindersEnabled },
                        set: { val in Task { await store.setRemindersEnabled(val) } }
                    ))
                    Button(store.loading ? "Syncing…" : "Sync broker list now") { Task { await store.loadBrokers() } }.disabled(store.loading)
                    if !store.message.isEmpty {
                        Text(store.message).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if store.profile.region == .california {
                    Link("Also file with California DROP", destination: URL(string: "https://privacy.ca.gov/drop/")!)
                }
                Text("Broker data from f*ck_data_brokers by its contributors, MIT license.").font(.footnote)
            }.navigationTitle("You")
        }
    }
}
