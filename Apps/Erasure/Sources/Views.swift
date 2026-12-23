import SwiftUI
import Charts
import MessageUI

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
        switch self { case .review: return .gray.opacity(0.35); case .sent: return .indigo
        case .action: return .orange; case .done: return .primary; case .skipped: return .gray.opacity(0.12) }
    }
}

struct Dashboard: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            List {
                let all = store.requests
                Section {
                    Text("\(all.filter { $0.status == .done }.count) of \(all.count) closed").font(.largeTitle.bold())
                    // One square per broker; closed ones turn solid, like a redaction.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 7), spacing: 2)], spacing: 2) {
                        ForEach(all) { r in Rectangle().fill(r.status.color).frame(height: 7) }
                    }.accessibilityHidden(true)
                }
                Section("By status") {
                    Chart(Status.allCases) { s in
                        BarMark(x: .value("Count", all.filter { $0.status == s }.count), y: .value("Status", s.rawValue))
                    }.frame(height: 180)
                }
                Section("Follow up") {
                    let late = all.filter { store.overdue($0) || $0.status == .action }
                    if late.isEmpty { Text("Nothing needs you right now.") }
                    ForEach(late) { r in NavigationLink(r.name) { Detail(id: r.id) } }
                }
            }.navigationTitle("Erasure")
        }
    }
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
            let body = r.status == .sent ? "I am following up on my deletion request below.\n\n" + store.letter(r) : store.letter(r)
            Form {
                Section("Review before sending") {
                    Text(r.email.isEmpty ? "No email listed. Use their form." : "To: \(r.email)")
                    Text(body).font(.callout).textSelection(.enabled)
                }
                Section {
                    if store.profile.name.isEmpty || store.profile.email.isEmpty {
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
    private func sent() { store.update(id) { $0.status = .sent; $0.sentAt = Date() } }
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
                Section("Broker list") {
                    Button(store.loading ? "Loading…" : "Load brokers") { Task { await store.loadBrokers() } }.disabled(store.loading)
                    Text(store.message)
                }
                if store.profile.region == .california {
                    Link("Also file with California DROP", destination: URL(string: "https://privacy.ca.gov/drop/")!)
                }
                Text("Broker data from f*ck_data_brokers by its contributors, MIT license.").font(.footnote)
            }.navigationTitle("You")
        }
    }
}
