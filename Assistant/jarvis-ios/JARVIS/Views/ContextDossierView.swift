import SwiftUI

struct ContextDossierView: View {
    @Bindable var engine: JarvisEngine
    @State private var newDossierEntry = ""
    @State private var newNoteText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // On-Device Generative LLM (MLX) Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("ON-DEVICE NEURAL ENGINE (MLX)", systemImage: "cpu.fill")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.cyan)
                        Spacer()
                        Text(engine.localLLM.status.label)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((engine.localLLM.isReady ? HUDTheme.emerald : HUDTheme.cyan).opacity(0.2))
                            .clipShape(Capsule())
                            .foregroundStyle(engine.localLLM.isReady ? HUDTheme.emerald : HUDTheme.cyan)
                    }

                    Picker("Model", selection: Binding(
                        get: { engine.localLLM.selectedModel },
                        set: { engine.localLLM.selectModel($0) }
                    )) {
                        ForEach(LocalLLMModelOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(HUDTheme.cyan)

                    if case .loading(let progress) = engine.localLLM.status {
                        ProgressView(value: progress)
                            .tint(HUDTheme.cyan)
                    } else if case .failed(let message) = engine.localLLM.status {
                        Text(message)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.red)
                    }

                    HStack {
                        Button {
                            if engine.localLLM.isReady {
                                engine.localLLM.unloadModel()
                            } else {
                                Task {
                                    await engine.localLLM.loadModel(systemInstructions: engine.activeSystemInstructions())
                                }
                            }
                        } label: {
                            Text(engine.localLLM.isReady ? "UNLOAD MODEL" : "LOAD / DOWNLOAD MODEL")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background((engine.localLLM.isReady ? Color.orange : HUDTheme.cyan).opacity(0.22))
                                .foregroundStyle(engine.localLLM.isReady ? Color.orange : HUDTheme.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        Spacer()
                        Text("100% offline Metal GPU inference once cached")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                    }
                }
                .padding()
                .background(HUDTheme.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Header card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("OPERATOR BIOMETRIC & DOSSIER", systemImage: "person.text.rectangle")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.cyan)
                        Spacer()
                        Button {
                            Task { await engine.submitInput("/face verify") }
                        } label: {
                            Text(engine.isAuthenticatedOperator ? "ALPHA-1 VERIFIED" : "VERIFY FACE ID")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background((engine.isAuthenticatedOperator ? HUDTheme.emerald : HUDTheme.cyan).opacity(0.2))
                                .clipShape(Capsule())
                                .foregroundStyle(engine.isAuthenticatedOperator ? HUDTheme.emerald : HUDTheme.cyan)
                        }
                    }

                    Text(engine.contextStore.content)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    HStack {
                        TextField("Append fact to context.md...", text: $newDossierEntry)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(8)
                            .background(Color.black.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Button("ADD") {
                            if engine.contextStore.appendEntry(newDossierEntry) {
                                newDossierEntry = ""
                                engine.triggerHaptic(.light)
                            }
                        }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(HUDTheme.cyan.opacity(0.2))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding()
                .background(HUDTheme.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Persistent Offline Notes
                VStack(alignment: .leading, spacing: 8) {
                    Text("OFFLINE NOTES ARCHIVE (\(engine.memoryStore.notes.count))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.cyan)

                    HStack {
                        TextField("Quick offline note (#tag)...", text: $newNoteText)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(8)
                            .background(Color.black.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Button("SAVE") {
                            let clean = newNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !clean.isEmpty {
                                _ = engine.memoryStore.addNote(text: clean)
                                newNoteText = ""
                                engine.triggerHaptic(.light)
                            }
                        }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(HUDTheme.starkBlue.opacity(0.25))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    if engine.memoryStore.notes.isEmpty {
                        Text("No offline notes saved yet.")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                    } else {
                        ForEach(engine.memoryStore.notes) { note in
                            HStack {
                                Text("[#\(note.id)] \(note.text)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.9))
                                Spacer()
                                Button {
                                    _ = engine.memoryStore.deleteNote(id: note.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(HUDTheme.crimson)
                                }
                            }
                            .padding(8)
                            .background(Color.black.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding()
                .background(HUDTheme.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Persistent Facts
                VStack(alignment: .leading, spacing: 8) {
                    Text("KEY-VALUE MEMORY FACTS (\(engine.memoryStore.facts.count))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(HUDTheme.cyan)

                    if engine.memoryStore.facts.isEmpty {
                        Text("Use `/remember key = value` or say \"Remember that...\" to store facts.")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                    } else {
                        ForEach(engine.memoryStore.facts.keys.sorted(), id: \.self) { k in
                            HStack {
                                Text(k)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(HUDTheme.cyan)
                                Spacer()
                                Text(engine.memoryStore.facts[k] ?? "")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .padding(8)
                            .background(Color.black.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding()
                .background(HUDTheme.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding()
        }
    }
}
