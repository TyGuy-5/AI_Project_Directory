import SwiftUI
import Combine
import Foundation
import NearbyInteraction
import MultipeerConnectivity
import simd

@MainActor
final class UWBRadarPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.uwbRadar"
    let title = "UWB Precision Spatial Radar"
    let subtitle = "Centimeter ranging & 3D azimuth/elevation via Ultra Wideband"
    let icon = "scope"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.rfConnectivity

    let infoOverview = "Uses the Apple Ultra Wideband (U1 / 2nd-gen UWB) chip via NearbyInteraction and peer-to-peer MultipeerConnectivity discovery-token exchange to measure centimeter-accurate distance and 3D azimuth/elevation vectors to another iPhone or UWB accessory."
    let hardwareSource = "Ultra Wideband U1/U2 Chip | NearbyInteraction NISession | MultipeerConnectivity"
    let usageTips = "Open Sensor Hub on two UWB-equipped iPhones on the same Wi-Fi/Bluetooth range and tap Start UWB Radar on both. Tokens exchange automatically to display live range (cm) and 3D bearing."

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
    private var peerTokenReceived: Bool = false
    private let serviceType = "sensorhub-uwb"

    override init() {
        super.init()
        isSupported = NISession.deviceCapabilities.supportsPreciseDistanceMeasurement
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
        peerTokenReceived = false
        statusText = "Searching for nearby UWB peer..."

        let session = NISession()
        session.delegate = self
        niSession = session

        let localPeer = MCPeerID(displayName: UIDevice.current.name)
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
        isActive = false
        peerTokenReceived = false
        statusText = isSupported ? "UWB Standby" : "UWB Unsupported"
    }

    func resume() {}

    private func sendDiscoveryToken(to session: MCSession, peer: MCPeerID) {
        guard let token = niSession?.discoveryToken,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else { return }
        try? session.send(data, toPeers: [peer], with: .reliable)
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(UWBRadarView(plugin: self, compact: compact))
    }
}

extension UWBRadarPlugin: NISessionDelegate, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard let obj = nearbyObjects.first else { return }
        let dist = obj.distance
        let dir = obj.direction
        let horiz = obj.horizontalAngle

        Task { @MainActor [weak self] in
            guard let self else { return }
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
            self?.statusText = "UWB Invalidated: \(msg)"
            self?.isActive = false
        }
    }

    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let name = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self else { return }
            if state == .connected {
                self.peerName = name
                self.statusText = "Connected to \(name) — exchanging token..."
                self.sendDiscoveryToken(to: session, peer: peerID)
            } else if state == .notConnected {
                self.statusText = "Peer disconnected"
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data) else { return }
        let peerDisplay = peerID.displayName
        Task { @MainActor [weak self] in
            guard let self, let ni = self.niSession else { return }
            let config = NINearbyPeerConfiguration(peerToken: token)
            ni.run(config)
            self.peerTokenReceived = true
            self.peerName = peerDisplay
            self.statusText = "UWB Ranging Active (\(peerDisplay))"
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor [weak self] in
            invitationHandler(true, self?.mcSession)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor [weak self] in
            guard let self, let mc = self.mcSession else { return }
            browser.invitePeer(peerID, to: mc, withContext: nil, timeout: 10)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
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
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start UWB") { plugin.toggle() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(!plugin.isSupported)
            }

            HStack(spacing: 10) {
                MetricCell(label: "PEER", value: plugin.peerName)
                MetricCell(label: "AZIMUTH", value: plugin.azimuthDeg.map { String(format: "%+.1f°", $0) } ?? "--")
                MetricCell(label: "ELEVATION", value: plugin.elevationDeg.map { String(format: "%+.1f°", $0) } ?? "--")
            }

            if !compact {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) * 0.42
                    for frac in [0.33, 0.66, 1.0] {
                        let r = radius * frac
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(LabTheme.hairline), lineWidth: 1)
                    }
                    var cross = Path()
                    cross.move(to: CGPoint(x: center.x - radius, y: center.y))
                    cross.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    cross.move(to: CGPoint(x: center.x, y: center.y - radius))
                    cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    ctx.stroke(cross, with: .color(LabTheme.hairline), lineWidth: 1)

                    if let dist = plugin.distanceMeters {
                        let azRad = (plugin.azimuthDeg ?? 0) * .pi / 180.0
                        let normDist = min(1.0, Double(dist) / 10.0)
                        let px = center.x + CGFloat(sin(azRad) * normDist) * radius
                        let py = center.y - CGFloat(cos(azRad) * normDist) * radius
                        let dotRect = CGRect(x: px - 6, y: py - 6, width: 12, height: 12)
                        ctx.fill(Path(ellipseIn: dotRect), with: .color(LabTheme.cobalt))
                    }
                }
                .frame(height: 120)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}
