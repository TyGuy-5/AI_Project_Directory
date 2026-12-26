import SwiftUI

enum HUDTab: String, CaseIterable {
    case terminal = "TERMINAL"
    case projects = "PROJECTS"
    case files = "FILES"
    case ops = "OPS"
    case sensor = "VISION"
    case instruments = "SENSORS"
    case dossier = "DOSSIER"

    var icon: String {
        switch self {
        case .terminal: return "terminal"
        case .projects: return "square.stack.3d.up"
        case .files: return "folder"
        case .ops: return "bolt.shield"
        case .sensor: return "viewfinder"
        case .instruments: return "waveform.path.ecg"
        case .dossier: return "person.text.rectangle"
        }
    }
}

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Bindable var engine: JarvisEngine
    @State private var selectedTab: HUDTab = .terminal
    @State private var inputText: String = ""
    @FocusState private var isInputFocused: Bool

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private let quickCommands: [(label: String, cmd: String, autoSubmit: Bool)] = [
        ("/briefing", "/briefing", true),
        ("/diag", "/diag", true),
        ("/instruments", "/instruments", true),
        ("/plugin", "/plugin metal start", true),
        ("/sysinfo", "/sysinfo", true),
        ("/gps", "/gps", true),
        ("/lidar", "/lidar", true),
        ("/audio", "/audio", true),
        ("/power", "/power", true),
        ("/weather", "/weather", true),
        ("/atomic", "/atomic", true),
        ("/sat", "/sat", true),
        ("/baro", "/baro", true),
        ("/level", "/level", true),
        ("/ble", "/ble", true),
        ("/lan", "/lan", true),
        ("/net", "/net", true),
        ("/torch", "/torch", true),
        ("/nfc", "/nfc", true),
        ("/snapshot", "/snapshot", true),
        ("/motion", "/motion", true),
        ("/face", "/face verify", true),
        ("/objects", "/objects", true),
        ("/clip", "/clip", true),
        ("/ls", "/ls", true),
        ("/timer", "/timer 5m Focus", false),
        ("/routine", "/routine list", true),
        ("/skill", "/skill list", true),
        ("/companion", "/companion status", true),
        ("/audit", "/audit", true),
        ("/calc", "/calc ", false),
        ("/debug", "/debug ", false),
        ("/help", "/help", true),
    ]

    var body: some View {
        ZStack {
            HUDTheme.obsidian.ignoresSafeArea()

            if isRegularWidth {
                HStack(spacing: 0) {
                    iPadSidebar
                    Rectangle()
                        .fill(HUDTheme.cyan.opacity(0.22))
                        .frame(width: 1)
                    activeTabContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    headerBar
                    tabSwitcher
                    activeTabContent
                }
            }
        }
        .onAppear {
            engine.startup()
        }
    }

    @ViewBuilder
    private var activeTabContent: some View {
        switch selectedTab {
        case .terminal:
            terminalViewport
        case .projects:
            ProjectsChatsView(
                engine: engine,
                onOpenTerminal: { selectedTab = .terminal },
                onOpenFiles: { selectedTab = .files }
            )
        case .files:
            FilesWorkspaceView(
                engine: engine,
                onOpenInTerminal: { payload in
                    selectedTab = .terminal
                    if payload.hasPrefix("/") {
                        // Already dispatched by caller
                    } else {
                        inputText = payload
                        isInputFocused = true
                    }
                }
            )
        case .ops:
            OperationsHubView(
                engine: engine,
                onExecuteInTerminal: { cmd in
                    selectedTab = .terminal
                    Task { await engine.submitInput(cmd) }
                },
                onPrefillInTerminal: { prefix in
                    selectedTab = .terminal
                    inputText = prefix
                    isInputFocused = true
                }
            )
        case .sensor:
            TacticalSensorView(engine: engine)
        case .instruments:
            SensorHubDashboardView(suite: engine.sensorSuite)
        case .dossier:
            ContextDossierView(engine: engine)
        }
    }

    // MARK: - iPad HUD Sidebar

    private var iPadSidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ArcReactorView(state: engine.reactorState, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("J.A.R.V.I.S.")
                        .font(.system(size: 16, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("iPAD // OFFLINE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.emerald)
                    Text(engine.reactorState.rawValue)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(HUDTheme.cyan)
                        .lineLimit(1)
                }
            }
            .padding(.top, 12)

            Rectangle()
                .fill(HUDTheme.cyan.opacity(0.2))
                .frame(height: 1)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(HUDTab.allCases, id: \.self) { tab in
                        Button {
                            engine.triggerHaptic(.light)
                            selectedTab = tab
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(width: 22)
                                Text(tab.rawValue)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                Spacer()
                                if selectedTab == tab {
                                    Circle()
                                        .fill(HUDTheme.cyan)
                                        .frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(selectedTab == tab ? HUDTheme.cyan.opacity(0.18) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selectedTab == tab ? HUDTheme.cyan : HUDTheme.cyan.opacity(0.14), lineWidth: 1)
                            )
                            .foregroundStyle(selectedTab == tab ? HUDTheme.cyan : HUDTheme.dimText)
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 10) {
                llmStatusPill

                Rectangle()
                    .fill(HUDTheme.cyan.opacity(0.2))
                    .frame(height: 1)

                HStack(spacing: 14) {
                    Button {
                        engine.toggleHandsFree()
                    } label: {
                        Image(systemName: engine.handsFreeEnabled ? "waveform.circle.fill" : "waveform.circle")
                            .font(.title3)
                            .foregroundStyle(engine.handsFreeEnabled ? HUDTheme.emerald : HUDTheme.dimText)
                    }
                    .accessibilityLabel("Toggle Hands-Free")

                    Button {
                        engine.toggleVoiceOutput()
                    } label: {
                        Image(systemName: engine.voiceOutputEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.body)
                            .foregroundStyle(engine.voiceOutputEnabled ? HUDTheme.cyan : HUDTheme.dimText)
                    }
                    .accessibilityLabel("Toggle Voice Output")

                    Spacer()

                    Button {
                        engine.clearConversation()
                    } label: {
                        Image(systemName: "bolt.slash.fill")
                            .font(.body)
                            .foregroundStyle(HUDTheme.amber)
                    }
                    .accessibilityLabel("Clear Conversation")
                }
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 14)
        .frame(width: 244)
        .frame(maxHeight: .infinity)
        .background(HUDTheme.panel.opacity(0.96))
    }

    @ViewBuilder
    private var llmStatusPill: some View {
        switch engine.localLLM.status {
        case .ready:
            Button {
                selectedTab = .dossier
            } label: {
                Label("MLX ON", systemImage: "cpu.fill")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(HUDTheme.emerald.opacity(0.2))
                    .foregroundStyle(HUDTheme.emerald)
                    .clipShape(Capsule())
            }
        case .loading(let progress):
            Text("LLM \(Int(progress * 100))%")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(HUDTheme.cyan.opacity(0.2))
                .foregroundStyle(HUDTheme.cyan)
                .clipShape(Capsule())
        case .unloaded, .failed:
            Button {
                Task {
                    await engine.localLLM.loadModel(systemInstructions: engine.activeSystemInstructions())
                }
            } label: {
                Label("LOAD LLM", systemImage: "cpu")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(HUDTheme.amber.opacity(0.2))
                    .foregroundStyle(HUDTheme.amber)
                    .clipShape(Capsule())
            }
        }
    }

    // MARK: - Top Telemetry Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            ArcReactorView(state: engine.reactorState, size: 42)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("J.A.R.V.I.S.")
                        .font(.system(size: 17, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("OFFLINE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(HUDTheme.emerald.opacity(0.2))
                        .foregroundStyle(HUDTheme.emerald)
                        .clipShape(Capsule())
                    if engine.companionLink.isConnected {
                        Text("MAC LINK")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(HUDTheme.cyan.opacity(0.2))
                            .foregroundStyle(HUDTheme.cyan)
                            .clipShape(Capsule())
                    }
                }
                Text("\(engine.reactorState.rawValue) // iOS 18.6")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
            }

            Spacer()

            // Hands-Free Wake-Word Toggle
            Button {
                engine.toggleHandsFree()
            } label: {
                Image(systemName: engine.handsFreeEnabled ? "waveform.circle.fill" : "waveform.circle")
                    .font(.title3)
                    .foregroundStyle(engine.handsFreeEnabled ? HUDTheme.emerald : HUDTheme.dimText)
            }

            // TTS Vocal Output Toggle
            Button {
                engine.toggleVoiceOutput()
            } label: {
                Image(systemName: engine.voiceOutputEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.body)
                    .foregroundStyle(engine.voiceOutputEnabled ? HUDTheme.cyan : HUDTheme.dimText)
            }

            // Clear Buffer
            Button {
                engine.clearConversation()
            } label: {
                Image(systemName: "bolt.slash.fill")
                    .font(.body)
                    .foregroundStyle(HUDTheme.amber)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(HUDTheme.panel.opacity(0.95))
        .overlay(Rectangle().frame(height: 1).foregroundStyle(HUDTheme.cyan.opacity(0.25)), alignment: .bottom)
    }

    // MARK: - Mode Switcher

    private var tabSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HUDTab.allCases, id: \.self) { tab in
                    Button {
                        engine.triggerHaptic(.light)
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 10, weight: .bold))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(selectedTab == tab ? HUDTheme.cyan.opacity(0.18) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(selectedTab == tab ? HUDTheme.cyan : HUDTheme.cyan.opacity(0.2), lineWidth: 1)
                        )
                        .foregroundStyle(selectedTab == tab ? HUDTheme.cyan : HUDTheme.dimText)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(Color.black.opacity(0.35))
    }

    // MARK: - Terminal Chat View

    private var terminalViewport: some View {
        VStack(spacing: 0) {
            // Active Project & Thread Strip
            HStack(spacing: 8) {
                Button {
                    selectedTab = .projects
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: engine.activeProject?.iconName ?? "bubble.left.and.bubble.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(HUDTheme.cyan)
                        Text(engine.activeProject.map { "\($0.name) / " } ?? "")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.amber)
                            + Text(engine.activeThread?.title ?? "Session")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .lineLimit(1)
                }

                Spacer()

                llmStatusPill

                Button {
                    _ = engine.startNewChat(in: engine.activeProjectID)
                } label: {
                    Label("NEW", systemImage: "plus")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(HUDTheme.cyan.opacity(0.16))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(HUDTheme.panel.opacity(0.7))

            if case .failed(let message) = engine.localLLM.status {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text("LLM: \(message)")
                        .font(.system(size: 10, design: .monospaced))
                        .lineLimit(2)
                    Spacer()
                }
                .foregroundStyle(.red)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Color.red.opacity(0.12))
            }

            if let pending = engine.safetyGuard.pendingConfirmation, !pending.isExpired {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundStyle(HUDTheme.amber)
                    Text("CONFIRM [\(pending.tokenID)]: \(pending.summary)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Spacer()
                    Button("NO") {
                        Task { await engine.submitInput("/cancel \(pending.tokenID)") }
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.45))
                    .foregroundStyle(HUDTheme.dimText)
                    .clipShape(RoundedRectangle(cornerRadius: 5))

                    Button("YES") {
                        Task { await engine.submitInput("/confirm \(pending.tokenID)") }
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(HUDTheme.crimson.opacity(0.28))
                    .foregroundStyle(HUDTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(HUDTheme.amber.opacity(0.14))
            }

            // Quick Command Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickCommands, id: \.label) { item in
                        Button {
                            if item.autoSubmit {
                                Task { await engine.submitInput(item.cmd) }
                            } else {
                                inputText = item.cmd
                                isInputFocused = true
                            }
                        } label: {
                            Text(item.label)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(HUDTheme.starkBlue.opacity(0.16))
                                .overlay(Capsule().stroke(HUDTheme.starkBlue.opacity(0.45), lineWidth: 1))
                                .foregroundStyle(Color(red: 0.48, green: 0.72, blue: 1.0))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(Color.black.opacity(0.25))

            // Message Feed
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(engine.messages) { msg in
                            MessageBubbleView(message: msg, userTitle: engine.contextStore.userTitle)
                                .id(msg.id)
                        }
                    }
                    .padding(14)
                }
                .onChange(of: engine.messages.count) { _, _ in
                    if let last = engine.messages.last {
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onTapGesture {
                    isInputFocused = false
                }
            }

            // Live Speech Dictation Banner
            if engine.voiceService.isListening {
                HStack(spacing: 8) {
                    Circle().fill(HUDTheme.crimson).frame(width: 8, height: 8)
                    Text(engine.voiceService.liveTranscript.isEmpty ? "Listening offline on-device..." : engine.voiceService.liveTranscript)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HUDTheme.cyan)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(HUDTheme.panel)
            }

            // Input Command Bar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("▶")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HUDTheme.cyan)

                    TextField("Address J.A.R.V.I.S. or /command...", text: $inputText, axis: .vertical)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1...4)
                        .focused($isInputFocused)
                        .onSubmit {
                            sendCurrentInput()
                        }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.black.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(HUDTheme.cyan.opacity(0.35), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                // Push-to-Talk Mic Button
                Button {
                    if engine.voiceService.isListening {
                        engine.voiceService.stopListening()
                    } else {
                        engine.voiceService.startListening(continuous: false)
                    }
                } label: {
                    Image(systemName: engine.voiceService.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 18))
                        .frame(width: 42, height: 42)
                        .background((engine.voiceService.isListening ? HUDTheme.crimson : HUDTheme.cyan).opacity(0.18))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(engine.voiceService.isListening ? HUDTheme.crimson : HUDTheme.cyan.opacity(0.5), lineWidth: 1))
                        .foregroundStyle(engine.voiceService.isListening ? HUDTheme.crimson : HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // Transmit Button
                Button {
                    sendCurrentInput()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 20))
                        .frame(width: 42, height: 42)
                        .background(HUDTheme.starkBlue.opacity(0.3))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(HUDTheme.cyan.opacity(0.6), lineWidth: 1))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(HUDTheme.panel)
        }
    }

    private func sendCurrentInput() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""
        isInputFocused = false
        Task {
            await engine.submitInput(text)
        }
    }
}

private struct MessageBubbleView: View {
    let message: ChatMessage
    let userTitle: String

    private var senderLabel: String {
        switch message.role {
        case .user: userTitle.uppercased()
        case .assistant: "J.A.R.V.I.S."
        case .command: "DIRECTIVE EXECUTION"
        case .system: "SYSTEM ALERT"
        }
    }

    private var borderColor: Color {
        switch message.role {
        case .user: HUDTheme.starkBlue
        case .assistant: HUDTheme.cyan
        case .command: HUDTheme.emerald
        case .system: HUDTheme.amber
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(senderLabel)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(borderColor)

                if let tag = message.subsystemTag {
                    Text(tag)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(borderColor.opacity(0.16))
                        .foregroundStyle(borderColor)
                        .clipShape(Capsule())
                }

                Spacer()

                Text(message.timestamp, style: .time)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
            }

            Text(message.content)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.white.opacity(0.95))
                .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(borderColor.opacity(0.08))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(borderColor.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
