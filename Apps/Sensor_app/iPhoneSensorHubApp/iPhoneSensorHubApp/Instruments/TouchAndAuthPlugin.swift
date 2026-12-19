import SwiftUI
import Combine
import Foundation
import LocalAuthentication
import UIKit

// MARK: - Multitouch Inspector & Face ID (LocalAuthentication) Lab

enum TouchAuthTab: String, CaseIterable, Identifiable {
    case multitouch = "Multitouch"
    case faceID = "Face ID"
    var id: String { rawValue }
}

struct ActiveTouchPoint: Identifiable, Sendable {
    let id: Int
    let x: CGFloat
    let y: CGFloat
    let majorRadius: CGFloat
    let radiusTolerance: CGFloat
    let force: CGFloat
    let maxForce: CGFloat
}

struct AuthAuditEntry: Identifiable, Sendable {
    let id = UUID()
    let timestamp: String
    let policy: String
    let succeeded: Bool
    let detail: String
}

@MainActor
final class TouchAndAuthPlugin: ObservableObject, InstrumentPlugin {
    let id = "plugin.touchAuth"
    let title = "Multitouch & Face ID Lab"
    let subtitle = "Live touch coordinates/radius & LocalAuthentication check"
    let icon = "hand.tap.fill"
    let accent = LabTheme.slate
    let category: InstrumentCategory = .siliconSystem
    let infoOverview = "Inspects raw multitouch input (simultaneous finger count, X/Y coordinates, majorRadius, radiusTolerance, and force where supported) and runs LocalAuthentication pass/fail biometric checks (Secure Enclave never exposes raw Face ID geometry)."
    let hardwareSource = "UIKit UITouch | LocalAuthentication (LAContext)"
    let usageTips = "Place multiple fingers on the touch pad to inspect radii and tracking IDs. Face ID requires NSFaceIDUsageDescription and a physical device with Face ID enrolled."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { !activeTouches.isEmpty }

    @Published var activeTab: TouchAuthTab = .multitouch

    // Multitouch
    @Published var activeTouches: [ActiveTouchPoint] = []
    @Published var maxSimultaneousTouches: Int = 0

    // Face ID / LocalAuthentication
    @Published var biometryTypeText: String = "--"
    @Published var allowPasscodeFallback: Bool = false
    @Published var authStatusText: String = "Ready to test biometric auth"
    @Published var auditLog: [AuthAuditEntry] = []

    init() {
        refreshBiometryCapability()
    }

    func refreshBiometryCapability() {
        let ctx = LAContext()
        var err: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        switch ctx.biometryType {
        case .faceID:   biometryTypeText = "Face ID"
        case .touchID:  biometryTypeText = "Touch ID"
        case .opticID:  biometryTypeText = "Optic ID"
        case .none:     biometryTypeText = "None"
        @unknown default: biometryTypeText = "Unknown"
        }
    }

    func runAuthTest() {
        let ctx = LAContext()
        let policy: LAPolicy = allowPasscodeFallback ? .deviceOwnerAuthentication : .deviceOwnerAuthenticationWithBiometrics
        let policyName = allowPasscodeFallback ? "Biometrics+Passcode" : "Biometrics Only"
        var canErr: NSError?
        guard ctx.canEvaluatePolicy(policy, error: &canErr) else {
            let msg = canErr?.localizedDescription ?? "Policy unavailable"
            authStatusText = msg
            appendAudit(policy: policyName, succeeded: false, detail: msg)
            return
        }
        ctx.evaluatePolicy(policy, localizedReason: "Test pass/fail authentication inside iPhone Sensor Hub") { [weak self] success, error in
            let detail = success ? "Authenticated (pass)" : (error?.localizedDescription ?? "Failed")
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.authStatusText = detail
                self.appendAudit(policy: policyName, succeeded: success, detail: detail)
            }
        }
    }

    private func appendAudit(policy: String, succeeded: Bool, detail: String) {
        let ts = LabFormatters.shortTime.string(from: Date())
        auditLog.insert(AuthAuditEntry(timestamp: ts, policy: policy, succeeded: succeeded, detail: detail), at: 0)
        if auditLog.count > 12 { auditLog.removeLast() }
    }

    func pause() {
        activeTouches.removeAll()
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(TouchAndAuthView(plugin: self, compact: compact))
    }
}

private struct TouchAndAuthView: View {
    @ObservedObject var plugin: TouchAndAuthPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !compact {
                LabSegmentBar(items: TouchAuthTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)
            }

            if plugin.activeTab == .multitouch {
                HStack(spacing: 8) {
                    MetricCell(label: "ACTIVE", value: "\(plugin.activeTouches.count)", accent: LabTheme.cobalt)
                    MetricCell(label: "PEAK FINGERS", value: "\(plugin.maxSimultaneousTouches)")
                    MetricCell(label: "AVG RADIUS", value: avgRadiusText)
                }

                if !compact {
                    MultiTouchPadView { touches in
                        plugin.activeTouches = touches
                        if touches.count > plugin.maxSimultaneousTouches {
                            plugin.maxSimultaneousTouches = touches.count
                        }
                    }
                    .frame(height: 170)
                    .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(LabTheme.hairline, lineWidth: 1))

                    if !plugin.activeTouches.isEmpty {
                        VStack(spacing: 4) {
                            ForEach(plugin.activeTouches) { t in
                                HStack {
                                    Text("#\(t.id)")
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(LabTheme.cobalt)
                                    Text(String(format: "(%.0f, %.0f)", t.x, t.y))
                                        .font(.system(size: 10.5, design: .monospaced))
                                    Spacer()
                                    Text(String(format: "r=%.1f±%.1f pt", t.majorRadius, t.radiusTolerance))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    MetricCell(label: "BIOMETRY", value: plugin.biometryTypeText, accent: LabTheme.navy)
                    MetricCell(label: "STATUS", value: plugin.auditLog.first.map { $0.succeeded ? "PASS" : "FAIL" } ?? "--", accent: plugin.auditLog.first?.succeeded == true ? LabTheme.emerald : nil)
                }
                if !compact {
                    Toggle("Allow Passcode Fallback", isOn: $plugin.allowPasscodeFallback)
                        .font(.system(size: 11.5, weight: .medium))
                    Button("Run Authentication Check") { plugin.runAuthTest() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, filledWhenInactive: true))
                    Text(plugin.authStatusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    ForEach(plugin.auditLog.prefix(4)) { row in
                        HStack {
                            Text(row.timestamp).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            Text(row.succeeded ? "PASS" : "FAIL")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(row.succeeded ? LabTheme.emerald : LabTheme.crimson)
                            Text(row.detail).font(.system(size: 10)).lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private var avgRadiusText: String {
        guard !plugin.activeTouches.isEmpty else { return "--" }
        let avg = plugin.activeTouches.map(\.majorRadius).reduce(0, +) / CGFloat(plugin.activeTouches.count)
        return String(format: "%.1f pt", avg)
    }
}

private struct MultiTouchPadView: UIViewRepresentable {
    let onUpdate: ([ActiveTouchPoint]) -> Void

    func makeUIView(context: Context) -> TouchPadUIView {
        let v = TouchPadUIView()
        v.isMultipleTouchEnabled = true
        v.backgroundColor = .clear
        v.onUpdate = onUpdate
        return v
    }

    func updateUIView(_ uiView: TouchPadUIView, context: Context) {
        uiView.onUpdate = onUpdate
    }
}

private final class TouchPadUIView: UIView {
    var onUpdate: (([ActiveTouchPoint]) -> Void)?
    private var idMap: [ObjectIdentifier: Int] = [:]
    private var nextID: Int = 1
    private var currentPoints: [ActiveTouchPoint] = []

    private func report(_ touches: Set<UITouch>) {
        var pts: [ActiveTouchPoint] = []
        var liveKeys: Set<ObjectIdentifier> = []
        for t in touches where t.phase != .ended && t.phase != .cancelled {
            let key = ObjectIdentifier(t)
            liveKeys.insert(key)
            if idMap[key] == nil {
                idMap[key] = nextID
                nextID += 1
            }
            let loc = t.location(in: self)
            pts.append(ActiveTouchPoint(
                id: idMap[key] ?? 0,
                x: loc.x,
                y: loc.y,
                majorRadius: t.majorRadius,
                radiusTolerance: t.majorRadiusTolerance,
                force: t.force,
                maxForce: t.maximumPossibleForce
            ))
        }
        idMap = idMap.filter { liveKeys.contains($0.key) }
        currentPoints = pts.sorted { $0.id < $1.id }
        if currentPoints.isEmpty { nextID = 1 }
        setNeedsDisplay()
        onUpdate?(currentPoints)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(event?.touches(for: self) ?? touches)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(event?.touches(for: self) ?? touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(event?.touches(for: self) ?? [])
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        report(event?.touches(for: self) ?? [])
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if currentPoints.isEmpty {
            let text = "Touch here with 1–5 fingers" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let sz = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (rect.width - sz.width) / 2, y: (rect.height - sz.height) / 2), withAttributes: attrs)
            return
        }
        for p in currentPoints {
            let r = max(14, p.majorRadius)
            ctx.setFillColor(UIColor.systemBlue.withAlphaComponent(0.22).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.setStrokeColor(UIColor.systemBlue.cgColor)
            ctx.setLineWidth(2.0)
            ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            let lbl = "#\(p.id)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 10, weight: .bold),
                .foregroundColor: UIColor.label
            ]
            lbl.draw(at: CGPoint(x: p.x - 8, y: p.y - r - 14), withAttributes: attrs)
        }
    }
}
