import SwiftUI
import RealityKit
import VisionKit

// MARK: - 1. On-Device 3D Object Capture Scanner (LiDAR)

struct ObjectCaptureScannerView: View {
    var onModelCaptured: (String, ModelDimensions?) -> Void
    @Environment(\.dismiss) private var dismiss

    #if !targetEnvironment(simulator)
    @State private var session: ObjectCaptureSession?
    #endif

    @State private var imagesFolderURL: URL?
    @State private var isReconstructing = false
    @State private var reconstructionProgress: Double = 0
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                #if !targetEnvironment(simulator)
                if ObjectCaptureSession.isSupported, PhotogrammetrySession.isSupported {
                    if isReconstructing {
                        reconstructingOverlay
                    } else if let session {
                        ObjectCaptureView(session: session)
                            .ignoresSafeArea()
                            .overlay(alignment: .bottom) {
                                captureControls(session: session)
                            }
                    } else {
                        ProgressView("Starting LiDAR Scanner...")
                            .task { startNewSession() }
                    }
                } else {
                    unsupportedDeviceView
                }
                #else
                unsupportedDeviceView
                #endif
            }
            .navigationTitle("3D Object Scanner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        #if !targetEnvironment(simulator)
                        session?.cancel()
                        #endif
                        dismiss()
                    }
                }
            }
            .alert("Scan Error", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var unsupportedDeviceView: some View {
        ContentUnavailableView(
            "LiDAR Scanner Required",
            systemImage: "camera.metering.unknown",
            description: Text("On-device 3D scanning requires an iPhone/iPad Pro with LiDAR. You can still import .usdz, .obj, or .reality scans made in other apps from the Files importer.")
        )
    }

    private var reconstructingOverlay: some View {
        VStack(spacing: 16) {
            ProgressView(value: reconstructionProgress)
                .progressViewStyle(.linear)
                .frame(maxWidth: 260)
            Text("Building 3D Model (\(Int(reconstructionProgress * 100))%)...")
                .font(.headline)
            Text("Converting captured frames into a true-to-scale .usdz file.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }

    #if !targetEnvironment(simulator)
    @ViewBuilder
    private func captureControls(session: ObjectCaptureSession) -> some View {
        VStack(spacing: 12) {
            switch session.state {
            case .ready:
                Button("Detect Tool") {
                    _ = session.startDetecting()
                }
                .buttonStyle(.borderedProminent)
            case .detecting:
                Button("Start 3D Capture") {
                    session.startCapturing()
                }
                .buttonStyle(.borderedProminent)
            case .capturing:
                Button("Finish & Build 3D Model") {
                    session.finish()
                    Task { await runPhotogrammetry() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            case .completed:
                Button("Build 3D Model") {
                    Task { await runPhotogrammetry() }
                }
                .buttonStyle(.borderedProminent)
            default:
                EmptyView()
            }
        }
        .padding(.bottom, 32)
    }

    private func startNewSession() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Scan_\(UUID().uuidString)", isDirectory: true)
        let imagesDir = tempDir.appendingPathComponent("Images", isDirectory: true)
        let checkpointsDir = tempDir.appendingPathComponent("Checkpoints", isDirectory: true)

        try? FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: checkpointsDir, withIntermediateDirectories: true)
        self.imagesFolderURL = imagesDir

        let captureSession = ObjectCaptureSession()
        var config = ObjectCaptureSession.Configuration()
        config.checkpointDirectory = checkpointsDir
        captureSession.start(imagesDirectory: imagesDir, configuration: config)
        self.session = captureSession
    }

    private func runPhotogrammetry() async {
        guard let imagesFolderURL else { return }
        isReconstructing = true

        let outputFilename = "\(UUID().uuidString).usdz"
        let outputURL = VaultFileManager.shared.url(for: outputFilename, in: .models)

        do {
            let photogrammetry = try PhotogrammetrySession(input: imagesFolderURL)
            try photogrammetry.process(requests: [.modelFile(url: outputURL, detail: .reduced)])

            for try await output in photogrammetry.outputs {
                switch output {
                case .requestProgress(_, let fraction):
                    await MainActor.run { reconstructionProgress = fraction }
                case .requestComplete(_, _):
                    let dims = await VaultFileManager.shared.extractDimensions(from: outputURL)
                    await MainActor.run {
                        isReconstructing = false
                        onModelCaptured(outputFilename, dims)
                        dismiss()
                    }
                case .requestError(_, let err):
                    throw err
                default:
                    break
                }
            }
        } catch {
            await MainActor.run {
                isReconstructing = false
                errorMessage = error.localizedDescription
            }
        }
    }
    #endif
}

// MARK: - 2. QR / Barcode Scanner (VisionKit)

struct QRCodeScannerView: UIViewControllerRepresentable {
    var onScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let parent: QRCodeScannerView
        private var didEmit = false

        init(parent: QRCodeScannerView) {
            self.parent = parent
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !didEmit, let first = addedItems.first else { return }
            if case .barcode(let barcode) = first, let payload = barcode.payloadStringValue {
                didEmit = true
                dataScanner.stopScanning()
                parent.onScanned(payload)
                parent.dismiss()
            }
        }
    }
}
