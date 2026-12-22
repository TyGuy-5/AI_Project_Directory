import Foundation

/// Shared FIFO serial queue for AVCaptureSession startRunning / stopRunning transitions
/// so switching between camera instruments finishes stopping the previous session first.
enum SharedCameraQueue {
    static let queue = DispatchQueue(label: "com.sensorhub.shared.camera", qos: .userInitiated)
}
