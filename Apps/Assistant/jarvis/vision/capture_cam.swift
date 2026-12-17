import AVFoundation
import CoreMedia
import Foundation

// J.A.R.V.I.S. Native macOS Camera Snapper via AVFoundation
class CameraSnapper: NSObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    let output = AVCapturePhotoOutput()
    var saved = false
    let targetPath: String

    init(targetPath: String) {
        self.targetPath = targetPath
        super.init()
    }

    func snap() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            fputs("ERROR: No accessible camera device.\n", stderr)
            exit(1)
        }

        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()

        session.startRunning()

        // Wait brief instant for sensor exposure calibration
        usleep(300000)

        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)

        // Run runloop until photo is saved or timeout
        let start = Date()
        while !saved && Date().timeIntervalSince(start) < 4.0 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }

        session.stopRunning()
        if !saved {
            fputs("ERROR: Camera capture timed out.\n", stderr)
            exit(1)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            fputs("ERROR: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
        guard let data = photo.fileDataRepresentation() else {
            fputs("ERROR: Failed to extract photo data representation.\n", stderr)
            exit(1)
        }
        do {
            try data.write(to: URL(fileURLWithPath: targetPath))
            saved = true
        } catch {
            fputs("ERROR: Failed to write file: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}

let args = CommandLine.arguments
let outputPath = args.count > 1 ? args[1] : "/tmp/jarvis_cam.jpg"
let snapper = CameraSnapper(targetPath: outputPath)
snapper.snap()
