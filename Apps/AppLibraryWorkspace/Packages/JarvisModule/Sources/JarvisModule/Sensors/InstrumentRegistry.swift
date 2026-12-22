import Foundation
import Combine

/// Central registry for all drop-in instrument plugins.
/// To add a new feature:
/// 1. Drop its .swift file into Instruments/.
/// 2. Append one instance to `plugins` below.
@MainActor
final class InstrumentRegistry: ObservableObject {
    let plugins: [any InstrumentPlugin] = [
        // RF, Wireless & Spatial Connectivity (5)
        UWBRadarPlugin(),
        BLEGATTExplorerPlugin(),
        BLEBeaconSimulatorPlugin(),
        NetworkDiagnosticsPlugin(),
        MDNSInspectorPlugin(),

        // Optics, Computer Vision & Computational Imaging (9)
        LiDARMeshScannerPlugin(),
        ARCaliperPlugin(),
        VideoScopesPlugin(),
        ProRAWInspectorPlugin(),
        OpticalColorimeterPlugin(),
        PPGHeartRatePlugin(),
        StrobeTachometerPlugin(),
        VisionOCRBarcodePlugin(),
        MacroFocusStackPlugin(),

        // Acoustics & DSP Signal Processing (6)
        WaterfallSpectrogramPlugin(),
        SignalGeneratorPlugin(),
        RoomRT60Plugin(),
        UltrasonicSonarPlugin(),
        DTMFModemPlugin(),
        SpatialMicMatrixPlugin(),

        // Motion, Physics & Field Navigation (7)
        VibrationFFTPlugin(),
        VehicleGGTimerPlugin(),
        VariometerQNHPlugin(),
        MagneticAnomalyPlugin(),
        IndoorPDRPlugin(),
        GPXTrackCompassPlugin(),
        PhysicsLabPlugin(),

        // Silicon, External I/O & System Integrations (7)
        MetalNeuralBenchPlugin(),
        USBExternalIOPlugin(),
        LiveActivitiesPlugin(),
        ActionButtonIntentsPlugin(),
        MultipeerArrayPlugin(),
        TelemetryStreamerPlugin(),
        AnomalyLoggerPlugin()
    ]

    func plugin(for id: String) -> (any InstrumentPlugin)? {
        plugins.first(where: { $0.id == id })
    }

    func pauseAll() {
        plugins.forEach { $0.pause() }
    }

    func resumeAll() {
        plugins.forEach { $0.resume() }
    }
}
