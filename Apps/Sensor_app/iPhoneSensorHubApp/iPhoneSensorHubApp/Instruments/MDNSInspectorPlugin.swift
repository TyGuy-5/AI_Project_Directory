import SwiftUI
import Combine
import Foundation
import Network

struct MDNSResolvedService: Identifiable {
    let id: String
    let name: String
    let type: String
    let domain: String
    let endpoint: NWEndpoint
    var txtEntries: [(key: String, value: String)]
    var resolvedAddresses: [String] = []
    var resolvedPort: UInt16? = nil
}

@MainActor
final class MDNSInspectorPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.mdnsInspector"
    let title = "mDNS TXT & LAN Inspector"
    let subtitle = "Bonjour, Matter, Thread, AirPlay & HomeKit IP/Port + TXT"
    let icon = "bonjour"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Single unified Bonjour/mDNS radar replacing the duplicate core LAN list. Discovers Matter (_matter._tcp, _matterc._udp), Thread Border Router (_meshcop._udp), HomeKit (_hap._tcp), AirPlay, SSH, SMB, and HTTP services, tracks removals live, parses TXT records (with hex fallback for binary values), and resolves IP/port on demand."
    let hardwareSource = "Network.framework NWBrowser | NWTXTRecord | NWConnection"
    let usageTips = "Tap Scan mDNS to discover local services. Tap a row to inspect TXT records and resolve its endpoint (tap again to collapse)."
    var shouldResumeAfterMasterPause: Bool { true }
    var isRunning: Bool { isBrowsing }

    @Published var isBrowsing: Bool = false
    @Published var statusText: String = "mDNS Inspector Standby"
    @Published var services: [MDNSResolvedService] = []
    @Published var selectedServiceID: String? = nil

    private var browsers: [NWBrowser] = []
    private var serviceMap: [String: MDNSResolvedService] = [:]
    private var activeResolveConnections: [String: NWConnection] = [:]
    private let mdnsQueue = DispatchQueue(label: "com.sensorhub.mdns")
    private let resolveQueue = DispatchQueue(label: "com.sensorhub.mdnsresolve")
    private let mDnsTypes = [
        "_matter._tcp", "_matterc._udp", "_meshcop._udp",
        "_hap._tcp", "_airplay._tcp", "_http._tcp", "_ssh._tcp", "_smb._tcp"
    ]
    private weak var boundContext: SharedSensorContext?

    func toggleBrowse() {
        if isBrowsing { pause() } else { startBrowse() }
    }

    func startBrowse() {
        pause()
        isBrowsing = true
        serviceMap.removeAll()
        services.removeAll()
        selectedServiceID = nil
        statusText = "Browsing Bonjour / Matter / Thread..."
        boundContext?.setPluginActive(id, isActive: true)

        for svcType in mDnsTypes {
            let params: NWParameters = svcType.contains("_udp") ? .udp : .tcp
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: svcType, domain: "local."), using: params)
            browser.stateUpdateHandler = { [weak self] state in
                if case .failed(let err) = state {
                    let msg = err.localizedDescription
                    Task { @MainActor [weak self] in
                        self?.statusText = "mDNS Error: \(msg)"
                    }
                } else if case .waiting(let err) = state {
                    let msg = err.localizedDescription
                    Task { @MainActor [weak self] in
                        self?.statusText = "Waiting (Local Network?): \(msg)"
                    }
                }
            }
            browser.browseResultsChangedHandler = { [weak self] _, changes in
                var addedOrModified: [MDNSResolvedService] = []
                var removedIDs: [String] = []
                for change in changes {
                    switch change {
                    case .added(let res), .changed(_, let res, _):
                        if let item = Self.parseResult(res) {
                            addedOrModified.append(item)
                        }
                    case .removed(let res):
                        if case let .service(name, type, domain, _) = res.endpoint {
                            removedIDs.append("\(name)|\(type)|\(domain)")
                        }
                    default:
                        break
                    }
                }
                let addedSnapshot = addedOrModified
                let removedSnapshot = removedIDs
                Task { @MainActor [weak self] in
                    guard let self, self.isBrowsing else { return }
                    for rid in removedSnapshot {
                        self.serviceMap.removeValue(forKey: rid)
                    }
                    for item in addedSnapshot {
                        if let existing = self.serviceMap[item.id] {
                            var updated = item
                            updated.resolvedAddresses = existing.resolvedAddresses
                            updated.resolvedPort = existing.resolvedPort
                            self.serviceMap[item.id] = updated
                        } else {
                            self.serviceMap[item.id] = item
                        }
                    }
                    self.services = self.serviceMap.values.sorted {
                        $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                    }
                    self.statusText = "\(self.services.count) live mDNS services"
                }
            }
            browser.start(queue: mdnsQueue)
            browsers.append(browser)
        }
    }

    nonisolated private static func parseResult(_ res: NWBrowser.Result) -> MDNSResolvedService? {
        guard case let .service(name, type, domain, _) = res.endpoint else { return nil }
        var txtPairs: [(String, String)] = []
        if case let .bonjour(record) = res.metadata {
            for key in record.dictionary.keys.sorted() {
                if let entry = record.getEntry(for: key) {
                    switch entry {
                    case .string(let s):
                        txtPairs.append((key, s))
                    case .data(let d):
                        if let utf = String(data: d, encoding: .utf8), utf.allSatisfy({ $0.isASCII && !$0.isNewline }) {
                            txtPairs.append((key, utf))
                        } else {
                            txtPairs.append((key, "0x" + d.map { String(format: "%02X", $0) }.joined()))
                        }
                    case .none:
                        txtPairs.append((key, "(flag)"))
                    case .empty:
                        txtPairs.append((key, "(empty)"))
                    @unknown default:
                        txtPairs.append((key, record.dictionary[key] ?? ""))
                    }
                } else {
                    txtPairs.append((key, record.dictionary[key] ?? ""))
                }
            }
        }
        return MDNSResolvedService(id: "\(name)|\(type)|\(domain)", name: name, type: type, domain: domain, endpoint: res.endpoint, txtEntries: txtPairs)
    }

    func toggleOrResolveService(_ service: MDNSResolvedService) {
        if selectedServiceID == service.id {
            selectedServiceID = nil
            return
        }
        selectedServiceID = service.id
        activeResolveConnections.removeValue(forKey: service.id)?.cancel()

        let isUDP = service.type.contains("_udp")
        let conn = NWConnection(to: service.endpoint, using: isUDP ? .udp : .tcp)
        activeResolveConnections[service.id] = conn
        let svcID = service.id

        conn.stateUpdateHandler = { [weak self, weak conn] state in
            switch state {
            case .ready:
                guard let conn else { return }
                let remote = conn.currentPath?.remoteEndpoint
                var addrList: [String] = []
                var portVal: UInt16? = nil
                if case let .hostPort(host, port) = remote {
                    portVal = port.rawValue
                    switch host {
                    case .ipv4(let v4): addrList.append("\(v4)")
                    case .ipv6(let v6): addrList.append("\(v6)")
                    case .name(let n, _): addrList.append(n)
                    @unknown default: break
                    }
                }
                conn.cancel()
                let resolvedAddrs = addrList
                let resolvedPort = portVal
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.activeResolveConnections.removeValue(forKey: svcID)
                    if var existing = self.serviceMap[svcID] {
                        existing.resolvedAddresses = resolvedAddrs
                        existing.resolvedPort = resolvedPort
                        self.serviceMap[svcID] = existing
                        self.services = self.serviceMap.values.sorted {
                            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                        }
                    }
                }
            case .failed:
                conn?.cancel()
                Task { @MainActor [weak self] in
                    self?.activeResolveConnections.removeValue(forKey: svcID)
                }
            default:
                break
            }
        }
        conn.start(queue: resolveQueue)
        resolveQueue.asyncAfter(deadline: .now() + 2.5) { [weak self, weak conn] in
            conn?.cancel()
            Task { @MainActor [weak self] in
                self?.activeResolveConnections.removeValue(forKey: svcID)
            }
        }
    }

    func pause() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        activeResolveConnections.values.forEach { $0.cancel() }
        activeResolveConnections.removeAll()
        isBrowsing = false
        statusText = "mDNS Inspector Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {
        startBrowse()
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(MDNSInspectorView(plugin: self, compact: compact))
    }
}

private struct MDNSInspectorView: View {
    @ObservedObject var plugin: MDNSInspectorPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.services.count) mDNS Services")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isBrowsing ? "Stop" : "Scan mDNS") { plugin.toggleBrowse() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isBrowsing ? LabTheme.amber : LabTheme.emerald, isActive: plugin.isBrowsing))
            }

            if !compact {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(plugin.services) { svc in
                            Button {
                                plugin.toggleOrResolveService(svc)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(svc.name)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(svc.type)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.emerald)
                                    }

                                    if !svc.resolvedAddresses.isEmpty || svc.resolvedPort != nil {
                                        let addr = svc.resolvedAddresses.isEmpty ? "Host" : svc.resolvedAddresses.joined(separator: ", ")
                                        let port = svc.resolvedPort.map { ":\($0)" } ?? ""
                                        Text("Resolved: \(addr)\(port)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(LabTheme.cobalt)
                                    }

                                    if plugin.selectedServiceID == svc.id {
                                        if svc.txtEntries.isEmpty {
                                            Text("No TXT records advertised")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(LabTheme.secondaryText)
                                        } else {
                                            ForEach(svc.txtEntries, id: \.key) { pair in
                                                Text("\(pair.key) = \(pair.value)")
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(LabTheme.primaryText)
                                            }
                                        }
                                    } else if !svc.txtEntries.isEmpty {
                                        Text("Tap to resolve & inspect \(svc.txtEntries.count) TXT keys")
                                            .font(.system(size: 10))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LabTheme.cardSurface)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 190)
                .padding(6)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}
