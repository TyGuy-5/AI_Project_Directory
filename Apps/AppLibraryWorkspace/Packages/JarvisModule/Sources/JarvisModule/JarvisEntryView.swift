import SwiftUI
import AVFoundation
import UIKit

public struct JarvisEntryView: View {
    @State private var engine = JarvisEngine()
    private let physicalSensorBridge: PhysicalSensorBridge?

    public init(physicalSensorBridge: PhysicalSensorBridge? = nil) {
        self.physicalSensorBridge = physicalSensorBridge
    }

    public var body: some View {
        ContentView(engine: engine)
            .preferredColorScheme(.dark)
            .onAppear {
                engine.physicalSensorBridge = physicalSensorBridge
            }
            .onDisappear {
                physicalSensorBridge?.stopAll()
                // Stop active audio/speech/vision/sensor pipelines so returning
                // to the App Library leaves hardware free for Sensor Hub.
                engine.handsFreeEnabled = false
                engine.voiceService.stopSpeaking()
                engine.voiceService.stopListening()
                engine.audioService.stop()
                engine.visionManager.stop()
                engine.sensorSuite.registry.pauseAll()
                engine.sensorSuite.sharedContext.pauseConflictingAudio()
                engine.sensorSuite.sharedContext.pauseConflictingCameras()
                engine.sensorSuite.sharedContext.pauseConflictingTorch()
                engine.sensorSuite.motion.stop()
                engine.sensorSuite.location.stop()
                engine.sensorSuite.atomicTime.stop()
                engine.sensorSuite.power.stop()
                engine.sensorSuite.sysRadio.stop()
                engine.sensorSuite.optical.setMode(.off)
                engine.sensorSuite.audio.stop()
                engine.sensorSuite.flashlight.stopAll()
                engine.sensorSuite.taptic.stopContinuousDrive()
                engine.sensorSuite.taptic.stopMetronome()
                engine.sensorSuite.radioScanner.stopPlayback()
                UIApplication.shared.isIdleTimerDisabled = false
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
    }
}
