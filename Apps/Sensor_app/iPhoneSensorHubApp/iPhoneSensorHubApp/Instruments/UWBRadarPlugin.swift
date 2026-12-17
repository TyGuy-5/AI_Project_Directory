import SwiftUI
import Combine
import Foundation
import NearbyInteraction
import MultipeerConnectivity
import UIKit
import simd

@MainActor
final class UWBRadarPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.uwbRadar"
    let title = "UWB Precision Spatial Radar"
    let subtitle = "Centimeter ranging & 3D azimuth/elevation via Ultra Wideband"
    let icon = "scope"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Uses the Apple Ultra Wideband (U1 / U2) chip via NearbyInteraction and peer-to-peer MultipeerConnectivity discovery-token exchange to measure centimeter-accurate distance and 3D azimuth/elevation vectors to another iPhone or UWB accessory."
    let hardwareSource = "Ultra Wideband U1/U2 Chip | NearbyInteraction NISession | MultipeerConnectivity"
    let usageTips = "Open Sensor Hub on two UWB-equipped iPhones nearby and tap Start UWB on both. Uses unique peer IDs with deterministic invite tie-breaking so iOS 16+ devices connect reliably."
    var shouldResumeAfterMasterPause: Bool { false }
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
    private weak var boundContext: SharedSensorContext?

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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(UWBRadarView(plugin: self, compact: compact))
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

private struct UWBRadarView: View {
    @ObservedObject var plugin: UWBRadarPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.distanceMeters.map { String(format: "%.2f m (%.0f cm)", $0, $0 * 100) } ?? (plugin.isSupported ? "Waiting UWB..." : "No UWB Chip"))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start UWB") { plugin.toggle() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isActive))
                    .disabled(!plugin.isSupported)
            }

            HStack(spacing: 8) {
                MetricCell(label: "PEER", value: plugin.peerName)
                MetricCell(label: "AZ / HORIZ", value: plugin.azimuthDeg.map { String(format: "%+.1f°", $0) } ?? (plugin.horizontalAngleDeg.map { String(format: "%+.1f°", $0) } ?? "--"))
                MetricCell(label: "ELEVATION", value: plugin.elevationDeg.map { String(format: "%+.1f°", $0) } ?? "--")
            }

            if !compact {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) * 0.40
                    for (frac, lbl) in [(0.33, "3.3m"), (0.66, "6.6m"), (1.0, "10m")] {
                        let r = radius * frac
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(LabTheme.hairline), lineWidth: 1)
                        ctx.draw(Text(lbl).font(.system(size: 8, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: center.x + r - 10, y: center.y - 6))
                    }
                    var cross = Path()
                    cross.move(to: CGPoint(x: center.x - radius, y: center.y))
                    cross.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    cross.move(to: CGPoint(x: center.x, y: center.y - radius))
                    cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    ctx.stroke(cross, with: .color(LabTheme.hairline), lineWidth: 1)

                    if let dist = plugin.distanceMeters {
                        let azRad = (plugin.azimuthDeg ?? plugin.horizontalAngleDeg ?? 0) * .pi / 180.0
                        let normDist = min(1.0, Double(dist) / 10.0)
                        let px = center.x + CGFloat(sin(azRad) * normDist) * radius
                        let py = center.y - CGFloat(cos(azRad) * normDist) * radius
                        ctx.fill(Path(ellipseIn: CGRect(x: px - 6, y: py - 6, width: 12, height: 12)), with: .color(LabTheme.cobalt))
                    }
                }
                .frame(height: 124)
                .background(LabTheme.wellSurface)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                if plugin.distanceMeters != nil {
                    SparklineChartView(values: plugin.rangeHistory, color: LabTheme.cobalt, title: "RANGE HISTORY (m)", unit: "m")
                }
            }
        }
    }
}
