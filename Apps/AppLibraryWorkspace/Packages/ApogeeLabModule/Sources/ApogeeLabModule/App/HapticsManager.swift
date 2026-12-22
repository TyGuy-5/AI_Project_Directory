import UIKit

@MainActor
enum HapticsManager {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()

    static func partSnap() { light.impactOccurred() }
    static func ignition() { heavy.impactOccurred(intensity: 0.9) }
    static func stageSeparation() { medium.impactOccurred(intensity: 1.0) }
    static func chuteDeploy() { medium.impactOccurred(intensity: 0.7) }
    static func crash() { notify.notificationOccurred(.error) }
    static func success() { notify.notificationOccurred(.success) }
    static func warning() { notify.notificationOccurred(.warning) }
}