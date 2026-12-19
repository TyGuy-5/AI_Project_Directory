import Foundation

/// Audio session modes modeled explicitly so duplex tools (RT60, Sonar, DTMF) and
/// shared-tap monitors (FFT + Anomaly Logger) arbitrate accurately.
enum AudioSessionMode: String, CaseIterable, Hashable, Sendable {
    case record
    case playback
    case playAndRecord
}

/// Exclusive/coordinated hardware resources arbitrated across all instruments.
/// Pure Foundation — no SwiftUI import so Platform stays UI-free and unit-testable.
enum HardwareResource: String, CaseIterable, Hashable, Identifiable, Sendable {
    case camera
    case torch
    case arSession
    case audioRecord
    case audioPlayback
    case audioPlayAndRecord
    case nfc
    case bluetooth
    case heavyCompute

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .camera:             return "CAM"
        case .torch:              return "TORCH"
        case .arSession:          return "AR"
        case .audioRecord:        return "MIC"
        case .audioPlayback:      return "AUDIO"
        case .audioPlayAndRecord: return "DUPLEX"
        case .nfc:                return "NFC"
        case .bluetooth:          return "BLE"
        case .heavyCompute:       return "BENCH"
        }
    }

    var icon: String {
        switch self {
        case .camera:             return "camera.fill"
        case .torch:              return "flashlight.on.fill"
        case .arSession:          return "arkit"
        case .audioRecord:        return "mic.fill"
        case .audioPlayback:      return "speaker.wave.2.fill"
        case .audioPlayAndRecord: return "waveform.badge.mic"
        case .nfc:                return "wave.3.right.circle.fill"
        case .bluetooth:          return "dot.radiowaves.left.and.right"
        case .heavyCompute:       return "cpu.fill"
        }
    }

    var isAudio: Bool {
        switch self {
        case .audioRecord, .audioPlayback, .audioPlayAndRecord:
            return true
        default:
            return false
        }
    }

    var audioMode: AudioSessionMode? {
        switch self {
        case .audioRecord:        return .record
        case .audioPlayback:      return .playback
        case .audioPlayAndRecord: return .playAndRecord
        default:                  return nil
        }
    }

    /// Resources that cannot safely run concurrently on iOS hardware.
    var conflictingResources: Set<HardwareResource> {
        switch self {
        case .camera, .torch, .arSession:
            return [.camera, .torch, .arSession]
        case .audioRecord:
            return [.audioRecord, .audioPlayback, .audioPlayAndRecord]
        case .audioPlayback:
            return [.audioRecord, .audioPlayback, .audioPlayAndRecord]
        case .audioPlayAndRecord:
            return [.audioRecord, .audioPlayback, .audioPlayAndRecord]
        case .nfc:
            return [.nfc]
        case .bluetooth:
            return [.bluetooth]
        case .heavyCompute:
            return [.heavyCompute]
        }
    }
}

struct HardwareLease: Identifiable, Equatable, Sendable {
    let ownerID: String
    let label: String
    let resources: Set<HardwareResource>
    let isSharedAudioTap: Bool

    init(ownerID: String, label: String, resources: Set<HardwareResource>, isSharedAudioTap: Bool = false) {
        self.ownerID = ownerID
        self.label = label
        self.resources = resources
        self.isSharedAudioTap = isSharedAudioTap
    }

    var id: String { ownerID }

    var badgeText: String {
        let sorted = HardwareResource.allCases.filter { resources.contains($0) }.map(\.shortLabel)
        return sorted.joined(separator: "+")
    }

    var primaryResource: HardwareResource {
        HardwareResource.allCases.first(where: { resources.contains($0) }) ?? .camera
    }

    var hasAudio: Bool {
        resources.contains(where: \.isAudio)
    }

    /// Returns true if this lease conflicts with a proposed lease from a different owner.
    func conflicts(with other: HardwareLease) -> Bool {
        guard ownerID != other.ownerID else { return false }
        // Multiple shared AudioEngineHub input-tap consumers (e.g., Acoustic FFT + passive Anomaly Logger)
        // can coexist safely under a single .audioRecord session.
        if isSharedAudioTap && other.isSharedAudioTap &&
            resources == [.audioRecord] && other.resources == [.audioRecord] {
            return false
        }
        var conflictSet = Set<HardwareResource>()
        for r in other.resources {
            conflictSet.formUnion(r.conflictingResources)
        }
        return !resources.isDisjoint(with: conflictSet)
    }
}
