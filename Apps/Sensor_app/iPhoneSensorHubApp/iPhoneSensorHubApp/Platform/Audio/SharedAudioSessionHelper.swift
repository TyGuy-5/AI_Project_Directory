import Foundation
import AVFoundation

/// Shared safe AVAudioSession configuration & deactivation helper.
enum SharedAudioSessionHelper {
    static func configure(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions = []
    ) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: options)
        try session.setActive(true)
    }

    static func configure(for leaseMode: AudioSessionMode, measurement: Bool = true) throws {
        let sessionMode: AVAudioSession.Mode = measurement ? .measurement : .default
        switch leaseMode {
        case .record:
            // Note: AVAudioSession forbids .mixWithOthers with .record (OSStatus -50).
            try configure(category: .record, mode: sessionMode, options: [])
        case .playback:
            try configure(category: .playback, mode: .default, options: [])
        case .playAndRecord:
            try configure(
                category: .playAndRecord,
                mode: sessionMode,
                options: [.defaultToSpeaker, .allowBluetoothHFP]
            )
        }
    }

    static func deactivateIfIdle() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
