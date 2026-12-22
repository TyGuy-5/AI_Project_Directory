import Foundation
import Combine
import Network
import CoreTelephony
import Darwin

/// Cellular radio access technology, active network interface, and local IPv4 address.
@MainActor
final class CellularIPEngine: ObservableObject {
    @Published var activeInterface: String = "Checking..."
    @Published var isOffline: Bool = false
    @Published var localIPv4: String = "--"
    @Published var cellularRadio: String = "--"
    @Published var isActive: Bool = false

    private var timer: Timer?
    private var pathMonitor: NWPathMonitor?
    private let pathQueue = DispatchQueue(label: "com.sensorhub.cellularpath")
    private let telephony = CTTelephonyNetworkInfo()

    init() {
        start()
    }

    deinit {
        timer?.invalidate()
        pathMonitor?.cancel()
    }

    func start() {
        isActive = true
        startPathMonitor()
        poll()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
        isActive = false
        timer?.invalidate(); timer = nil
        pathMonitor?.cancel(); pathMonitor = nil
    }

    private func startPathMonitor() {
        pathMonitor?.cancel()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let iface: String
            let offline: Bool
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi"; offline = false }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular"; offline = false }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "Ethernet"; offline = false }
            else if path.status == .satisfied { iface = "Connected"; offline = false }
            else { iface = "Offline"; offline = true }

            Task { @MainActor [weak self] in
                self?.activeInterface = iface
                self?.isOffline = offline
                self?.localIPv4 = Self.fetchLocalIPv4() ?? "--"
            }
        }
        monitor.start(queue: pathQueue)
        pathMonitor = monitor
    }

    private func poll() {
        pollCellularRadio()
        localIPv4 = Self.fetchLocalIPv4() ?? "--"
    }

    private func pollCellularRadio() {
        guard let map = telephony.serviceCurrentRadioAccessTechnology, let raw = map.values.first else {
            cellularRadio = "No Active SIM"
            return
        }
        switch raw {
        case CTRadioAccessTechnologyNR:       cellularRadio = "5G NR (SA)"
        case CTRadioAccessTechnologyNRNSA:    cellularRadio = "5G NR (NSA)"
        case CTRadioAccessTechnologyLTE:      cellularRadio = "4G LTE"
        case CTRadioAccessTechnologyWCDMA:    cellularRadio = "3G WCDMA"
        case CTRadioAccessTechnologyEdge:     cellularRadio = "2G EDGE"
        default:                              cellularRadio = raw.replacingOccurrences(of: "CTRadioAccessTechnology", with: "")
        }
    }

    nonisolated private static func fetchLocalIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            if let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               let namePtr = cur.pointee.ifa_name {
                let name = String(cString: namePtr)
                if name == "en0" || name == "pdp_ip0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        return String(cString: hostname)
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        return nil
    }
}
