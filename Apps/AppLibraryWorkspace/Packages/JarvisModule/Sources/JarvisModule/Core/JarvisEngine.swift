import Foundation
import Observation
import UIKit
import UserNotifications

/// Central @Observable orchestrator for J.A.R.V.I.S. iOS (Mark I Mobile).
/// Connects SwiftUI HUD, Tools, OfflineBrain, Voice/Speech, Vision Sensors, and Persistent Storage.
@MainActor
@Observable
final class JarvisEngine {
    let workspaceRoot: URL
    let contextStore: ContextStore
    let memoryStore: MemoryStore
    let safetyGuard: SafetyGuard
    let companionLink: CompanionLinkService
    let routineScheduler: RoutineScheduler
    let skillCatalog: SkillCatalog
    let tools: ToolRegistry
    let dispatcher: DirectiveDispatcher
    let brain: OfflineBrain
    let localLLM: LocalLLMService

    let voiceService: VoiceService
    let audioService: AudioFXService
    let visionManager: TacticalVisionManager
    let sensorSuite: SensorSuiteCoordinator
    var physicalSensorBridge: PhysicalSensorBridge?
    var timerTasks: [UUID: Task<Void, Never>] = [:]

    var messages: [ChatMessage] = []
    var activeTimers: [ActiveTimerItem] = []
    var activeThreadID: UUID
    var activeProjectID: UUID?
    var reactorState: ReactorState = .standby
    var voiceOutputEnabled: Bool = true
    var handsFreeEnabled: Bool = false
    var isAuthenticatedOperator: Bool = false

    private let activeThreadKey = "jarvis.activeThreadID"
    private let activeProjectKey = "jarvis.activeProjectID"

    var activeProject: JarvisProject? {
        guard let pid = activeProjectID else { return nil }
        return memoryStore.projects.first(where: { $0.id == pid })
    }

    var activeThread: ChatThread? {
        memoryStore.threads.first(where: { $0.id == activeThreadID })
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.workspaceRoot = docs.appendingPathComponent("JARVIS", isDirectory: true)
        try? FileManager.default.createDirectory(at: workspaceRoot, withIntermediateDirectories: true)

        self.contextStore = ContextStore(workspaceRoot: workspaceRoot)
        self.memoryStore = MemoryStore(workspaceRoot: workspaceRoot)
        self.safetyGuard = SafetyGuard(workspaceRoot: workspaceRoot)
        self.companionLink = CompanionLinkService(safetyGuard: safetyGuard)
        self.skillCatalog = SkillCatalog(workspaceRoot: workspaceRoot)
        self.routineScheduler = RoutineScheduler(workspaceRoot: workspaceRoot)
        self.tools = ToolRegistry()
        self.dispatcher = DirectiveDispatcher(registry: tools)
        self.brain = OfflineBrain(contextStore: contextStore, memoryStore: memoryStore, skillCatalog: skillCatalog)
        self.localLLM = LocalLLMService()

        self.voiceService = VoiceService()
        self.audioService = AudioFXService()
        self.visionManager = TacticalVisionManager()
        self.sensorSuite = SensorSuiteCoordinator()

        if let savedProjStr = UserDefaults.standard.string(forKey: activeProjectKey),
           let savedProjID = UUID(uuidString: savedProjStr),
           memoryStore.projects.contains(where: { $0.id == savedProjID }) {
            self.activeProjectID = savedProjID
        } else {
            self.activeProjectID = nil
        }

        if let savedThreadStr = UserDefaults.standard.string(forKey: activeThreadKey),
           let savedThreadID = UUID(uuidString: savedThreadStr),
           let existing = memoryStore.threads.first(where: { $0.id == savedThreadID }) {
            self.activeThreadID = existing.id
            self.activeProjectID = existing.projectID
            self.messages = existing.messages
        } else if let firstThread = memoryStore.threads.first {
            self.activeThreadID = firstThread.id
            self.activeProjectID = firstThread.projectID
            self.messages = firstThread.messages
        } else {
            let greeting = brain.generateGreeting()
            let initial = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "MARK I BOOT")]
            let created = memoryStore.createThread(title: "Primary Command Session", projectID: nil, initialMessages: initial)
            self.activeThreadID = created.id
            self.messages = initial
        }

        if self.messages.isEmpty {
            let greeting = brain.generateGreeting()
            self.messages = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "MARK I BOOT")]
            memoryStore.updateThreadMessages(threadID: activeThreadID, messages: self.messages)
        }

        registerTools()
        wireVoiceCallbacks()
        wireRoutineExecutor()
    }

    func startup() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        audioService.playEffect(.boot)
        triggerHaptic(.medium)
        if voiceOutputEnabled, let first = messages.first, messages.count == 1 {
            voiceService.speak(first.content)
        }
        if localLLM.autoLoadEnabled && !localLLM.isReady {
            Task {
                await localLLM.loadModel(systemInstructions: activeSystemInstructions())
            }
        }
        routineScheduler.startMonitoring()
        if companionLink.companionEnabled && companionLink.isPaired {
            Task {
                await companionLink.syncAll()
            }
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
        tools.register(PhysicalSensorBridgeTool(engine: self))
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
        tools.register(DeleteNoteTool(memoryStore: memoryStore, safetyGuard: safetyGuard))
        tools.register(RememberTool(memoryStore: memoryStore))
        tools.register(RecallTool(memoryStore: memoryStore))

        // Safety, Companion, Routine Scheduler & Skill Catalog
        tools.register(ConfirmTool(safetyGuard: safetyGuard))
        tools.register(CancelTool(safetyGuard: safetyGuard))
        tools.register(AuditTool(safetyGuard: safetyGuard))
        tools.register(CompanionTool(service: companionLink))
        tools.register(RoutineTool(scheduler: routineScheduler))
        tools.register(SkillTool(catalog: skillCatalog) { [weak self] skill, input in
            guard let self else { return "Skill engine unavailable." }
            return await self.brain.executeSkill(skill, input: input, localLLM: self.localLLM, tools: self.tools)
        })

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
        tools.register(InstrumentsCatalogTool(suite: sensorSuite))
        tools.register(ExpansionPluginTool(suite: sensorSuite))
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

    func activeSystemInstructions() -> String {
        brain.systemInstructions(activeProject: activeProject)
    }

    // MARK: - Projects, Threads & Timers Management

    @discardableResult
    func startNewChat(in projectID: UUID? = nil, title: String = "New Session") -> ChatThread {
        let resolvedProjectID = projectID ?? activeProjectID
        let projName = resolvedProjectID.flatMap { pid in memoryStore.projects.first(where: { $0.id == pid })?.name }
        let greeting = projName.map {
            "New session initialized in project **\($0)**, \(contextStore.userTitle). How shall we proceed?"
        } ?? brain.generateGreeting()
        let initial = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "SESSION INIT")]
        let thread = memoryStore.createThread(title: title, projectID: resolvedProjectID, initialMessages: initial)
        selectThread(thread.id)
        return thread
    }

    func selectThread(_ threadID: UUID) {
        guard let thread = memoryStore.threads.first(where: { $0.id == threadID }) else { return }
        activeThreadID = thread.id
        activeProjectID = thread.projectID
        messages = thread.messages
        UserDefaults.standard.set(thread.id.uuidString, forKey: activeThreadKey)
        if let pid = thread.projectID {
            UserDefaults.standard.set(pid.uuidString, forKey: activeProjectKey)
        } else {
            UserDefaults.standard.removeObject(forKey: activeProjectKey)
        }
        localLLM.resetSession(systemInstructions: activeSystemInstructions())
        triggerHaptic(.light)
    }

    func selectProject(_ projectID: UUID?) {
        activeProjectID = projectID
        if let pid = projectID {
            UserDefaults.standard.set(pid.uuidString, forKey: activeProjectKey)
            // Ensure workspace subfolder exists if specified
            if let proj = memoryStore.projects.first(where: { $0.id == pid }), !proj.workspaceFolder.isEmpty {
                let ws = workspaceRoot.appendingPathComponent("workspace", isDirectory: true)
                    .appendingPathComponent(proj.workspaceFolder, isDirectory: true)
                try? FileManager.default.createDirectory(at: ws, withIntermediateDirectories: true)
            }
        } else {
            UserDefaults.standard.removeObject(forKey: activeProjectKey)
        }
        localLLM.resetSession(systemInstructions: activeSystemInstructions())
    }

    func cancelTimer(id: UUID) {
        timerTasks.removeValue(forKey: id)?.cancel()
        activeTimers.removeAll { $0.id == id }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        triggerHaptic(.light)
    }

    private func wireRoutineExecutor() {
        routineScheduler.onExecuteRoutine = { [weak self] routine in
            guard let self else { return "Engine unavailable." }
            return await self.executeScheduledRoutine(routine)
        }
    }

    private func executeScheduledRoutine(_ routine: RoutineItem) async -> String {
        let cmd = routine.command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return "Empty routine command." }

        let hadPendingBefore = safetyGuard.hasActivePendingConfirmation()
        let output: String
        if cmd.hasPrefix("/") {
            output = await handleSlashCommand(cmd, channel: "routine")
        } else {
            let dispatched = await dispatcher.analyzeAndDispatch(cmd)
            output = await brain.generateResponse(
                userInput: cmd,
                dispatched: dispatched,
                history: messages,
                localLLM: localLLM
            )
        }

        // Fail-closed unattended safety policy: routines never leave interactive confirmations hanging
        if !hadPendingBefore, safetyGuard.hasActivePendingConfirmation() {
            _ = safetyGuard.cancelPending(channel: "routine")
            let blocked = "Blocked: confirmation required in unattended routine '\(routine.name)'."
            safetyGuard.recordAction(channel: "routine", tool: routine.slug, args: cmd, result: blocked, outcome: "blocked")
            messages.append(ChatMessage(role: .system, content: "⚠ \(blocked)", subsystemTag: "ROUTINE"))
            memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
            return blocked
        }

        safetyGuard.recordAction(channel: "routine", tool: routine.slug, args: cmd, result: output, outcome: "executed")
        messages.append(ChatMessage(role: .system, content: "⏱ Routine **\(routine.name)**:\n\(output)", subsystemTag: "ROUTINE"))
        memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
        audioService.playEffect(.pulse)
        return output
    }

    // MARK: - Input Handling

    func submitInput(_ rawInput: String) async {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        triggerHaptic(.light)
        messages.append(ChatMessage(role: .user, content: trimmed))
        reactorState = .analyzing

        // Intercept natural-language confirmation replies before dispatcher/LLM when a confirmation is active
        if !trimmed.hasPrefix("/"), safetyGuard.hasActivePendingConfirmation() {
            if safetyGuard.isAffirmativeReply(trimmed) {
                let res = await safetyGuard.confirmPending(channel: "terminal")
                let reply = res.confirmed ? res.message : "⚠ \(res.message)"
                messages.append(ChatMessage(role: .command, content: reply, subsystemTag: "SAFETY GATE"))
                memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
                reactorState = handsFreeEnabled ? .listening : .standby
                if voiceOutputEnabled {
                    voiceService.speak(reply)
                }
                return
            } else if safetyGuard.isNegativeReply(trimmed) {
                let res = safetyGuard.cancelPending(channel: "terminal")
                messages.append(ChatMessage(role: .command, content: res.message, subsystemTag: "SAFETY GATE"))
                memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
                reactorState = handsFreeEnabled ? .listening : .standby
                if voiceOutputEnabled {
                    voiceService.speak(res.message)
                }
                return
            }
        }

        if trimmed.hasPrefix("/") {
            let reply = await handleSlashCommand(trimmed, channel: "terminal")
            messages.append(ChatMessage(role: .command, content: reply, subsystemTag: "DIRECTIVE"))
            memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
            reactorState = handsFreeEnabled ? .listening : .standby
            if voiceOutputEnabled {
                voiceService.speak(reply)
            }
            return
        }

        let dispatched = await dispatcher.analyzeAndDispatch(trimmed)
        for exec in dispatched {
            safetyGuard.recordAction(
                channel: "dispatcher",
                tool: exec.toolName,
                args: exec.arguments,
                result: exec.result.success ? exec.result.output : (exec.result.error ?? exec.result.output),
                outcome: exec.result.success ? "executed" : "error"
            )
        }

        if dispatched.isEmpty && companionLink.companionEnabled && companionLink.isPaired && companionLink.preferCompanionForChat {
            if let companionReply = await companionLink.sendChat(trimmed) {
                messages.append(ChatMessage(role: .assistant, content: companionReply, subsystemTag: "MAC COMPANION"))
                memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
                reactorState = handsFreeEnabled ? .listening : .standby
                if voiceOutputEnabled {
                    voiceService.speak(companionReply)
                }
                return
            }
        }

        let responseText = await brain.generateResponse(
            userInput: trimmed,
            dispatched: dispatched,
            history: messages,
            localLLM: localLLM
        )
        let tag: String
        if !dispatched.isEmpty {
            tag = dispatched.map { $0.toolName.uppercased() }.joined(separator: " + ")
        } else {
            tag = localLLM.isReady ? "MLX ON-DEVICE LLM" : "OFFLINE NEURAL"
        }

        messages.append(ChatMessage(role: .assistant, content: responseText, subsystemTag: tag))
        memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
        reactorState = handsFreeEnabled ? .listening : .standby

        if voiceOutputEnabled {
            voiceService.speak(responseText)
        }
    }

    private func handleSlashCommand(_ raw: String, channel: String = "terminal") async -> String {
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
            memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
            localLLM.resetSession(systemInstructions: activeSystemInstructions())
            return greeting
        case "voice":
            let vArg = args.trimmingCharacters(in: .whitespacesAndNewlines)
            let vLower = vArg.lowercased()
            if vLower == "off" {
                voiceOutputEnabled = false
                voiceService.stopSpeaking()
                return "Vocal synthesis offline, \(contextStore.userTitle)."
            } else if vLower.hasPrefix("box") {
                let sub = String(vArg.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
                let subLower = sub.lowercased()
                if sub.isEmpty || subLower == "status" || subLower == "list" {
                    if subLower == "list" {
                        _ = await voiceService.fetchVoiceboxVoices()
                    }
                    return voiceService.voiceboxCatalogSummary()
                } else if subLower == "on" {
                    voiceService.voiceboxEnabled = true
                    voiceOutputEnabled = true
                    return "Voicebox engine enabled. \(voiceService.voiceboxStatus)"
                } else if subLower == "off" {
                    voiceService.voiceboxEnabled = false
                    return "Voicebox disabled. Using on-device British voice (\(voiceService.activeVoiceDisplayName))."
                } else if subLower == "test" {
                    voiceOutputEnabled = true
                    return await voiceService.testVoiceboxConnection(speakPreview: true)
                } else if subLower.hasPrefix("voice ") {
                    let vName = String(sub.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
                    voiceService.voiceboxVoice = vName
                    voiceService.voiceboxEnabled = true
                    voiceOutputEnabled = true
                    voiceService.speakSample()
                    return "Voicebox voice set to `\(vName)`."
                } else if subLower.hasPrefix("model ") {
                    let mName = String(sub.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
                    voiceService.voiceboxModel = mName
                    return "Voicebox model set to `\(mName)`."
                } else {
                    voiceService.voiceboxHost = sub
                    voiceService.voiceboxEnabled = true
                    voiceOutputEnabled = true
                    return await voiceService.testVoiceboxConnection(speakPreview: true)
                }
            } else if vLower.hasPrefix("speed ") {
                let numStr = String(vArg.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
                if let val = Float(numStr), val >= 0.7 && val <= 1.6 {
                    voiceService.speechRateMultiplier = val
                    voiceService.speakSample()
                    return String(format: "Voice speed set to %.2fx.", val)
                }
                return "Usage: /voice speed <0.80–1.45>"
            } else if vLower == "list" {
                return "\(voiceService.voiceboxCatalogSummary())\n\n\(voiceService.voiceCatalogSummary())"
            } else if vLower == "test" {
                voiceOutputEnabled = true
                voiceService.speakSample()
                let label = voiceService.isVoiceboxConfigured ? "Voicebox (\(voiceService.voiceboxVoice))" : "\(voiceService.activeVoiceDisplayName) [\(voiceService.activeVoiceQualityLabel)]"
                return "Testing British voice: \(label)."
            } else if vLower == "auto" || vLower == "best" {
                _ = voiceService.selectVoice(matching: "auto")
                voiceOutputEnabled = true
                voiceService.speakSample()
                return "Switched to best British male voice: \(voiceService.activeVoiceDisplayName) [\(voiceService.activeVoiceQualityLabel)]."
            } else if !vArg.isEmpty && vLower != "on" {
                if let matched = voiceService.selectVoice(matching: vArg) {
                    voiceOutputEnabled = true
                    voiceService.speakSample()
                    return "Voice set to \(matched.name) [\(voiceService.activeVoiceQualityLabel)]."
                }
                return "No British voice matching '\(vArg)' found.\n\n\(voiceService.voiceCatalogSummary())"
            } else {
                voiceOutputEnabled = true
                audioService.playEffect(.notify)
                return "Vocal synthesis online (\(voiceService.activeEngineLabel) — \(voiceService.activeVoiceDisplayName)), \(contextStore.userTitle)."
            }
        default:
            if let tool = tools.get(cmd) {
                let res = await tool.execute(args: args)
                let output = res.success ? res.output : "⚠ \(res.error ?? res.output)"
                if !["confirm", "cancel", "audit", "delnote"].contains(cmd) {
                    safetyGuard.recordAction(
                        channel: channel,
                        tool: cmd,
                        args: args,
                        result: output,
                        outcome: res.success ? "executed" : "error"
                    )
                }
                return output
            }
            return "I'm afraid I don't recognize directive `/\(cmd)`, \(contextStore.userTitle). Use `/help` for the subsystem catalog."
        }
    }

    func clearConversation() {
        triggerHaptic(.medium)
        let greeting = "Conversation buffer cleared, \(contextStore.userTitle). Offline memory remains intact."
        messages = [ChatMessage(role: .assistant, content: greeting, subsystemTag: "RESET")]
        memoryStore.updateThreadMessages(threadID: activeThreadID, messages: messages)
        localLLM.resetSession(systemInstructions: activeSystemInstructions())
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
