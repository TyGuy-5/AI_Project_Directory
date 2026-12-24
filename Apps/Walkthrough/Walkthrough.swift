import SwiftUI
import SceneKit
import RoomPlan
import simd

struct WalkView: UIViewRepresentable {
    let scene: SCNScene

    func makeCoordinator() -> Coordinator {
        Coordinator(camera: scene.rootNode.childNode(withName: "camera", recursively: false)!)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = context.coordinator.camera
        for (fingers, action) in [(1, #selector(Coordinator.look(_:))),
                                  (2, #selector(Coordinator.walk(_:)))] {
            let pan = UIPanGestureRecognizer(target: context.coordinator, action: action)
            pan.minimumNumberOfTouches = fingers
            pan.maximumNumberOfTouches = fingers
            view.addGestureRecognizer(pan)
        }
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    final class Coordinator: NSObject {
        let camera: SCNNode
        init(camera: SCNNode) { self.camera = camera }

        @objc func look(_ g: UIPanGestureRecognizer) {
            let d = g.translation(in: g.view)
            camera.eulerAngles.y += Float(d.x) * 0.005
            camera.eulerAngles.x = min(1.3, max(-1.3, camera.eulerAngles.x + Float(d.y) * 0.005))
            g.setTranslation(.zero, in: g.view)
        }

        @objc func walk(_ g: UIPanGestureRecognizer) {
            let d = g.translation(in: g.view)
            let yaw = camera.eulerAngles.y
            let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
            let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
            camera.simdPosition += (forward * Float(-d.y) + right * Float(d.x)) * 0.01
            g.setTranslation(.zero, in: g.view)
        }
    }
}
