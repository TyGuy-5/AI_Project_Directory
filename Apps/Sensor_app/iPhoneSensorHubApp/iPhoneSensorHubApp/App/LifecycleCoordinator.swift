import Foundation
import Combine
import SwiftUI

/// Coordinates app lifecycle (`scenePhase` background cleanup) and Master Pause.
/// Safe resume is driven solely by `InstrumentDescriptor.isPassiveSafe` — never hardcoded names.
@MainActor
final class LifecycleCoordinator: ObservableObject {
    @Published var isAllPaused: Bool = false

    private let motion: MotionHub
    private let location: LocationHub
    private let audioHub: AudioEngineHub
    private let registry: InstrumentRegistry
    private let context: SharedSensorContext

    init(
        motion: MotionHub,
        location: LocationHub,
        audioHub: AudioEngineHub,
        registry: InstrumentRegistry,
        context: SharedSensorContext
    ) {
        self.motion = motion
        self.location = location
        self.audioHub = audioHub
        self.registry = registry
        self.context = context
    }

    func toggleMasterPause() {
        isAllPaused.toggle()
        if isAllPaused {
            registry.pauseAll(rememberPassive: true, context: context)
            audioHub.stopAll()
            location.suspendAll()
            motion.stop()
        } else {
            location.resumeSuspended()
            motion.start()
            registry.resumeAll(context: context)
        }
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            registry.pauseForBackground(context: context)
            audioHub.stopAll()
            location.suspendAll()
            motion.stop()
        case .active:
            if !isAllPaused {
                location.resumeSuspended()
                if !motion.isActive { motion.start() }
            }
        default:
            break
        }
    }
}
