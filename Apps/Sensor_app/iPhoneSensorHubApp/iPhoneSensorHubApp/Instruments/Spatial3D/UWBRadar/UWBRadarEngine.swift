import Combine
import Foundation
import NearbyInteraction
import MultipeerConnectivity
import UIKit
import simd

@MainActor
final class UWBRadarPlugin: NSObject, ObservableObject {
    let id = "plugin.uwbRadar"

    var isRunning: Bool { isActive }

    @Published var isSupported: Bool = false
    @Published var isActive: Bool = false
    @Published var statusText: String = "Standby"
    @Published var peerName: String = "--"
    @Published var distanceMeters: Float? = nil
    @Published var azimuthDeg: Double? = nil
    @Published var elevationDeg: Double? = nil
    @Published var horizontalAngleDeg: Double? = nil
    @Published var rangeHistory: [Double] = Array(repeating: 0, count: 40)

    private var niSession: NISession?
    private var peerID: MCPeerID?
    private var mcSession: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private let serviceType = "sensorhub-uwb"
    private let localPeerTag = "UWB-\(String(UUID().uuidString.prefix(6)))"
    weak var boundContext: SharedSensorContext?

    override init() {
        super.init()
        isSupported = NISession.deviceCapabilities.supportsPreciseDistanceMeasurement
        statusText = isSupported ? "UWB Standby" : "No UWB Hardware"
    }

    func toggle() {
        if isActive { pause() } else { start() }
    }

    func start() {
        guard isSupported else {
            statusText = "UWB hardware unavailable on this device"
            return
        }
        pause()
        isActive = true
        rangeHistory = Array(repeating: 0, count: 40)
        statusText = "Searching for nearby UWB peer..."
        boundContext?.setPluginActive(id, isActive: true)

        let session = NISession()
        session.delegate = self
        niSession = session

        // Unique peer ID avoids iOS 16+ generic "iPhone" collisions.
        let localPeer = MCPeerID(displayName: localPeerTag)
        peerID = localPeer
        let mc = MCSession(peer: localPeer, securityIdentity: nil, encryptionPreference: .required)
        mc.delegate = self
        mcSession = mc

        let adv = MCNearbyServiceAdvertiser(peer: localPeer, discoveryInfo: nil, serviceType: serviceType)
        adv.delegate = self
        adv.startAdvertisingPeer()
        advertiser = adv

        let brw = MCNearbyServiceBrowser(peer: localPeer, serviceType: serviceType)
        brw.delegate = self
        brw.startBrowsingForPeers()
        browser = brw
    }

    func pause() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        mcSession?.disconnect()
        niSession?.invalidate()
        advertiser = nil
        browser = nil
        mcSession = nil
        niSession = nil
        peerID = nil
        isActive = false
        distanceMeters = nil
        azimuthDeg = nil
        elevationDeg = nil
        horizontalAngleDeg = nil
        peerName = "--"
        statusText = isSupported ? "UWB Standby" : "UWB Unsupported"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    private func sendDiscoveryToken(to session: MCSession, peer: MCPeerID) {
        guard let token = niSession?.discoveryToken,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else {
            statusText = "Discovery token not ready yet"
            return
        }
        do {
            try session.send(data, toPeers: [peer], with: .reliable)
        } catch {
            statusText = "Token send failed: \(error.localizedDescription)"
        }
    }

}

extension UWBRadarPlugin: NISessionDelegate, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard let obj = nearbyObjects.first else { return }
        let dist = obj.distance
        let dir = obj.direction
        let horiz = obj.horizontalAngle

        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.niSession === session else { return }
            self.distanceMeters = dist
            if let dist {
                self.rangeHistory.append(Double(dist))
                if self.rangeHistory.count > 40 { self.rangeHistory.removeFirst() }
            }
            if let dir {
                let az = Double(atan2(dir.x, -dir.z)) * 180.0 / .pi
                let el = Double(asin(Swift.max(-1.0, Swift.min(1.0, dir.y)))) * 180.0 / .pi
                self.azimuthDeg = az
                self.elevationDeg = el
            } else {
                self.azimuthDeg = nil
                self.elevationDeg = nil
            }
            self.horizontalAngleDeg = horiz.map { Double($0) * 180.0 / .pi }
            self.statusText = dist != nil ? "UWB Locked" : "Ranging..."
        }
    }

    nonisolated func session(_ session: NISession, didInvalidateWith error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.niSession === session else { return }
            self.pause()
            self.statusText = "UWB Invalidated: \(msg)"
        }
    }

    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let name = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.mcSession === session else { return }
            if state == .connected {
                self.peerName = name
                self.statusText = "Connected to \(name) — exchanging token..."
                self.sendDiscoveryToken(to: session, peer: peerID)
            } else if state == .notConnected {
                self.peerName = "--"
                self.distanceMeters = nil
                self.azimuthDeg = nil
                self.elevationDeg = nil
                self.horizontalAngleDeg = nil
                self.statusText = "Peer disconnected — searching..."
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data) else { return }
        let peerDisplay = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let ni = self.niSession else { return }
            ni.run(NINearbyPeerConfiguration(peerToken: token))
            self.peerName = peerDisplay
            self.statusText = "UWB Ranging Active (\(peerDisplay))"
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // Safely call handler synchronously on delegate queue if plugin isn't active; otherwise accept with session.
        nonisolated(unsafe) let handler = invitationHandler
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let mc = self.mcSession else {
                handler(false, nil)
                return
            }
            handler(true, mc)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let remoteName = peerID.displayName
        let myName = localPeerTag
        // Deterministic tie-breaker prevents simultaneous mutual-invite glare races.
        guard myName < remoteName else { return }
        nonisolated(unsafe) let brw = browser
        nonisolated(unsafe) let target = peerID
        Task { @MainActor [weak self] in
            guard let self, self.isActive, let mc = self.mcSession else { return }
            brw.invitePeer(target, to: mc, withContext: nil, timeout: 10)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.statusText = "Local Network adv error: \(msg)"
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.statusText = "Local Network browse error: \(msg)"
        }
    }
}
