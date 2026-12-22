import SwiftUI
import Combine
import Foundation
import MultipeerConnectivity
import UIKit

nonisolated struct PeerTelemetryPacket: Codable, Identifiable, Sendable {
    var id: String { deviceName }
    let deviceName: String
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
    let subtitle = "Link 2+ iPhones via P2P Wi-Fi/BLE to compare live feeds"
    let icon = "iphone.gen3.radiowaves.left.and.right"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Forms an ad-hoc peer-to-peer sensor array across multiple iPhones using MultipeerConnectivity (Wi-Fi Direct + BLE discovery). Synchronizes atomic timestamps and streams IMU, magnetometer, barometer, battery, and acoustic SPL side by side."
    let hardwareSource = "MultipeerConnectivity MCSession | SharedSensorContext 2 Hz JSON Sync"
    let usageTips = "Open Sensor Hub on two or more iPhones and tap Join Array on each. Devices discover and pair automatically."

    @Published var isActive: Bool = false
    @Published var connectedPeerNames: [String] = []
    @Published var remoteFeeds: [String: PeerTelemetryPacket] = [:]
    @Published var statusText: String = "Array Standby"

    private let serviceType = "sensorhub-ary"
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
        let me = MCPeerID(displayName: UIDevice.current.name)
        peerID = me
        let ses = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .none)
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
        statusText = "Searching for Sensor Hub peers..."

        txTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.broadcastLocalFeed()
            }
        }
    }

    private func broadcastLocalFeed() {
        guard let ses = session, !ses.connectedPeers.isEmpty, let ctx = boundContext else { return }
        let pkt = PeerTelemetryPacket(
            deviceName: UIDevice.current.name,
            atomicEpoch: (ctx.atomicTime?.atomicDate ?? Date()).timeIntervalSince1970,
            totalG: ctx.motion?.totalG ?? 1.0,
            magUT: ctx.motion?.magMagnitudeUT ?? 0,
            pressureHPa: ctx.motion?.pressureKPa.map { $0 * 10.0 },
            batteryPct: ctx.power?.batteryPercent ?? 0,
            spl: ctx.audio?.estimatedSPL ?? 0
        )
        if let data = try? JSONEncoder().encode(pkt) {
            try? ses.send(data, toPeers: ses.connectedPeers, with: .unreliable)
        }
    }

    func pause() {
        txTimer?.invalidate(); txTimer = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil; browser = nil; session = nil
        isActive = false
        connectedPeerNames.removeAll()
        statusText = "Array Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(MultipeerArrayView(plugin: self, context: context, compact: compact))
    }
}

extension MultipeerArrayPlugin: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peers = session.connectedPeers.map(\.displayName)
        Task { @MainActor [weak self] in
            self?.connectedPeerNames = peers
            self?.statusText = peers.isEmpty ? "Searching peers..." : "\(peers.count) peer(s) linked"
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let pkt = try? JSONDecoder().decode(PeerTelemetryPacket.self, from: data) else { return }
        Task { @MainActor [weak self] in
            self?.remoteFeeds[pkt.deviceName] = pkt
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor [weak self] in
            invitationHandler(true, self?.session)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor [weak self] in
            guard let self, let ses = self.session else { return }
            browser.invitePeer(peerID, to: ses, withContext: nil, timeout: 10)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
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
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Leave" : "Join Array") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.emerald.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                ForEach(Array(plugin.remoteFeeds.values).sorted(by: { $0.deviceName < $1.deviceName })) { feed in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(feed.deviceName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(LabTheme.emerald)
                        Text(String(format: "%.3f g | %.1f µT | %.1f dB | Bat %d%%", feed.totalG, feed.magUT, feed.spl, feed.batteryPct))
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
