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
    let title = "mDNS TXT & Endpoint Inspector"
    let subtitle = "Resolve Bonjour, Matter, Thread, AirPlay & HomeKit IP/Port + TXT metadata"
    let icon = "bonjour"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Discovers Bonjour, Matter (_matter._tcp, _matterc._udp), Thread Border Router (_meshcop._udp), HomeKit (_hap._tcp), AirPlay, SSH, and HTTP mDNS services on your local LAN, extracts raw NWTXTRecord key-value pairs, and actively resolves each device's IPv4/IPv6 address and TCP/UDP port."
    let hardwareSource = "Network.framework NWBrowser | NWTXTRecord | NWConnection Endpoint Resolution"
    let usageTips = "Tap Scan mDNS to populate discovered LAN services, then tap any device row to resolve its live IPv4/IPv6 endpoint and inspect all TXT metadata keys."

    @Published var isBrowsing: Bool = false
    @Published var statusText: String = "mDNS Inspector Standby"
    @Published var services: [MDNSResolvedService] = []
    @Published var selectedServiceID: String? = nil

    private var browsers: [NWBrowser] = []
    private var serviceMap: [String: MDNSResolvedService] = [:]
    private let mDnsTypes = [
        "_matter._tcp", "_matterc._udp", "_meshcop._udp",
        "_hap._tcp", "_airplay._tcp", "_http._tcp", "_ssh._tcp", "_smb._tcp"
    ]

    func toggleBrowse() {
        if isBrowsing { pause() } else { startBrowse() }
    }

    func startBrowse() {
        pause()
        isBrowsing = true
        serviceMap.removeAll()
        services.removeAll()
        statusText = "Browsing Bonjour / Matter / Thread..."

        let queue = DispatchQueue(label: "com.sensorhub.mdns")
        for svcType in mDnsTypes {
            let params = NWParameters()
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: svcType, domain: "local."), using: params)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                var batch: [MDNSResolvedService] = []
                for res in results {
                    if case let .service(name, type, domain, _) = res.endpoint {
                        var txtPairs: [(String, String)] = []
                        if case let .bonjour(record) = res.metadata {
                            for key in record.dictionary.keys.sorted() {
                                let val = record.dictionary[key] ?? ""
                                txtPairs.append((key, val))
                            }
                        }
                        let key = "\(name)|\(type)|\(domain)"
                        batch.append(MDNSResolvedService(id: key, name: name, type: type, domain: domain, endpoint: res.endpoint, txtEntries: txtPairs))
                    }
                }
                let capturedBatch = batch
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    for item in capturedBatch {
                        if let existing = self.serviceMap[item.id] {
                            var updated = item
                            updated.resolvedAddresses = existing.resolvedAddresses
                            updated.resolvedPort = existing.resolvedPort
                            self.serviceMap[item.id] = updated
                        } else {
                            self.serviceMap[item.id] = item
                        }
                    }
                    self.services = self.serviceMap.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                    self.statusText = "\(self.services.count) mDNS services"
                }
            }
            browser.start(queue: queue)
            browsers.append(browser)
        }
    }

    func resolveService(_ service: MDNSResolvedService) {
        selectedServiceID = service.id
        let isUDP = service.type.contains("_udp")
        let params: NWParameters = isUDP ? .udp : .tcp
        let conn = NWConnection(to: service.endpoint, using: params)
        let queue = DispatchQueue(label: "com.sensorhub.mdnsresolve")

        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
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
                let resolvedP = portVal
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if var existing = self.serviceMap[service.id] {
                        existing.resolvedAddresses = resolvedAddrs
                        existing.resolvedPort = resolvedP
                        self.serviceMap[service.id] = existing
                        self.services = self.serviceMap.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                    }
                }
            case .failed:
                conn.cancel()
            default:
                break
            }
        }
        conn.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 2.5) {
            conn.cancel()
        }
    }

    func pause() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        isBrowsing = false
        statusText = "Paused"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(MDNSInspectorView(plugin: self, compact: compact))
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
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isBrowsing ? "Stop" : "Scan mDNS") { plugin.toggleBrowse() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isBrowsing ? LabTheme.amber.opacity(0.14) : LabTheme.emerald.opacity(0.14))
                    .foregroundStyle(plugin.isBrowsing ? LabTheme.amber : LabTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(plugin.services) { svc in
                            Button {
                                plugin.resolveService(svc)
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
                                        Text("Resolved: \(svc.resolvedAddresses.joined(separator: ", ")) :\(svc.resolvedPort.map { "\($0)" } ?? "--")")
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
                                        Text("Tap to resolve IP & inspect \(svc.txtEntries.count) TXT keys")
                                            .font(.system(size: 10))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 170)
            }
        }
    }
}
