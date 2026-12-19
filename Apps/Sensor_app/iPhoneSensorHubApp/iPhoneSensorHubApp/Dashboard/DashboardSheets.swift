import SwiftUI

struct CustomizeWidgetsSheet: View {
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var registry: InstrumentRegistry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Quick Presets (Tag Queries)") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DashboardPreset.allCases) { preset in
                                Button(preset.rawValue) {
                                    layout.applyPreset(preset, descriptors: registry.descriptors)
                                }
                                .font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(LabTheme.cobalt.opacity(0.10))
                                .foregroundStyle(LabTheme.cobalt)
                                .clipShape(Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Drag to Reorder · Toggle Visibility") {
                    ForEach($layout.widgets) { $cfg in
                        if let plugin = registry.plugin(for: cfg.id) {
                            HStack(spacing: 10) {
                                Image(systemName: plugin.icon)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(plugin.accent)
                                    .frame(width: 28, height: 28)
                                    .background(plugin.accent.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 7))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(plugin.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(LabTheme.primaryText)
                                        .lineLimit(1)
                                    Text(plugin.category.rawValue)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }

                                Spacer()

                                Button {
                                    cfg.isCompact.toggle()
                                } label: {
                                    Text(cfg.isCompact ? "Mini" : "Full")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(LabTheme.wellSurface)
                                        .foregroundStyle(LabTheme.secondaryText)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)

                                Toggle("", isOn: $cfg.isEnabled)
                                    .labelsHidden()
                                    .tint(LabTheme.cobalt)
                            }
                        }
                    }
                    .onMove(perform: layout.moveWidgets)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Instruments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") { layout.resetToDefault(descriptors: registry.descriptors) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

struct TelemetryRecorderSheet: View {
    @ObservedObject var recorder: TelemetryRecorderManager
    let onToggleRecord: () -> Void
    let onOpenViewer: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                MetricCell(label: "RECORDER STATE", value: recorder.isRecording ? "RECORDING (2 Hz)" : "STANDBY", accent: recorder.isRecording ? LabTheme.crimson : LabTheme.emerald)
                MetricCell(label: "SAMPLES CAPTURED", value: "\(recorder.samples.count)")
                if let url = recorder.csvFileURL {
                    Text("Last CSV: \(url.lastPathComponent)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }

                Button {
                    onToggleRecord()
                } label: {
                    Label(recorder.isRecording ? "Stop & Save Log" : "Start Black-Box Recording", systemImage: recorder.isRecording ? "stop.circle.fill" : "record.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: recorder.isRecording ? LabTheme.crimson : LabTheme.cobalt, isActive: true))

                Button {
                    onOpenViewer()
                } label: {
                    Label("Open Local Data Viewer", systemImage: "chart.xyaxis.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald))

                Spacer()
            }
            .padding(16)
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Telemetry Recorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

struct AllSensorsGuideSheet: View {
    @ObservedObject var registry: InstrumentRegistry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(InstrumentCategory.allCases) { category in
                    let items = registry.plugins.filter { $0.category == category }
                    if !items.isEmpty {
                        Section(category.rawValue) {
                            ForEach(items, id: \.id) { plugin in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Image(systemName: plugin.icon)
                                            .foregroundStyle(plugin.accent)
                                        Text(plugin.title)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(LabTheme.primaryText)
                                        if plugin.descriptor.isPassiveSafe {
                                            Text("PASSIVE")
                                                .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(LabTheme.emerald.opacity(0.14))
                                                .foregroundStyle(LabTheme.emerald)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text(plugin.subtitle)
                                        .font(.system(size: 12))
                                        .foregroundStyle(LabTheme.secondaryText)
                                    Text(plugin.hardwareSource)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(plugin.accent)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            }
            .navigationTitle("All Instruments (\(registry.plugins.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}
