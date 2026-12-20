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
    private let recorder: TelemetryRecorderManager
    private let logLibrary: LocalLogLibraryManager
    private let registry: InstrumentRegistry
    private let context: SharedSensorContext

    private var hasEnteredBackground: Bool = false

    init(
        motion: MotionHub,
        location: LocationHub,
        audioHub: AudioEngineHub,
        recorder: TelemetryRecorderManager,
        logLibrary: LocalLogLibraryManager,
        registry: InstrumentRegistry,
        context: SharedSensorContext
    ) {
        self.motion = motion
        self.location = location
        self.audioHub = audioHub
        self.recorder = recorder
        self.logLibrary = logLibrary
        self.registry = registry
        self.context = context
    }

    private func stopRecorderIfNeeded() {
        if recorder.isRecording {
            recorder.stopRecording()
            logLibrary.refreshFiles()
        }
    }

    func toggleMasterPause() {
        isAllPaused.toggle()
        if isAllPaused {
            stopRecorderIfNeeded()
            registry.pauseAll(rememberPassive: true, context: context)
            audioHub.stopAll()
            location.suspendAll()
            motion.stop()
        } else {
            location.resumeSuspended()
            registry.resumeAll(context: context)
        }
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            hasEnteredBackground = true
            stopRecorderIfNeeded()
            registry.pauseForBackground(rememberPassive: !isAllPaused, context: context)
            audioHub.stopAll()
            location.suspendAll()
            motion.stop()
        case .active:
            guard hasEnteredBackground else { return }
            hasEnteredBackground = false
            if !isAllPaused {
                location.resumeSuspended()
                registry.resumeAll(context: context)
            }
        default:
            break
        }
    }
}
