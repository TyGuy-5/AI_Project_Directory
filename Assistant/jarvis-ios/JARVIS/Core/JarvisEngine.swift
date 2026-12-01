import Foundation
import Observation
import UIKit

/// Central @Observable orchestrator for J.A.R.V.I.S. iOS (Mark I Mobile).
/// Connects SwiftUI HUD, Tools, OfflineBrain, Voice/Speech, Vision Sensors, and Persistent Storage.
@MainActor
@Observable
final class JarvisEngine {
    let workspaceRoot: URL
    let contextStore: ContextStore
    let memoryStore: MemoryStore
    let tools: ToolRegistry
    let dispatcher: DirectiveDispatcher
    let brain: OfflineBrain

    let voiceService: VoiceService
    let audioService: AudioFXService
    let visionManager: TacticalVisionManager
    let sensorSuite: SensorSuiteCoordinator

    var messages: [ChatMessage] = []
    var activeTimers: [ActiveTimerItem] = []
    var reactorState: ReactorState = .standby
    var voiceOutputEnabled: Bool = true
    var handsFreeEnabled: Bool = false
    var isAuthenticatedOperator: Bool = false

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.workspaceRoot = docs.appendingPathComponent("JARVIS", isDirectory: true)
        try? FileManager.default.createDirectory(at: workspaceRoot, withIntermediateDirectories: true)

        self.contextStore = ContextStore(workspaceRoot: workspaceRoot)
        self.memoryStore = MemoryStore(workspaceRoot: workspaceRoot)
        self.tools = ToolRegistry()
        self.dispatcher = DirectiveDispatcher(registry: tools)
        self.brain = OfflineBrain(contextStore: contextStore, memoryStore: memoryStore)

        self.voiceService = VoiceService()
        self.audioService = AudioFXService()
        self.visionManager = TacticalVisionManager()
        self.sensorSuite = SensorSuiteCoordinator()

        registerTools()
        wireVoiceCallbacks()

        let saved = memoryStore.loadChatHistory()
        if saved.isEmpty {
            let greeting = brain.generateGreeting()
            messages = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "MARK I BOOT")]
        } else {
            messages = saved
        }
    }

    func startup() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        audioService.playEffect(.boot)
        triggerHaptic(.medium)
        if voiceOutputEnabled, let first = messages.first, messages.count == 1 {
            voiceService.speak(first.content)
        }
    }

    private func wireVoiceCallbacks() {
        voiceService.onFinalUtterance = { [weak self] utterance in
            guard let self else { return }
            Task { @MainActor in
                await self.submitInput(utterance)
            }
        }
        voiceService.onSpeakingChanged = { [weak self] speaking in
            guard let self else { return }
            if speaking {
                self.reactorState = .speaking
            } else if self.handsFreeEnabled {
                self.reactorState = .listening
            } else {
                self.reactorState = .standby
            }
        }
    }

    private func registerTools() {
        tools.register(TimeTool())
        tools.register(SystemInfoTool())
        tools.register(DiagnosticsTool(engine: self))
        tools.register(DailyBriefingTool(engine: self))
        tools.register(CalculatorTool())
        tools.register(ContextTool(contextStore: contextStore))
        tools.register(ClipboardTool())
        tools.register(TimerTool(engine: self))
        tools.register(MotionTool())
        tools.register(FaceIDTool(engine: self))
        tools.register(VisionObjectsTool(visionManager: visionManager, mode: .objects))
        tools.register(VisionObjectsTool(visionManager: visionManager, mode: .ocr))
        tools.register(WriteFileTool(workspaceRoot: workspaceRoot))
        tools.register(ReadFileTool(workspaceRoot: workspaceRoot))
        tools.register(ListDirTool(workspaceRoot: workspaceRoot))
        tools.register(MoveFileTool(workspaceRoot: workspaceRoot))
        tools.register(MakeDirTool(workspaceRoot: workspaceRoot))
        tools.register(CodeDebugTool(workspaceRoot: workspaceRoot))
        tools.register(AddNoteTool(memoryStore: memoryStore))
        tools.register(ListNotesTool(memoryStore: memoryStore))
        tools.register(DeleteNoteTool(memoryStore: memoryStore))
        tools.register(RememberTool(memoryStore: memoryStore))
        tools.register(RecallTool(memoryStore: memoryStore))

        // Full Sensor Hub Suite (18 Hardware, Optical, RF & Telemetry Instruments)
        tools.register(AtomicTimeTool(suite: sensorSuite))
        tools.register(PowerTelemetryTool(suite: sensorSuite))
        tools.register(ThermalWeatherTool(suite: sensorSuite))
        tools.register(GNSSTool(suite: sensorSuite))
        tools.register(SatelliteRadarTool(suite: sensorSuite))
        tools.register(SpiritLevelTool(suite: sensorSuite))
        tools.register(BarometerEMFTool(suite: sensorSuite))
        tools.register(AirPodsIMUTool(suite: sensorSuite))
        tools.register(AcousticTool(suite: sensorSuite))
        tools.register(TapticTool(suite: sensorSuite))
        tools.register(NetworkSpeedTool(suite: sensorSuite))
        tools.register(BLEScannerTool(suite: sensorSuite))
        tools.register(LANRadarTool(suite: sensorSuite))
        tools.register(LocalRadioTool(suite: sensorSuite))
        tools.register(TorchMorseTool(suite: sensorSuite))
        tools.register(LiDARTool(suite: sensorSuite))
        tools.register(NFCTool(suite: sensorSuite))
        tools.register(TelemetrySnapshotTool(suite: sensorSuite))
        tools.register(SensorsOverviewTool(suite: sensorSuite))

        // Vorssaint Utility Suite (iOS-Compatible Tools)
        tools.register(VorssaintClipHistoryTool(workspaceRoot: workspaceRoot))
        tools.register(VorssaintSnippetTool(workspaceRoot: workspaceRoot))
        tools.register(VorssaintCleanURLTool())
        tools.register(VorssaintShelfTool(workspaceRoot: workspaceRoot))
        tools.register(VorssaintScratchpadTool(workspaceRoot: workspaceRoot))
        tools.register(VorssaintUnitConvertTool())
        tools.register(VorssaintColorTool())
        tools.register(VorssaintKeepAwakeTool())
        tools.register(VorssaintAlertsTool(suite: sensorSuite))
        tools.register(VorssaintOverviewTool())
    }

    // MARK: - Input Handling

    func submitInput(_ rawInput: String) async {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        triggerHaptic(.light)
        messages.append(ChatMessage(role: .user, content: trimmed))
        reactorState = .analyzing

        if trimmed.hasPrefix("/") {
            let reply = await handleSlashCommand(trimmed)
            messages.append(ChatMessage(role: .command, content: reply, subsystemTag: "DIRECTIVE"))
            memoryStore.saveChatHistory(messages)
            reactorState = handsFreeEnabled ? .listening : .standby
            if voiceOutputEnabled {
                voiceService.speak(reply)
            }
            return
        }

        let dispatched = await dispatcher.analyzeAndDispatch(trimmed)
        let responseText = brain.synthesizeResponse(
            userInput: trimmed,
            dispatched: dispatched,
            history: messages
        )
        let tag = dispatched.isEmpty ? "OFFLINE NEURAL" : dispatched.map { $0.toolName.uppercased() }.joined(separator: " + ")

        messages.append(ChatMessage(role: .assistant, content: responseText, subsystemTag: tag))
        memoryStore.saveChatHistory(messages)
        reactorState = handsFreeEnabled ? .listening : .standby

        if voiceOutputEnabled {
            voiceService.speak(responseText)
        }
    }

    private func handleSlashCommand(_ raw: String) async -> String {
        let withoutSlash = String(raw.dropFirst()).trimmingCharacters(in: .whitespaces)
        let parts = withoutSlash.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let cmdSub = parts.first else {
            return tools.helpText()
        }
        let cmd = String(cmdSub).lowercased()
        let args = parts.count > 1 ? String(parts[1]) : ""

        switch cmd {
        case "help":
            return tools.helpText()
        case "clear":
            let greeting = "Conversation buffer cleared, \(contextStore.userTitle). Offline memory remains intact."
            messages = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "RESET")]
            memoryStore.saveChatHistory(messages)
            return greeting
        case "voice":
            if args.lowercased() == "off" {
                voiceOutputEnabled = false
                voiceService.stopSpeaking()
                return "Vocal synthesis offline, \(contextStore.userTitle)."
            } else {
                voiceOutputEnabled = true
                audioService.playEffect(.notify)
                return "Vocal synthesis online, \(contextStore.userTitle)."
            }
        default:
            if let tool = tools.get(cmd) {
                let res = await tool.execute(args: args)
                return res.success ? res.output : "⚠ \(res.error ?? res.output)"
            }
            return "I'm afraid I don't recognize directive `/\(cmd)`, \(contextStore.userTitle). Use `/help` for the subsystem catalog."
        }
    }

    func clearConversation() {
        triggerHaptic(.medium)
        let greeting = "Conversation buffer cleared, \(contextStore.userTitle). Offline memory remains intact."
        messages = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "RESET")]
        memoryStore.saveChatHistory(messages)
    }

    func toggleHandsFree() {
        handsFreeEnabled.toggle()
        triggerHaptic(.medium)
        if handsFreeEnabled {
            audioService.playEffect(.notify)
            reactorState = .listening
            voiceService.startListening(continuous: true)
        } else {
            voiceService.stopListening()
            reactorState = .standby
        }
    }

    func toggleVoiceOutput() {
        voiceOutputEnabled.toggle()
        if !voiceOutputEnabled {
            voiceService.stopSpeaking()
        } else {
            audioService.playEffect(.pulse)
        }
    }

    func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }
}
