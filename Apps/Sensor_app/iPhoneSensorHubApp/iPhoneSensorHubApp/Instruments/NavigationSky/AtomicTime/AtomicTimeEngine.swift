import Foundation
import Combine
import Network
import QuartzCore

@MainActor
final class AtomicTimeManager: ObservableObject {
    @Published var atomicDate: Date = Date()
    @Published var offsetMs: Double = 0.0
    @Published var roundTripMs: Double = 0.0
    @Published var stratum: Int = 0
    @Published var syncStatus: String = "Syncing with time.apple.com..."
    @Published var isSynced: Bool = false
    @Published var lastSyncedAt: Date? = nil
    @Published var isActive: Bool = true

    private var anchorMonotonic: TimeInterval = CACurrentMediaTime()
    private var anchorAtomicEpoch: TimeInterval = Date().timeIntervalSince1970
    private var displayTimer: Timer?
    private var activeConnection: NWConnection?
    private var syncGeneration: Int = 0
    private var timeoutWorkItem: DispatchWorkItem?
    private let ntpQueue = DispatchQueue(label: "com.sensorhub.sntp", qos: .userInitiated)

    init() {
        start()
    }

    deinit {
        displayTimer?.invalidate()
        timeoutWorkItem?.cancel()
        activeConnection?.cancel()
    }

    func start() {
        guard !isActive || displayTimer == nil else { return }
        isActive = true
        syncNow()
        displayTimer?.invalidate()
        displayTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                let elapsed = CACurrentMediaTime() - self.anchorMonotonic
                self.atomicDate = Date(timeIntervalSince1970: self.anchorAtomicEpoch + elapsed)
            }
        }
    }

    func stop() {
        isActive = false
        syncGeneration &+= 1
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        activeConnection?.cancel()
        activeConnection = nil
        displayTimer?.invalidate()
        displayTimer = nil
    }

    func syncNow(host: String = "time.apple.com") {
        syncGeneration &+= 1
        let gen = syncGeneration
        timeoutWorkItem?.cancel()
        activeConnection?.cancel()
        syncStatus = "Querying \(host)..."
        let connection = NWConnection(host: NWEndpoint.Host(host), port: 123, using: .udp)
        activeConnection = connection

        let timeout = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.syncGeneration == gen else { return }
                self.activeConnection?.cancel()
                self.activeConnection = nil
                if host == "time.apple.com" {
                    self.syncNow(host: "time.nist.gov")
                } else {
                    self.syncStatus = "Offline (Using System Clock)"
                }
            }
        }
        timeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: timeout)

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                var packet = Data(count: 48)
                packet[0] = 0x23
                let t1Epoch = Date().timeIntervalSince1970
                let t1Mono = CACurrentMediaTime()

                connection.send(content: packet, completion: .contentProcessed { sendErr in
                    if let sendErr {
                        connection.cancel()
                        Task { @MainActor [weak self] in
                            guard let self, self.syncGeneration == gen else { return }
                            self.timeoutWorkItem?.cancel()
                            self.syncStatus = "SNTP Send Error: \(sendErr.localizedDescription)"
                        }
                        return
                    }

                    connection.receiveMessage { data, _, _, recvErr in
                        let t4Mono = CACurrentMediaTime()
                        let t4Epoch = Date().timeIntervalSince1970
                        connection.cancel()

                        guard recvErr == nil, let data, data.count >= 48 else {
                            Task { @MainActor [weak self] in
                                guard let self, self.syncGeneration == gen else { return }
                                self.timeoutWorkItem?.cancel()
                                if host == "time.apple.com" {
                                    self.syncNow(host: "time.nist.gov")
                                } else {
                                    self.syncStatus = "Offline (Using System Clock)"
                                }
                            }
                            return
                        }

                        let stratumVal = Int(data[1])
                        let t2 = Self.parseNTPTimestamp(data: data, offset: 32)
                        let t3 = Self.parseNTPTimestamp(data: data, offset: 40)

                        let rtt = Swift.max(0.0, (t4Epoch - t1Epoch) - (t3 - t2))
                        let offset = ((t2 - t1Epoch) + (t3 - t4Epoch)) / 2.0
                        let trueNowEpoch = t4Epoch + offset
                        _ = t1Mono

                        Task { @MainActor [weak self] in
                            guard let self, self.syncGeneration == gen else { return }
                            self.timeoutWorkItem?.cancel()
                            self.activeConnection = nil
                            self.anchorMonotonic = t4Mono
                            self.anchorAtomicEpoch = trueNowEpoch
                            self.offsetMs = offset * 1000.0
                            self.roundTripMs = rtt * 1000.0
                            self.stratum = stratumVal
                            self.isSynced = true
                            self.lastSyncedAt = Date()
                            self.syncStatus = "Locked (\(host) | Stratum \(stratumVal))"
                        }
                    }
                })
            case .failed(let err):
                connection.cancel()
                Task { @MainActor [weak self] in
                    guard let self, self.syncGeneration == gen else { return }
                    self.timeoutWorkItem?.cancel()
                    self.activeConnection = nil
                    if host == "time.apple.com" {
                        self.syncNow(host: "time.nist.gov")
                    } else {
                        self.syncStatus = "SNTP Failed: \(err.localizedDescription)"
                    }
                }
            default:
                break
            }
        }
        connection.start(queue: ntpQueue)
    }

    nonisolated private static func parseNTPTimestamp(data: Data, offset: Int) -> TimeInterval {
        let ntpDelta: Double = 2_208_988_800.0
        let sec = UInt32(data[offset]) << 24 |
                  UInt32(data[offset + 1]) << 16 |
                  UInt32(data[offset + 2]) << 8 |
                  UInt32(data[offset + 3])
        let frac = UInt32(data[offset + 4]) << 24 |
                   UInt32(data[offset + 5]) << 16 |
                   UInt32(data[offset + 6]) << 8 |
                   UInt32(data[offset + 7])
        return (Double(sec) - ntpDelta) + (Double(frac) / 4_294_967_296.0)
    }
}
