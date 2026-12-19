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
final class TouchAndAuthPlugin: ObservableObject {
    let id = "plugin.touchAuth"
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

}
