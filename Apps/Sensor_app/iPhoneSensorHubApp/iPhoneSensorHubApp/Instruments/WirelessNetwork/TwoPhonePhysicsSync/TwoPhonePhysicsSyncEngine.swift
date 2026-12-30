import Foundation
import Combine
import MultipeerConnectivity

nonisolated struct PhysicsSyncPacket: Codable, Sendable {
    enum Kind: String, Codable, Sendable {
        case ping
        case pong
        case eventStamp
    }
    let kind: Kind
    let seq: Int
    let t1: Double
    let t2: Double
    let t3: Double
    let label: String
}

nonisolated struct SyncSample: Sendable {
    let rttMs: Double
    let offsetMs: Double
}

@MainActor
final class TwoPhonePhysicsSyncPlugin: NSObject, ObservableObject {
    let id = "plugin.twoPhonePhysics"
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var peerNames: [String] = []
    @Published var offsetMs: Double = 0
    @Published var rttMs: Double = 0
    @Published var jitterMs: Double = 0
    @Published var syncSampleCount: Int = 0
    @Published var baselineDistanceM: Double = 10.0
    @Published var lastLocalEventEpoch: Double? = nil
    @Published var lastRemoteEventEpoch: Double? = nil
    @Published var measuredSpeedMps: Double? = nil
    @Published var statusText: String = "Standby — link two iPhones over local Wi-Fi / AWDL."

    private let serviceType = "shb-phys-sync"
    private let nodeName = "Phys-\(String(UUID().uuidString.prefix(5)))"
    private var peerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var pingTimer: Timer?
    private var seq: Int = 0
    private var syncSamples: [SyncSample] = []
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        pause()
        let me = MCPeerID(displayName: nodeName)
        peerID = me
        let ses = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        ses.delegate = self
        session = ses

        let adv = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: serviceType)
        adv.delegate = self
        adv.startAdvertisingPeer()
        advertiser = adv

        let brw = MCNearbyServiceBrowser(peer: me, serviceType: serviceType)
        brw.delegate = self
        brw.startBrowsingForPeers()
        browser = brw

        isActive = true
        syncSamples.removeAll()
        statusText = "Searching peer as \(nodeName)..."
        context.setPluginActive(id, isActive: true)

        pingTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sendPing()
            }
        }
    }

    func sendPing() {
        guard isActive, let ses = session, !ses.connectedPeers.isEmpty else { return }
        seq &+= 1
        let pkt = PhysicsSyncPacket(kind: .ping, seq: seq, t1: CFAbsoluteTimeGetCurrent(), t2: 0, t3: 0, label: nodeName)
        send(pkt, to: ses.connectedPeers, via: ses)
    }

    func markAcousticEvent() {
        let now = CFAbsoluteTimeGetCurrent()
        lastLocalEventEpoch = now
        recomputeSpeedOfSound()
        if let ses = session, !ses.connectedPeers.isEmpty {
            let pkt = PhysicsSyncPacket(kind: .eventStamp, seq: seq, t1: now, t2: 0, t3: 0, label: nodeName)
            send(pkt, to: ses.connectedPeers, via: ses)
            statusText = "Marked event & sent to peer."
        } else {
            statusText = "Marked local event (awaiting peer link)."
        }
    }

    func resetMeasurements() {
        lastLocalEventEpoch = nil
        lastRemoteEventEpoch = nil
        measuredSpeedMps = nil
        syncSamples.removeAll()
        syncSampleCount = 0
        offsetMs = 0; rttMs = 0; jitterMs = 0
    }

    private func send(_ pkt: PhysicsSyncPacket, to peers: [MCPeerID], via ses: MCSession) {
        if let data = try? JSONEncoder().encode(pkt) {
            try? ses.send(data, toPeers: peers, with: .reliable)
        }
    }

    private func recordPong(t1: Double, t2: Double, t3: Double, t4: Double) {
        // NTP four-timestamp clock offset & RTT
        let rtt = (t4 - t1) - (t3 - t2)
        let offset = ((t2 - t1) + (t3 - t4)) * 0.5
        guard rtt >= 0, rtt < 1.0 else { return }
        syncSamples.append(SyncSample(rttMs: rtt * 1000.0, offsetMs: offset * 1000.0))
        if syncSamples.count > 40 { syncSamples.removeFirst() }
        syncSampleCount = syncSamples.count

        // Keep lowest-RTT half for jitter-resistant median offset estimate
        let sortedByRTT = syncSamples.sorted { $0.rttMs < $1.rttMs }
        let bestHalf = Array(sortedByRTT.prefix(max(1, sortedByRTT.count / 2)))
        let offsets = bestHalf.map(\.offsetMs).sorted()
        let rtts = bestHalf.map(\.rttMs).sorted()
        offsetMs = offsets[offsets.count / 2]
        rttMs = rtts[rtts.count / 2]
        let meanOff = offsets.reduce(0, +) / Double(offsets.count)
        let varOff = offsets.reduce(0.0) { $0 + ($1 - meanOff) * ($1 - meanOff) } / Double(offsets.count)
        jitterMs = sqrt(varOff)
        recomputeSpeedOfSound()
    }

    private func recomputeSpeedOfSound() {
        guard let tLocal = lastLocalEventEpoch, let tRemote = lastRemoteEventEpoch else { return }
        // Remote clock expressed in local time: tRemote_local = tRemote - (offsetMs / 1000)
        let dt = abs(tLocal - (tRemote - (offsetMs / 1000.0)))
        guard dt > 0.002 else { return }
        measuredSpeedMps = baselineDistanceM / dt
    }

    func pause() {
        pingTimer?.invalidate()
        pingTimer = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil; browser = nil; session = nil; peerID = nil
        isActive = false
        peerNames.removeAll()
        statusText = "Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}
}

extension TwoPhonePhysicsSyncPlugin: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peers = session.connectedPeers.map(\.displayName)
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.session === session else { return }
            self.peerNames = peers
            self.statusText = peers.isEmpty ? "Searching peers..." : "Linked (\(peers.joined(separator: ", "))) — syncing clock..."
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let tRecv = CFAbsoluteTimeGetCurrent()
        guard let pkt = try? JSONDecoder().decode(PhysicsSyncPacket.self, from: data) else { return }
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.session === session else { return }
            switch pkt.kind {
            case .ping:
                let pong = PhysicsSyncPacket(kind: .pong, seq: pkt.seq, t1: pkt.t1, t2: tRecv, t3: CFAbsoluteTimeGetCurrent(), label: self.nodeName)
                self.send(pong, to: [peerID], via: session)
            case .pong:
                self.recordPong(t1: pkt.t1, t2: pkt.t2, t3: pkt.t3, t4: tRecv)
            case .eventStamp:
                self.lastRemoteEventEpoch = pkt.t1
                self.recomputeSpeedOfSound()
                self.statusText = "Received peer event stamp."
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        nonisolated(unsafe) let handler = invitationHandler
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let ses = self.session else { handler(false, nil); return }
            handler(true, ses)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let mine = nodeName
        guard mine < peerID.displayName else { return }
        nonisolated(unsafe) let brw = browser
        nonisolated(unsafe) let target = peerID
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let ses = self.session else { return }
            brw.invitePeer(target, to: ses, withContext: nil, timeout: 10)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {}
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {}
}
