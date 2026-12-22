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
final class MDNSInspectorPlugin: ObservableObject {
    let id = "plugin.mdnsInspector"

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
    weak var boundContext: SharedSensorContext?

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

}
