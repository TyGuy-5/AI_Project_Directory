import SwiftUI

struct TriggerBuilderView: View {
    @ObservedObject var plugin: TriggerBuilderPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.statusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(plugin.isPostCapturing ? LabTheme.crimson : LabTheme.secondaryText)
                        .lineLimit(2)
                    Text("Pre-buffer: \(plugin.preBufferCount)/50 samples (\(String(format: "%.1fs", Double(plugin.preBufferCount) * 0.2)))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isArmed ? "Disarm" : "Arm") {
                    plugin.toggle(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isArmed ? LabTheme.crimson : LabTheme.emerald, isActive: plugin.isArmed))
            }

            if !compact {
                LabSegmentBar(items: TriggerCombineMode.allCases, selection: $plugin.combineMode, title: \.rawValue, accent: LabTheme.crimson)

                ForEach($plugin.conditions) { $cond in
                    HStack(spacing: 6) {
                        Picker("Channel", selection: $cond.channel) {
                            ForEach(TriggerChannel.allCases) { ch in
                                Text(ch.label).tag(ch)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Picker("Op", selection: $cond.op) {
                            ForEach(TriggerOperator.allCases) { op in
                                Text(op.rawValue).tag(op)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 48)

                        TextField("Val", value: $cond.threshold, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 72)

                        Button {
                            plugin.removeCondition(cond.id)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(LabTheme.crimson)
                        }
                        .buttonStyle(.plain)
                        .disabled(plugin.conditions.count <= 1)
                    }
                    .padding(6)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                Button {
                    plugin.addCondition()
                } label: {
                    Label("Add Condition", systemImage: "plus.circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                if !plugin.events.isEmpty {
                    Text("CAPTURED EVENTS")
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(LabTheme.secondaryText)
                    ForEach(plugin.events.prefix(6)) { ev in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(ev.triggeredAt) · \(ev.sampleCount) samples")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                Text(ev.ruleSummary)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(LabTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let url = ev.fileURL {
                                ShareLink(item: url) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(7)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}
