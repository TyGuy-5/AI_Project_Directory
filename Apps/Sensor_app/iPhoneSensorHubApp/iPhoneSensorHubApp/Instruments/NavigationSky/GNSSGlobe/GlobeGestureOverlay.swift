import SwiftUI
import UIKit
import simd

enum TwoFingerSwipeMode: String, CaseIterable, Identifiable {
    case polarTilt = "Polar/Tilt"
    case rollTilt = "Roll/Tilt"

    var id: String { rawValue }
}

struct GlobeGestureOverlay: UIViewRepresentable {
    @Binding var orientation: simd_quatf
    @Binding var zoom: CGFloat
    @Binding var lockToGPS: Bool
    let twoFingerMode: TwoFingerSwipeMode
    let onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> GlobeTouchView {
        let view = GlobeTouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.onTouchDown = { [weak coordinator = context.coordinator] in
            coordinator?.stopInertia()
        }

        let singlePan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSinglePan(_:)))
        singlePan.minimumNumberOfTouches = 1
        singlePan.maximumNumberOfTouches = 1
        singlePan.cancelsTouchesInView = true
        singlePan.delegate = context.coordinator

        let twoFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.cancelsTouchesInView = true
        twoFingerPan.delegate = context.coordinator

        let rotation = UIRotationGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRotation(_:)))
        rotation.cancelsTouchesInView = true
        rotation.delegate = context.coordinator

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        pinch.cancelsTouchesInView = true
        pinch.delegate = context.coordinator

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator

        context.coordinator.singlePan = singlePan
        context.coordinator.twoFingerPan = twoFingerPan
        context.coordinator.rotation = rotation
        context.coordinator.pinch = pinch

        view.addGestureRecognizer(singlePan)
        view.addGestureRecognizer(twoFingerPan)
        view.addGestureRecognizer(rotation)
        view.addGestureRecognizer(pinch)
        view.addGestureRecognizer(doubleTap)

        return view
    }

    func updateUIView(_ uiView: GlobeTouchView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ uiView: GlobeTouchView, coordinator: Coordinator) {
        coordinator.stopInertia()
    }

    final class GlobeTouchView: UIView {
        var onTouchDown: (() -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            onTouchDown?()
            super.touchesBegan(touches, with: event)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: GlobeGestureOverlay
        weak var singlePan: UIPanGestureRecognizer?
        weak var twoFingerPan: UIPanGestureRecognizer?
        weak var rotation: UIRotationGestureRecognizer?
        weak var pinch: UIPinchGestureRecognizer?

        private var lastSingleTranslation: CGPoint = .zero
        private var lastTwoFingerTranslation: CGPoint = .zero
        private var lastRotation: CGFloat = 0
        private var lastScale: CGFloat = 1

        private var displayLink: CADisplayLink?
        private var angularVelocityAxis: SIMD3<Float> = .init(0, 1, 0)
        private var angularSpeed: Float = 0
        private var inertiaIsObjectSpace: Bool = false
        private var lastFrameTimestamp: CFTimeInterval = 0

        init(parent: GlobeGestureOverlay) {
            self.parent = parent
        }

        private var zoomSensitivityFactor: Float {
            Float(1.0 / max(1.0, parent.zoom))
        }

        @objc func handleSinglePan(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                stopInertia()
                lastSingleTranslation = .zero
            case .changed:
                let t = gesture.translation(in: gesture.view)
                let dx = Float(t.x - lastSingleTranslation.x)
                let dy = Float(t.y - lastSingleTranslation.y)
                lastSingleTranslation = t

                let dist = hypot(dx, dy)
                guard dist > 0.001 else { return }

                if parent.lockToGPS { parent.lockToGPS = false }

                let axis = simd_normalize(SIMD3<Float>(dy, dx, 0))
                let sensitivity: Float = 0.0075 * zoomSensitivityFactor
                let delta = simd_quatf(angle: dist * sensitivity, axis: axis)
                parent.orientation = simd_normalize(delta * parent.orientation)
            case .ended:
                let v = gesture.velocity(in: gesture.view)
                let vx = Float(v.x)
                let vy = Float(v.y)
                let speed = hypot(vx, vy)
                if speed > 80 {
                    angularVelocityAxis = simd_normalize(SIMD3<Float>(vy, vx, 0))
                    angularSpeed = min(speed * 0.0075 * zoomSensitivityFactor, 4.5)
                    inertiaIsObjectSpace = false
                    startInertia()
                }
                lastSingleTranslation = .zero
            case .cancelled, .failed:
                lastSingleTranslation = .zero
            default:
                break
            }
        }

        @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                stopInertia()
                lastTwoFingerTranslation = .zero
            case .changed:
                let t = gesture.translation(in: gesture.view)
                let dx = Float(t.x - lastTwoFingerTranslation.x)
                let dy = Float(t.y - lastTwoFingerTranslation.y)
                lastTwoFingerTranslation = t

                guard hypot(dx, dy) > 0.001 else { return }

                if parent.lockToGPS { parent.lockToGPS = false }

                let sens: Float = 0.0085 * zoomSensitivityFactor
                switch parent.twoFingerMode {
                case .polarTilt:
                    // Horizontal 2-finger swipe spins around Earth's North–South polar axis (object space).
                    // Vertical 2-finger swipe adjusts oblique axial tilt around screen X-axis.
                    let qPolar = simd_quatf(angle: dx * sens, axis: SIMD3<Float>(0, 1, 0))
                    let qTilt = simd_quatf(angle: dy * sens, axis: SIMD3<Float>(1, 0, 0))
                    parent.orientation = simd_normalize(qTilt * parent.orientation * qPolar)
                case .rollTilt:
                    // Horizontal 2-finger swipe rolls around viewing Z-axis (camera line-of-sight).
                    // Vertical 2-finger swipe adjusts oblique axial tilt around screen X-axis.
                    let qRoll = simd_quatf(angle: -dx * sens * 1.15, axis: SIMD3<Float>(0, 0, 1))
                    let qTilt = simd_quatf(angle: dy * sens, axis: SIMD3<Float>(1, 0, 0))
                    parent.orientation = simd_normalize(qRoll * qTilt * parent.orientation)
                }
            case .ended:
                let v = gesture.velocity(in: gesture.view)
                let vx = Float(v.x)
                let vy = Float(v.y)
                if abs(vx) > 120 && abs(vx) > abs(vy) * 1.4 {
                    if parent.twoFingerMode == .polarTilt {
                        angularVelocityAxis = SIMD3<Float>(0, vx > 0 ? 1 : -1, 0)
                        angularSpeed = min(abs(vx) * 0.0085 * zoomSensitivityFactor, 4.0)
                        inertiaIsObjectSpace = true
                    } else {
                        angularVelocityAxis = SIMD3<Float>(0, 0, vx > 0 ? -1 : 1)
                        angularSpeed = min(abs(vx) * 0.009 * zoomSensitivityFactor, 4.0)
                        inertiaIsObjectSpace = false
                    }
                    startInertia()
                }
                lastTwoFingerTranslation = .zero
            case .cancelled, .failed:
                lastTwoFingerTranslation = .zero
            default:
                break
            }
        }

        @objc func handleRotation(_ gesture: UIRotationGestureRecognizer) {
            switch gesture.state {
            case .began:
                stopInertia()
                lastRotation = 0
            case .changed:
                let deltaAngle = Float(gesture.rotation - lastRotation)
                lastRotation = gesture.rotation
                guard abs(deltaAngle) > 0.0005 else { return }

                if parent.lockToGPS { parent.lockToGPS = false }

                // UIKit rotation is clockwise positive; screen Z points toward viewer (+Z),
                // so negative angle rotates clockwise on screen.
                let qRoll = simd_quatf(angle: -deltaAngle, axis: SIMD3<Float>(0, 0, 1))
                parent.orientation = simd_normalize(qRoll * parent.orientation)
            case .ended, .cancelled, .failed:
                lastRotation = 0
            default:
                break
            }
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                lastScale = 1.0
            case .changed:
                let factor = gesture.scale / max(lastScale, 0.001)
                lastScale = gesture.scale
                let clamped = min(max(parent.zoom * factor, 1.0), 4.5)
                parent.zoom = clamped
            case .ended, .cancelled, .failed:
                lastScale = 1.0
            default:
                break
            }
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            stopInertia()
            parent.onDoubleTap()
        }

        private func startInertia() {
            stopInertia()
            lastFrameTimestamp = CACurrentMediaTime()
            let link = CADisplayLink(target: self, selector: #selector(stepInertia(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func stopInertia() {
            displayLink?.invalidate()
            displayLink = nil
            angularSpeed = 0
        }

        @objc private func stepInertia(_ link: CADisplayLink) {
            let now = link.timestamp
            let dt = Float(min(max(now - lastFrameTimestamp, 0.001), 0.05))
            lastFrameTimestamp = now

            if parent.lockToGPS {
                stopInertia()
                return
            }

            let stepAngle = angularSpeed * dt
            guard stepAngle > 0.0002 else {
                stopInertia()
                return
            }

            let dq = simd_quatf(angle: stepAngle, axis: angularVelocityAxis)
            if inertiaIsObjectSpace {
                parent.orientation = simd_normalize(parent.orientation * dq)
            } else {
                parent.orientation = simd_normalize(dq * parent.orientation)
            }

            // Exponential damping for smooth coasting
            angularSpeed *= exp(-3.8 * dt)
            if angularSpeed < 0.02 {
                stopInertia()
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Allow 2-finger pan, pinch, and rotation to operate smoothly together
            let multiTouchSet: Set<ObjectIdentifier> = [
                twoFingerPan.map(ObjectIdentifier.init),
                rotation.map(ObjectIdentifier.init),
                pinch.map(ObjectIdentifier.init)
            ].compactMap { $0 }.reduce(into: Set<ObjectIdentifier>()) { $0.insert($1) }

            let idA = ObjectIdentifier(gestureRecognizer)
            let idB = ObjectIdentifier(otherGestureRecognizer)
            return multiTouchSet.contains(idA) && multiTouchSet.contains(idB)
        }
    }
}
