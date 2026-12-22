import Foundation
import SwiftUI

@MainActor
final class TapticInstrument: InstrumentPlugin {
    let taptic: TapticResonanceManager
    let motion: MotionHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.tapticLab",
        title: "Taptic Resonance Lab",
        subtitle: "Continuous drive, sweeps & BPM metronome",
        symbol: "iphone.radiowaves.left.and.right",
        accentHex: 0xBD610A,
        category: .motionBody,
        tags: [.hardware, .field],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Drives the linear resonant Taptic Engine via CoreHaptics with transient pulses, continuous modulation, resonance sweeps with closed-loop accel peak detection, and BPM metronome.",
        hardwareSource: "CoreHaptics Dynamic Engine | MotionHub Accelerometer Feedback",
        usageTips: "Place the phone flat on a desk and run a Resonance Sweep to measure structural peak vibration."
    )

    init(taptic: TapticResonanceManager, motion: MotionHub) {
        self.taptic = taptic
        self.motion = motion
    }
    var isRunning: Bool { taptic.isContinuousActive || taptic.isMetronomeActive || taptic.isSweeping }
    func pause() { taptic.stopAll() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(TapticView(taptic: taptic, motion: motion, compact: compact))
    }
}
