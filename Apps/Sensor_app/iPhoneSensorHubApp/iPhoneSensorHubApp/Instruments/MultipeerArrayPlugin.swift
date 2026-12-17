import SwiftUI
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
final class MultipeerArrayPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.multipeerArray"
    let title = "Multi-Device Sensor Array"
    let subtitle = "Encrypted P2P link across 2+ iPhones with live telemetry"
    let icon = "iphone.gen3.radiowaves.left.and.right"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Forms an encrypted peer-to-peer sensor array across multiple iPhones using MultipeerConnectivity with unique node IDs (avoiding iOS 16+ 'iPhone' name collisions) and deterministic invite tie-breaking, streaming IMU, EMF, pressure, battery, SPL, and atomic time delta."
    let hardwareSource = "MultipeerConnectivity (Encrypted) | SharedSensorContext 2 Hz JSON Sync"
    let usageTips = "Open Sensor Hub on two or more iPhones and tap Join Array on each."
    var shouldResumeAfterMasterPause: Bool { false }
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
    private weak var boundContext: SharedSensorContext?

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
        let pkt = PeerTelemetryPacket(
            deviceID: localNodeTag,
            atomicEpoch: (ctx.atomicTime?.atomicDate ?? Date()).timeIntervalSince1970,
            totalG: ctx.motion?.totalG ?? 1.0,
            magUT: ctx.motion?.magMagnitudeUT ?? 0,
            pressureHPa: ctx.motion?.pressureKPa.map { $0 * 10.0 },
            batteryPct: ctx.power?.batteryPercent ?? 0,
            spl: ctx.audio?.estimatedSPL ?? 0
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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(MultipeerArrayView(plugin: self, context: context, compact: compact))
    }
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

private struct MultipeerArrayView: View {
    @ObservedObject var plugin: MultipeerArrayPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.connectedPeerNames.count) Linked Nodes")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Leave" : "Join Array") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.emerald, isActive: plugin.isActive))
            }

            if !compact {
                let localEpoch = (context.atomicTime?.atomicDate ?? Date()).timeIntervalSince1970
                ForEach(Array(plugin.remoteFeeds.values).sorted(by: { $0.deviceID < $1.deviceID })) { feed in
                    let dtMs = (localEpoch - feed.atomicEpoch) * 1000.0
                    let press = feed.pressureHPa.map { String(format: "%.1f hPa", $0) } ?? "-- hPa"
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(feed.deviceID)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(LabTheme.emerald)
                            Spacer()
                            Text(String(format: "Δt %+.0f ms", dtMs))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(LabTheme.cobalt)
                        }
                        Text(String(format: "%.3f g | %.1f µT | %@ | %.0f dB | %d%%", feed.totalG, feed.magUT, press, feed.spl, feed.batteryPct))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(LabTheme.primaryText)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
