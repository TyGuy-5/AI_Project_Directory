import Foundation
import AVFoundation

/// Safe LED torch helper that only calls unlockForConfiguration() after lock succeeds.
enum SharedTorchHelper {
    @discardableResult
    static func setTorch(
        on: Bool,
        level: Float = 0.75,
        device: AVCaptureDevice? = AVCaptureDevice.default(for: .video)
    ) -> Bool {
        guard let dev = device, dev.hasTorch else { return false }
        let targetMode: AVCaptureDevice.TorchMode = on ? .on : .off
        guard dev.isTorchModeSupported(targetMode) else { return false }
        do {
            try dev.lockForConfiguration()
            defer { dev.unlockForConfiguration() }
            if on {
                let clamped = Swift.max(0.01, Swift.min(1.0, level))
                try dev.setTorchModeOn(level: clamped)
            } else {
                dev.torchMode = .off
            }
            return true
        } catch {
            return false
        }
    }
}
