import Foundation
#if os(iOS)
import AVFoundation
import CoreLocation
import CoreMotion
import Photos
import Speech
import ARKit
#if NFC_ENABLED
import CoreNFC
#endif
#if HEALTHKIT_ENABLED
import HealthKit
#endif
import NearbyInteraction
#if canImport(RoomPlan)
import RoomPlan
#endif
#if canImport(RealityKit)
import RealityKit
#endif
#endif

/// Permissions requested lazily when the user engages an instrument.
enum Permission: String, CaseIterable, Hashable, Sendable {
    case locationWhenInUse
    case camera
    case microphone
    case motion
    case bluetooth
    case localNetwork
    case photosAdd
    case speechRecognition
    case nfc
    case healthKit
    case nearbyInteraction
    case faceID
}

/// Device hardware / capability requirements evaluated before enabling instruments.
enum DeviceRequirement: String, CaseIterable, Hashable, Sendable {
    case lidar
    case trueDepth
    case nfc
    case uwb
    case healthKit
    case roomPlan
    case objectCapture
    case spatialVideo
    case headphoneMotion
    case torch

    var displayName: String {
        switch self {
        case .lidar:           return "LiDAR Scanner"
        case .trueDepth:       return "TrueDepth Camera"
        case .nfc:             return "NFC Reader"
        case .uwb:             return "Ultra Wideband (U1/U2)"
        case .healthKit:       return "HealthKit"
        case .roomPlan:        return "RoomPlan (LiDAR)"
        case .objectCapture:   return "Object Capture (LiDAR)"
        case .spatialVideo:    return "Spatial Video Camera"
        case .headphoneMotion: return "AirPods Motion"
        case .torch:           return "Rear LED Torch"
        }
    }
}

#if os(iOS)
/// Runtime capability checker and lazy permission requester.
enum PermissionService {
    /// Optional exact check injected by UI layer (ObjectCaptureSession lives in _RealityKit_SwiftUI).
    @MainActor static var objectCaptureSupportProvider: (@MainActor () -> Bool)?
    @MainActor
    static func isRequirementSatisfied(_ requirement: DeviceRequirement) -> Bool {
        switch requirement {
        case .lidar:
            return ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        case .trueDepth:
            return ARFaceTrackingConfiguration.isSupported
        case .nfc:
            #if NFC_ENABLED
            return NFCNDEFReaderSession.readingAvailable
            #else
            return false
            #endif
        case .uwb:
            return NISession.deviceCapabilities.supportsDirectionMeasurement || NISession.deviceCapabilities.supportsPreciseDistanceMeasurement
        case .healthKit:
            #if HEALTHKIT_ENABLED
            return HKHealthStore.isHealthDataAvailable()
            #else
            return false
            #endif
        case .roomPlan:
            return RoomCaptureSession.isSupported
        case .objectCapture:
            return objectCaptureSupportProvider?() ?? ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        case .spatialVideo:
            return AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) != nil
        case .headphoneMotion:
            return CMHeadphoneMotionManager().isDeviceMotionAvailable
        case .torch:
            return AVCaptureDevice.default(for: .video)?.hasTorch ?? false
        }
    }

    @MainActor
    static func unsatisfiedRequirements(for requirements: [DeviceRequirement]) -> [DeviceRequirement] {
        requirements.filter { !isRequirementSatisfied($0) }
    }

    @MainActor
    static func request(_ permission: Permission) async -> Bool {
        switch permission {
        case .camera:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: return true
            case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
            default: return false
            }
        case .microphone:
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return true
            case .undetermined:
                return await withCheckedContinuation { cont in
                    AVAudioApplication.requestRecordPermission { granted in
                        cont.resume(returning: granted)
                    }
                }
            default: return false
            }
        case .photosAdd:
            switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
            case .authorized, .limited: return true
            case .notDetermined:
                let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                return status == .authorized || status == .limited
            default: return false
            }
        case .speechRecognition:
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized: return true
            case .notDetermined:
                return await withCheckedContinuation { cont in
                    SFSpeechRecognizer.requestAuthorization { status in
                        cont.resume(returning: status == .authorized)
                    }
                }
            default: return false
            }
        case .locationWhenInUse, .motion, .bluetooth, .localNetwork, .nfc, .healthKit, .nearbyInteraction, .faceID:
            // Requested lazily by the corresponding framework session/hub on user tap.
            return true
        }
    }
}
#endif
