import Foundation
import Observation
#if canImport(MLXLLM) && canImport(MLXLMCommon)
import MLXLLM
import MLXLMCommon
#endif

/// Supported 4-bit quantized Apple Silicon (MLX) models for on-device iPhone 15 Pro inference.
enum LocalLLMModelOption: String, CaseIterable, Identifiable, Codable {
    case llama32_1B = "mlx-community/Llama-3.2-1B-Instruct-4bit"
    case qwen25_1_5B = "mlx-community/Qwen2.5-1.5B-Instruct-4bit"
    case llama32_3B = "mlx-community/Llama-3.2-3B-Instruct-4bit"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .llama32_1B: return "Llama 3.2 1B (4-bit • ~0.7 GB)"
        case .qwen25_1_5B: return "Qwen 2.5 1.5B (4-bit • ~1.0 GB)"
        case .llama32_3B: return "Llama 3.2 3B (4-bit • ~1.9 GB)"
        }
    }
}

enum LocalLLMStatus: Equatable {
    case unloaded
    case loading(progress: Double)
    case ready
    case failed(String)

    var label: String {
        switch self {
        case .unloaded: return "STANDBY"
        case .loading(let p): return "LOADING \(Int(p * 100))%"
        case .ready: return "ONLINE (ON-DEVICE)"
        case .failed: return "ERROR"
        }
    }
}

/// Manages 100% on-device generative LLM inference via Apple MLX (`mlx-swift-lm`).
/// Once a quantized model is cached locally, all inference runs offline on the A17 Pro Metal GPU.
@MainActor
@Observable
final class LocalLLMService {
    var selectedModel: LocalLLMModelOption = .llama32_1B
    var status: LocalLLMStatus = .unloaded
    var isGenerating: Bool = false

    var isReady: Bool {
        if case .ready = status { return true }
        return false
    }

    #if canImport(MLXLLM) && canImport(MLXLMCommon)
    private var modelContainer: ModelContainer?
    private var chatSession: ChatSession?
    #endif

    private let modelKey = "jarvis.localLLM.selectedModel"
    private let autoLoadKey = "jarvis.localLLM.autoLoad"

    var autoLoadEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: autoLoadKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoLoadKey) }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: modelKey),
           let option = LocalLLMModelOption(rawValue: saved) {
            self.selectedModel = option
        }
    }

    func selectModel(_ option: LocalLLMModelOption) {
        guard option != selectedModel else { return }
        selectedModel = option
        UserDefaults.standard.set(option.rawValue, forKey: modelKey)
        unloadModel()
    }

    func loadModel(systemInstructions: String) async {
        if case .loading = status { return }
        status = .loading(progress: 0.0)

        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        do {
            let configuration = ModelConfiguration(id: selectedModel.rawValue)
            let container = try await LLMModelFactory.shared.loadContainer(
                configuration: configuration,
                progressHandler: { [weak self] progress in
                    Task { @MainActor in
                        self?.status = .loading(progress: progress.fractionCompleted)
                    }
                }
            )
            self.modelContainer = container
            self.chatSession = ChatSession(container, instructions: systemInstructions)
            self.status = .ready
            self.autoLoadEnabled = true
        } catch {
            self.status = .failed(error.localizedDescription)
        }
        #else
        self.status = .failed("MLXLLM Swift package not linked in this build.")
        #endif
    }

    func unloadModel() {
        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        chatSession = nil
        modelContainer = nil
        #endif
        autoLoadEnabled = false
        status = .unloaded
    }

    func resetSession(systemInstructions: String) {
        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        if let container = modelContainer {
            chatSession = ChatSession(container, instructions: systemInstructions)
        }
        #endif
    }

    func generateReply(prompt: String) async throws -> String {
        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        guard let session = chatSession else {
            throw NSError(domain: "LocalLLMService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Local model not loaded."])
        }
        isGenerating = true
        defer { isGenerating = false }
        let reply = try await session.respond(to: prompt)
        return reply.trimmingCharacters(in: .whitespacesAndNewlines)
        #else
        throw NSError(domain: "LocalLLMService", code: 2, userInfo: [NSLocalizedDescriptionKey: "MLXLLM not available."])
        #endif
    }
}
