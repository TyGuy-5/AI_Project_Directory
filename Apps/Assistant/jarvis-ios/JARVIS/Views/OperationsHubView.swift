import SwiftUI

struct OperationsHubView: View {
    @Bindable var engine: JarvisEngine
    var onExecuteInTerminal: (String) -> Void
    var onPrefillInTerminal: (String) -> Void

    @State private var customTimerDuration: String = "10m"
    @State private var customTimerLabel: String = ""
    @State private var commandSearch: String = ""
    @State private var latestDiagnosticReport: String = ""
    @State private var isRunningDiag: Bool = false

    @State private var newRoutineName: String = ""
    @State private var newRoutineKind: RoutineKind = .interval
    @State private var newRoutineSpec: String = "30m"
    @State private var newRoutineCommand: String = "/diag"
    @State private var routineError: String? = nil
    @State private var confirmationFeedback: String? = nil

    private var filteredTools: [any JarvisTool] {
        let q = commandSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = engine.tools.listTools()
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                pendingConfirmationSection
                vitalsDeck
                companionLinkSection
                quickActionsGrid
                routinesSection
                voiceSynthesisSection
                timersSection
                safetyAuditSection
                diagnosticsSection
                commandDirectorySection
            }
            .padding(14)
        }
        .background(HUDTheme.obsidian)
    }

    // MARK: - Pending Safety Confirmation Banner

    @ViewBuilder
    private var pendingConfirmationSection: some View {
        if let pending = engine.safetyGuard.pendingConfirmation, !pending.isExpired {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("SAFETY CONFIRMATION REQUIRED [\(pending.tokenID)]", systemImage: "exclamationmark.shield.fill")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.amber)
                    Spacer()
                    Text("\(pending.remainingSeconds)s TTL")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.amber)
                }

                Text(pending.summary)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white)

                HStack(spacing: 10) {
                    Button {
                        Task {
                            let res = await engine.safetyGuard.confirmPending(channel: "ops_hub")
                            confirmationFeedback = res.message
                            engine.triggerHaptic(.medium)
                        }
                    } label: {
                        Label("CONFIRM ACTION", systemImage: "checkmark.shield.fill")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(HUDTheme.crimson.opacity(0.24))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.crimson.opacity(0.6), lineWidth: 1))
                            .foregroundStyle(HUDTheme.crimson)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }

                    Button {
                        let res = engine.safetyGuard.cancelPending(channel: "ops_hub")
                        confirmationFeedback = res.message
                        engine.triggerHaptic(.light)
                    } label: {
                        Label("CANCEL", systemImage: "xmark.shield")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.45))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                            .foregroundStyle(HUDTheme.dimText)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
            .padding(12)
            .background(HUDTheme.amber.opacity(0.14))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.amber.opacity(0.55), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        } else if let feedback = confirmationFeedback {
            HStack {
                Text(feedback)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(HUDTheme.emerald)
                Spacer()
                Button {
                    confirmationFeedback = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                        .foregroundStyle(HUDTheme.dimText)
                }
            }
            .padding(10)
            .background(HUDTheme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - macOS Companion Link Status & Sync

    private var companionLinkSection: some View {
        let link = engine.companionLink
        let badgeColor: Color = switch link.connectionState {
        case .connected: HUDTheme.emerald
        case .connecting: HUDTheme.cyan
        case .atsBlocked: HUDTheme.crimson
        case .offlineFallback, .unpaired: HUDTheme.amber
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("MACOS COMPANION LINK", systemImage: "laptopcomputer.and.iphone")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                Text(link.connectionState.label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(badgeColor.opacity(0.2))
                    .foregroundStyle(badgeColor)
                    .clipShape(Capsule())
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(link.hostURL.isEmpty ? "No server configured (configure in DOSSIER)" : link.hostURL)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Text("Provider: \(link.health?.provider ?? "offline") • Remote Tools: \(link.remoteTools.count) • Schedules: \(link.remoteSchedules.count)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                }
                Spacer()
                Button {
                    Task { _ = await link.syncAll() }
                } label: {
                    Label("SYNC", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(HUDTheme.cyan.opacity(0.18))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .disabled(!link.isPaired)
            }

            if let err = link.lastError {
                Text(err)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(HUDTheme.amber)
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Live System Vitals

    private var vitalsDeck: some View {
        let p = engine.sensorSuite.power
        let s = engine.sensorSuite.sysRadio
        let n = engine.memoryStore

        return VStack(alignment: .leading, spacing: 10) {
            Label("LIVE DEVICE TELEMETRY", systemImage: "cpu.fill")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HUDTheme.cyan)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                vitalTile(label: "BATTERY", value: "\(p.batteryPercent)%", sub: p.batteryStateText, color: p.isChargingOrFull ? HUDTheme.emerald : HUDTheme.cyan)
                vitalTile(label: "CPU LOAD", value: String(format: "%.0f%%", s.totalCPUPct), sub: p.thermalStateText, color: HUDTheme.amber)
                vitalTile(label: "DISPLAY", value: "\(s.liveRefreshHz) Hz", sub: String(format: "%.1f GB free", s.freeStorageGB), color: HUDTheme.starkBlue)
                vitalTile(label: "PROJECTS", value: "\(n.projects.count)", sub: "\(n.threads.count) chats", color: HUDTheme.cyan)
                vitalTile(label: "MEMORY", value: "\(n.notes.count) notes", sub: "\(n.facts.count) facts", color: HUDTheme.emerald)
                vitalTile(label: "INSTRUMENTS", value: "\(SensorWidgetID.allCases.count + engine.sensorSuite.registry.plugins.count)", sub: "\(engine.sensorSuite.layout.visibleWidgets.count) active", color: HUDTheme.cyan)
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func vitalTile(label: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(HUDTheme.dimText)
            Text(value)
                .font(.system(size: 15, weight: .black, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Quick Operations Grid

    private var quickActionsGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("TACTICAL QUICK OPERATIONS", systemImage: "bolt.shield.fill")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HUDTheme.cyan)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                quickActionButton("MORNING BRIEFING", icon: "sun.max.fill", color: HUDTheme.cyan) {
                    onExecuteInTerminal("/briefing")
                }
                quickActionButton(engine.isAuthenticatedOperator ? "ALPHA-1 VERIFIED" : "FACE ID VERIFY", icon: "faceid", color: engine.isAuthenticatedOperator ? HUDTheme.emerald : HUDTheme.starkBlue) {
                    onExecuteInTerminal("/face verify")
                }
                quickActionButton("CAPTURE SNAPSHOT", icon: "camera.metering.spot", color: HUDTheme.emerald) {
                    onExecuteInTerminal("/snapshot ops_capture")
                }
                quickActionButton(engine.sensorSuite.flashlight.isTorchOn ? "TORCH OFF" : "TORCH ON", icon: "flashlight.on.fill", color: HUDTheme.amber) {
                    engine.sensorSuite.flashlight.toggleTorch()
                    engine.triggerHaptic(.medium)
                }
                quickActionButton("TAPTIC PULSE", icon: "iphone.radiowaves.left.and.right", color: HUDTheme.cyan) {
                    engine.sensorSuite.taptic.fireTransientPulse()
                }
                quickActionButton("METAL GPU BENCH", icon: "memorychip", color: HUDTheme.starkBlue) {
                    onExecuteInTerminal("/plugin metal start")
                }
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func quickActionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(color.opacity(0.16))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.45), lineWidth: 1))
            .foregroundStyle(color)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: - Offline Routine Scheduler

    private var routinesSection: some View {
        let scheduler = engine.routineScheduler

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("OFFLINE ROUTINE SCHEDULER (\(scheduler.routines.count))", systemImage: "calendar.badge.clock")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                Button("LIST") {
                    onExecuteInTerminal("/routine list")
                }
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(HUDTheme.starkBlue.opacity(0.22))
                .foregroundStyle(HUDTheme.cyan)
                .clipShape(Capsule())
            }

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    TextField("Routine name", text: $newRoutineName)
                        .font(.system(size: 11, design: .monospaced))
                        .padding(7)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Picker("Kind", selection: $newRoutineKind) {
                        ForEach(RoutineKind.allCases, id: \.self) { k in
                            Text(k.displayLabel).tag(k)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(HUDTheme.cyan)
                }

                HStack(spacing: 6) {
                    TextField(newRoutineKind == .daily ? "HH:mm (08:00)" : "15m / 30s", text: $newRoutineSpec)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(width: 98)
                        .padding(7)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    TextField("Command (e.g. /briefing)", text: $newRoutineCommand)
                        .font(.system(size: 11, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(7)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Button("ADD") {
                        switch scheduler.addRoutine(
                            name: newRoutineName,
                            kind: newRoutineKind,
                            scheduleSpec: newRoutineSpec,
                            command: newRoutineCommand
                        ) {
                        case .success:
                            newRoutineName = ""
                            routineError = nil
                            engine.triggerHaptic(.light)
                        case .failure(let err):
                            routineError = err.localizedDescription
                        }
                    }
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(HUDTheme.emerald.opacity(0.22))
                    .foregroundStyle(HUDTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                if let routineError {
                    Text(routineError)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(HUDTheme.crimson)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(8)
            .background(Color.black.opacity(0.32))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            ForEach(scheduler.routines) { routine in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(routine.name)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                            Text("\(routine.kind.displayLabel) \(routine.scheduleSpec)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(HUDTheme.cyan.opacity(0.15))
                                .foregroundStyle(HUDTheme.cyan)
                                .clipShape(Capsule())
                        }
                        Text(routine.command)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                            .lineLimit(1)
                        if let next = routine.nextRunAt, routine.isEnabled {
                            Text("Next: \(next, style: .relative)")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(HUDTheme.emerald)
                        }
                    }

                    Spacer()

                    Button {
                        Task { await scheduler.runRoutine(id: routine.id) }
                    } label: {
                        Text("RUN")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(HUDTheme.emerald.opacity(0.2))
                            .foregroundStyle(HUDTheme.emerald)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }

                    Toggle("", isOn: Binding(
                        get: { routine.isEnabled },
                        set: { _ in scheduler.toggleRoutine(id: routine.id) }
                    ))
                    .labelsHidden()
                    .tint(HUDTheme.emerald)

                    Button {
                        scheduler.removeRoutine(id: routine.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(HUDTheme.crimson)
                    }
                }
                .padding(8)
                .background(Color.black.opacity(0.38))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Voicebox & British Vocal Synthesis

    private var voiceSynthesisSection: some View {
        @Bindable var voice = engine.voiceService
        let options = voice.availableBritishVoices
        let vbActive = voice.isVoiceboxConfigured && voice.lastEngineUsed == "VOICEBOX"
        let badgeColor: Color = vbActive
            ? HUDTheme.emerald
            : (voice.activeVoiceQualityLabel == "PREMIUM" ? HUDTheme.emerald : (voice.activeVoiceQualityLabel == "ENHANCED" ? HUDTheme.cyan : HUDTheme.amber))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("VOICEBOX + BRITISH TTS", systemImage: "waveform.circle.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                Text(vbActive ? "VOICEBOX LIVE" : "\(voice.activeVoiceDisplayName.uppercased()) • \(voice.activeVoiceQualityLabel)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(badgeColor.opacity(0.2))
                    .foregroundStyle(badgeColor)
                    .clipShape(Capsule())
            }

            // Voicebox LAN Server Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Toggle(isOn: $voice.voiceboxEnabled) {
                        Text("USE VOICEBOX SERVER (LAN)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .tint(HUDTheme.emerald)
                }

                if voice.voiceboxEnabled {
                    TextField("Mac IP:17493 (e.g. 192.168.1.100:17493)", text: $voice.voiceboxHost)
                        .font(.system(size: 11, design: .monospaced))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(8)
                        .background(Color.black.opacity(0.48))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                    HStack(spacing: 6) {
                        TextField("Voice or profile (e.g. kokoro:bm_george)", text: $voice.voiceboxVoice)
                            .font(.system(size: 11, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(8)
                            .background(Color.black.opacity(0.48))
                            .clipShape(RoundedRectangle(cornerRadius: 7))

                        Menu {
                            Section("Kokoro UK Male Presets") {
                                ForEach(VoiceService.builtInVoiceboxPresets, id: \.self) { preset in
                                    Button(preset) { voice.voiceboxVoice = preset }
                                }
                            }
                            if !voice.voiceboxVoices.isEmpty {
                                Section("Server Voices (\(voice.voiceboxVoices.count))") {
                                    ForEach(voice.voiceboxVoices) { opt in
                                        Button(opt.displayLabel) { voice.voiceboxVoice = opt.id }
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption.bold())
                                .padding(10)
                                .background(HUDTheme.cyan.opacity(0.18))
                                .foregroundStyle(HUDTheme.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }

                    HStack(spacing: 6) {
                        TextField("Model (tts-1)", text: $voice.voiceboxModel)
                            .font(.system(size: 10, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(7)
                            .background(Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Button {
                            engine.triggerHaptic(.light)
                            Task { _ = await voice.testVoiceboxConnection(speakPreview: true) }
                        } label: {
                            Label("CONNECT & TEST", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(HUDTheme.emerald.opacity(0.2))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(HUDTheme.emerald.opacity(0.45), lineWidth: 1))
                                .foregroundStyle(HUDTheme.emerald)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }

                    Text("Status: \(voice.voiceboxStatus) • Falls back instantaneously to iOS voice when unreachable.")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.32))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(HUDTheme.cyan.opacity(0.2), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))

            if voice.needsEnhancedVoiceUpgrade && !vbActive {
                Text("iOS Fallback tip: Only a Compact UK voice is installed. Download Jamie (Premium) or Arthur/Daniel (Enhanced) in iOS Settings → Accessibility → Read & Speak → Voices → English (UK).")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(HUDTheme.amber)
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HUDTheme.amber.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            if !options.isEmpty {
                Menu {
                    Button("Auto (Best UK Male Fallback)") {
                        voice.selectVoice(identifier: "")
                        voice.speakSample()
                    }
                    Divider()
                    ForEach(options) { opt in
                        Button("\(opt.name) — \(opt.qualityLabel)\(opt.isMalePreferred ? " (Male)" : "")") {
                            voice.selectVoice(identifier: opt.identifier)
                            voice.speakSample()
                        }
                    }
                } label: {
                    HStack {
                        Text("iOS Fallback: \(voice.selectedVoiceIdentifier.isEmpty ? "Auto (\(voice.activeVoiceDisplayName))" : voice.activeVoiceDisplayName)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.45))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "SPEED %.2fx", voice.speechRateMultiplier))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                    Slider(
                        value: Binding(
                            get: { Double(voice.speechRateMultiplier) },
                            set: { voice.speechRateMultiplier = Float($0) }
                        ),
                        in: 0.80...1.45,
                        step: 0.02
                    )
                    .tint(HUDTheme.cyan)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "iOS PITCH %.2f", voice.speechPitch))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                    Slider(
                        value: Binding(
                            get: { Double(voice.speechPitch) },
                            set: { voice.speechPitch = Float($0) }
                        ),
                        in: 0.78...1.15,
                        step: 0.01
                    )
                    .tint(HUDTheme.cyan)
                }
            }

            HStack(spacing: 8) {
                Button {
                    engine.triggerHaptic(.light)
                    voice.speakSample()
                } label: {
                    Label("TEST VOICE", systemImage: "speaker.wave.2.fill")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(HUDTheme.cyan.opacity(0.18))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.cyan.opacity(0.45), lineWidth: 1))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }

                Button {
                    onExecuteInTerminal("/voice list")
                } label: {
                    Label("LIST VOICES", systemImage: "list.bullet")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(HUDTheme.starkBlue.opacity(0.18))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.starkBlue.opacity(0.45), lineWidth: 1))
                        .foregroundStyle(HUDTheme.starkBlue)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Countdown Timers

    private var timersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("COUNTDOWN TIMERS (\(engine.activeTimers.count))", systemImage: "timer")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
            }

            HStack(spacing: 6) {
                ForEach(["1m", "5m", "15m", "25m"], id: \.self) { preset in
                    Button("+\(preset)") {
                        Task {
                            _ = await TimerTool(engine: engine).execute(args: "\(preset) \(preset.uppercased()) Timer")
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(HUDTheme.starkBlue.opacity(0.22))
                    .foregroundStyle(HUDTheme.cyan)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }

            HStack(spacing: 8) {
                TextField("10m", text: $customTimerDuration)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 64)
                    .padding(8)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                TextField("Timer label (optional)...", text: $customTimerLabel)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(8)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                Button("ARM") {
                    let dur = customTimerDuration.trimmingCharacters(in: .whitespacesAndNewlines)
                    let lbl = customTimerLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                    let args = lbl.isEmpty ? dur : "\(dur) \(lbl)"
                    Task {
                        _ = await TimerTool(engine: engine).execute(args: args)
                        customTimerLabel = ""
                    }
                }
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(HUDTheme.emerald.opacity(0.22))
                .foregroundStyle(HUDTheme.emerald)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            if engine.activeTimers.isEmpty {
                Text("No active countdowns. Tap a preset or arm a custom interval.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    VStack(spacing: 8) {
                        ForEach(engine.activeTimers) { timer in
                            let remaining = max(0, Int(timer.fireDate.timeIntervalSince(context.date)))
                            let mins = remaining / 60
                            let secs = remaining % 60
                            let progress = timer.totalSeconds > 0
                                ? max(0.0, min(1.0, Double(remaining) / Double(timer.totalSeconds)))
                                : 0.0

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(timer.label)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text(String(format: "%02d:%02d", mins, secs))
                                        .font(.system(size: 14, weight: .black, design: .monospaced))
                                        .foregroundStyle(HUDTheme.amber)
                                    Button {
                                        engine.cancelTimer(id: timer.id)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(HUDTheme.crimson)
                                    }
                                }
                                ProgressView(value: progress)
                                    .tint(HUDTheme.cyan)
                            }
                            .padding(10)
                            .background(Color.black.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Safety Audit Log Viewer

    private var safetyAuditSection: some View {
        let entries = Array(engine.safetyGuard.auditLog.prefix(12))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("SAFETY AUDIT LOG (\(engine.safetyGuard.auditLog.count))", systemImage: "lock.shield.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                if !engine.safetyGuard.auditLog.isEmpty {
                    Button("CLEAR") {
                        engine.safetyGuard.clearAuditLog()
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(HUDTheme.crimson.opacity(0.18))
                    .foregroundStyle(HUDTheme.crimson)
                    .clipShape(Capsule())
                }
            }

            if entries.isEmpty {
                Text("No audited actions recorded yet. Secrets, OTPs, and Luhn-valid cards are automatically redacted before persistence.")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
            } else {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("\(entry.tool.uppercased()) • \(entry.outcome.uppercased())")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(entry.outcome == "blocked" || entry.outcome == "cancelled" ? HUDTheme.crimson : (entry.outcome == "pending" ? HUDTheme.amber : HUDTheme.emerald))
                            Spacer()
                            Text(entry.timestamp, style: .time)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(HUDTheme.dimText)
                        }
                        if !entry.args.isEmpty {
                            Text("Args: \(entry.args)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(HUDTheme.cyan.opacity(0.85))
                                .lineLimit(1)
                        }
                        Text(entry.result)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.38))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Inline Diagnostics Runner

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("SUBSYSTEM DIAGNOSTICS", systemImage: "stethoscope")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                Button {
                    isRunningDiag = true
                    Task {
                        let res = await DiagnosticsTool(engine: engine).execute(args: "")
                        latestDiagnosticReport = res.output
                        isRunningDiag = false
                    }
                } label: {
                    Text(isRunningDiag ? "SCANNING..." : "RUN /DIAG")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(HUDTheme.cyan.opacity(0.2))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(Capsule())
                }
                .disabled(isRunningDiag)
            }

            if latestDiagnosticReport.isEmpty {
                Text("Run an offline diagnostic sweep across Compute, Storage, Context, Memory, Speech, TTS, and Face ID.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
            } else {
                Text(latestDiagnosticReport)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Command Directory

    private var commandDirectorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("COMMAND & DIRECTIVE DIRECTORY (\(filteredTools.count))", systemImage: "terminal.fill")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HUDTheme.cyan)

            TextField("Filter directives (e.g. lidar, gps, plugin, debug)...", text: $commandSearch)
                .font(.system(size: 12, design: .monospaced))
                .padding(8)
                .background(Color.black.opacity(0.45))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.cyan.opacity(0.22), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 7))

            ForEach(filteredTools, id: \.name) { tool in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("/\(tool.name)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.cyan)
                        Text(tool.description)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("INSERT") {
                        onPrefillInTerminal("/\(tool.name) ")
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(HUDTheme.starkBlue.opacity(0.22))
                    .foregroundStyle(HUDTheme.cyan)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    Button("RUN") {
                        onExecuteInTerminal("/\(tool.name)")
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(HUDTheme.emerald.opacity(0.2))
                    .foregroundStyle(HUDTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .padding(8)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(HUDTheme.panel)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
