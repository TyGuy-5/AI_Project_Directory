import SwiftUI

public struct JarvisEntryView: View {
    @State private var engine = JarvisEngine()

    public init() {}

    public var body: some View {
        ContentView(engine: engine)
            .preferredColorScheme(.dark)
            .onDisappear {
                // Stop active audio/speech/vision/sensor pipelines so returning
                // to the App Library leaves hardware free for Sensor Hub.
                engine.handsFreeEnabled = false
                engine.voiceService.stopSpeaking()
                engine.voiceService.stopListening()
                engine.visionManager.stop()
                engine.sensorSuite.registry.pauseAll()
                engine.sensorSuite.sharedContext.pauseConflictingAudio()
                engine.sensorSuite.sharedContext.pauseConflictingCameras()
                engine.sensorSuite.sharedContext.pauseConflictingTorch()
                engine.sensorSuite.motion.stop()
                engine.sensorSuite.audio.stop()
                engine.sensorSuite.flashlight.stopAll()
            }
    }
}
