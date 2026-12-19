import Foundation
import Combine
import UIKit

/// Opt-in infrared proximity sensor monitor (moved out of Cellular/IP card into Silicon & System).
@MainActor
final class ProximityEngine: ObservableObject {
    @Published var isEnabled: Bool = false {
        didSet { UIDevice.current.isProximityMonitoringEnabled = isEnabled }
    }
    @Published var isNear: Bool = false

    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: UIDevice.proximityStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isNear = UIDevice.current.proximityState
            }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        Task { @MainActor in
            UIDevice.current.isProximityMonitoringEnabled = false
        }
    }

    func stop() {
        isEnabled = false
        UIDevice.current.isProximityMonitoringEnabled = false
    }
}
