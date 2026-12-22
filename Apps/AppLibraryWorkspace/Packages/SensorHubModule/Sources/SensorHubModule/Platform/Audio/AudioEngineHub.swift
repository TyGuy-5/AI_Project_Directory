import Foundation
import Combine
import AVFoundation

/// Shared AVAudioEngine input-tap hub allowing concurrent passive consumers
/// (e.g., Acoustic FFT and Anomaly Logger SPL watcher) to fan out from a single mic tap.
@MainActor
final class AudioEngineHub: ObservableObject {
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var activeTapOwnerIDs: Set<String> = []
    @Published private(set) var inputFormatSampleRate: Double = 0
    @Published private(set) var inputPortName: String = "Built-In Mic"
    @Published private(set) var outputPortName: String = "iPhone Speaker"
    @Published private(set) var outputVolumePct: Int = 0

    typealias TapHandler = @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void

    private var engine: AVAudioEngine?
    private let registry = AudioTapRegistry<(AVAudioPCMBuffer, AVAudioTime)>()
    private var revokeHandlers: [String: @MainActor () -> Void] = [:]
    private var configChangeObserver: NSObjectProtocol?
    private var tapInstalled: Bool = false
    private weak var sharedContext: SharedSensorContext?

    deinit {
        if let obs = configChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func bindContext(_ context: SharedSensorContext) {
        self.sharedContext = context
    }

    func refreshRoute() {
        let session = AVAudioSession.sharedInstance()
        inputPortName = session.currentRoute.inputs.first?.portName ?? "Built-In Mic"
        outputPortName = session.currentRoute.outputs.first?.portName ?? "iPhone Speaker"
        if session.sampleRate > 0 {
            inputFormatSampleRate = session.sampleRate
        }
        outputVolumePct = Int((session.outputVolume * 100.0).rounded())
    }

    func addInputTap(
        ownerID: String,
        label: String,
        bufferSize: AVAudioFrameCount = 4096,
        handler: @escaping TapHandler,
        onRevoke: @escaping @MainActor () -> Void
    ) throws {
        sharedContext?.acquireResources(
            [.audioRecord],
            ownerID: ownerID,
            label: label,
            isSharedAudioTap: true,
            onRevoke: onRevoke
        )
        registry.insert(ownerID: ownerID, handler: handler)
        revokeHandlers[ownerID] = onRevoke
        activeTapOwnerIDs = registry.ownerIDs

        if !isRunning || !(engine?.isRunning ?? false) {
            do {
                try startEngine(bufferSize: bufferSize)
            } catch {
                registry.remove(ownerID: ownerID)
                revokeHandlers.removeValue(forKey: ownerID)
                activeTapOwnerIDs = registry.ownerIDs
                sharedContext?.releaseResources(ownerID: ownerID)
                throw error
            }
        } else {
            refreshRoute()
        }
    }

    func removeInputTap(ownerID: String) {
        let becameEmpty = registry.remove(ownerID: ownerID)
        revokeHandlers.removeValue(forKey: ownerID)
        activeTapOwnerIDs = registry.ownerIDs
        sharedContext?.releaseResources(ownerID: ownerID)
        if becameEmpty {
            teardownEngine()
        }
    }

    func stopAll() {
        let owners = registry.ownerIDs
        let handlers = Array(revokeHandlers.values)
        registry.removeAll()
        revokeHandlers.removeAll()
        activeTapOwnerIDs = []
        teardownEngine()
        for owner in owners {
            sharedContext?.releaseResources(ownerID: owner)
        }
        for handler in handlers {
            handler()
        }
    }

    private func startEngine(bufferSize: AVAudioFrameCount) throws {
        teardownEngine()
        try SharedAudioSessionHelper.configure(for: .record, measurement: true)
        refreshRoute()

        let eng = AVAudioEngine()
        let inputNode = eng.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(
                domain: "com.sensorhub.audiohub",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Audio input format unavailable"]
            )
        }
        inputFormatSampleRate = format.sampleRate

        let reg = registry
        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: format) { buffer, time in
            reg.broadcast((buffer, time))
        }
        tapInstalled = true

        let engID = ObjectIdentifier(eng)
        configChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: eng,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.engine.map(ObjectIdentifier.init) == engID else { return }
                self.stopAll()
            }
        }

        eng.prepare()
        try eng.start()
        engine = eng
        isRunning = true
    }

    private func teardownEngine() {
        if let obs = configChangeObserver {
            NotificationCenter.default.removeObserver(obs)
            configChangeObserver = nil
        }
        if let eng = engine {
            if tapInstalled {
                eng.inputNode.removeTap(onBus: 0)
                tapInstalled = false
            }
            eng.stop()
        }
        engine = nil
        isRunning = false
    }
}
