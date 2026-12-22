import Combine
import Foundation
import MultipeerConnectivity
import UIKit

nonisolated struct PeerTelemetryPacket: Codable, Identifiable, Sendable {
    var id: String { deviceID }
    let deviceID: String
    let atomicEpoch: Double
    let totalG: Double
    let magUT: Double
    let pressureHPa: Double?
    let batteryPct: Int
    let spl: Float
}

@MainActor
final class MultipeerArrayPlugin: NSObject, ObservableObject {
    let id = "plugin.multipeerArray"

    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var connectedPeerNames: [String] = []
    @Published var remoteFeeds: [String: PeerTelemetryPacket] = [:]
    @Published var statusText: String = "Array Standby"

    private let serviceType = "sensorhub-ary"
    private let localNodeTag = "Node-\(String(UUID().uuidString.prefix(6)))"
    private var peerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var txTimer: Timer?
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        pause()
        let me = MCPeerID(displayName: localNodeTag)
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
        statusText = "Searching as \(localNodeTag)..."
        context.setPluginActive(id, isActive: true)

        txTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.broadcastLocalFeed()
            }
        }
    }

    private func broadcastLocalFeed() {
        guard isActive, let ses = session, !ses.connectedPeers.isEmpty, let ctx = boundContext else { return }
        let snap = ctx.snapshotProvider?()
        let pkt = PeerTelemetryPacket(
            deviceID: localNodeTag,
            atomicEpoch: ctx.atomicEpochProvider?() ?? Date().timeIntervalSince1970,
            totalG: ctx.motion?.totalG ?? 1.0,
            magUT: ctx.motion?.magMagnitudeUT ?? 0,
            pressureHPa: ctx.motion?.pressureKPa.map { $0 * 10.0 },
            batteryPct: snap?.batteryPct ?? 0,
            spl: snap?.estSPL ?? ctx.audioSPLProvider?().estimatedSPL ?? 0
        )
        if let data = try? JSONEncoder().encode(pkt) {
            do {
                try ses.send(data, toPeers: ses.connectedPeers, with: .unreliable)
            } catch {
                statusText = "TX warning: \(error.localizedDescription)"
            }
        }
    }

    func pause() {
        txTimer?.invalidate(); txTimer = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil; browser = nil; session = nil; peerID = nil
        isActive = false
        connectedPeerNames.removeAll()
        remoteFeeds.removeAll()
        statusText = "Array Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

}

extension MultipeerArrayPlugin: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peers = session.connectedPeers.map(\.displayName)
        let dropped = (state == .notConnected) ? peerID.displayName : nil
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.session === session else { return }
            self.connectedPeerNames = peers
            if let dropped { self.remoteFeeds.removeValue(forKey: dropped) }
            self.statusText = peers.isEmpty ? "Searching peers..." : "\(peers.count) peer(s) linked"
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let pkt = try? JSONDecoder().decode(PeerTelemetryPacket.self, from: data) else { return }
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.session === session else { return }
            self.remoteFeeds[pkt.deviceID] = pkt
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        nonisolated(unsafe) let handler = invitationHandler
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let ses = self.session else {
                handler(false, nil)
                return
            }
            handler(true, ses)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let myName = localNodeTag
        guard myName < peerID.displayName else { return }
        nonisolated(unsafe) let brw = browser
        nonisolated(unsafe) let target = peerID
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let ses = self.session else { return }
            brw.invitePeer(target, to: ses, withContext: nil, timeout: 10)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in self?.statusText = "Local Network adv error: \(msg)" }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in self?.statusText = "Local Network browse error: \(msg)" }
    }
}
