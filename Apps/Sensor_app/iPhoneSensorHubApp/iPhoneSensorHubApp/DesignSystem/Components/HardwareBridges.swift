import SwiftUI
import UIKit
@preconcurrency import AVFoundation
import AVKit

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewHostView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewHostView {
        let v = PreviewHostView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewHostView, context: Context) {
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
    }
}

struct VolumeShutterBridge: UIViewRepresentable {
    var isEnabled: Bool
    var onTrigger: () -> Void

    final class Coordinator {
        var onTrigger: () -> Void
        var interaction: AVCaptureEventInteraction?
        init(onTrigger: @escaping () -> Void) { self.onTrigger = onTrigger }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onTrigger: onTrigger)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        let interaction = AVCaptureEventInteraction { event in
            if event.phase == .ended {
                context.coordinator.onTrigger()
            }
        }
        interaction.isEnabled = isEnabled
        view.addInteraction(interaction)
        context.coordinator.interaction = interaction
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTrigger = onTrigger
        context.coordinator.interaction?.isEnabled = isEnabled
    }
}
