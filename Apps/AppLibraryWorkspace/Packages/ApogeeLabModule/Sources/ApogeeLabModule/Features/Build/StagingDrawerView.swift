import SwiftUI
import RocketCore

/// SFS-style right-side Staging Drawer in Build Mode:
/// Shows each stage (Stage 1, Stage 2, ...) with its parts, Δv, and TWR,
/// and lets the user tap any stage to assign the currently selected part to it.
struct StagingDrawerView: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedPartId: UUID?
    let onClose: () -> Void

    @State private var extraStageCount = 0

    var body: some View {
        let design = appState.activeDesign
        let stats = appState.currentStats
        let groups = StatsCalculator.stageGroups(for: design, catalog: appState.catalog)
        let totalStages = max(groups.count + extraStageCount, 1)

        VStack(spacing: 0) {
            HStack {
                Label("STAGING", systemImage: "square.stack.3d.up.fill")
                    .font(.caption.monospaced().bold())
                    .foregroundStyle(BlueprintTheme.accentCyan)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(red: 0.03, green: 0.06, blue: 0.11))

            Divider().background(BlueprintTheme.panelBorder)

            ScrollView {
                VStack(spacing: 10) {
                    if selectedPartId != nil {
                        Text("Tap a stage below to assign the selected part")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(BlueprintTheme.comYellow)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                    }

                    ForEach(0..<totalStages, id: \.self) { stageIdx in
                        let partIndices = stageIdx < groups.count ? groups[stageIdx] : []
                        let stageSpec = stageIdx < stats.stages.count ? stats.stages[stageIdx] : nil

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("STAGE \(stageIdx + 1)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(stageIdx == 0 ? BlueprintTheme.okGreen : BlueprintTheme.accentCyan)
                                Spacer()
                                if let s = stageSpec {
                                    Text(String(format: "Δv %.0f • TWR %.2f", s.deltaV, s.twr))
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(BlueprintTheme.textSecondary)
                                }
                            }

                            if partIndices.isEmpty {
                                Text("Empty stage")
                                    .font(.caption2)
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                                    .italic()
                            } else {
                                ForEach(partIndices, id: \.self) { idx in
                                    if idx < design.parts.count,
                                       let def = appState.catalog.part(id: design.parts[idx].partId) {
                                        let part = design.parts[idx]
                                        let isSelected = part.id == selectedPartId
                                        Button {
                                            selectedPartId = part.id
                                        } label: {
                                            HStack(spacing: 6) {
                                                Circle()
                                                    .fill(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.accentCyan.opacity(0.6))
                                                    .frame(width: 6, height: 6)
                                                Text(def.name)
                                                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                                    .foregroundStyle(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.textPrimary)
                                                    .lineLimit(1)
                                                Spacer()
                                                if part.stageGroup != nil {
                                                    Text("CUSTOM")
                                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                                        .foregroundStyle(BlueprintTheme.comYellow)
                                                }
                                            }
                                            .padding(.vertical, 2)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(10)
                        .background(BlueprintTheme.panel.opacity(0.95))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(selectedPartId != nil ? BlueprintTheme.comYellow.opacity(0.45) : BlueprintTheme.panelBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let selId = selectedPartId {
                                appState.setPartStage(id: selId, stage: stageIdx)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            extraStageCount += 1
                        } label: {
                            Label("Add Stage", systemImage: "plus")
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(BlueprintTheme.accentCyan)

                        Button {
                            extraStageCount = 0
                            appState.clearExplicitStages()
                        } label: {
                            Text("Auto")
                                .font(.caption2.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(BlueprintTheme.comYellow)
                    }
                }
                .padding(10)
            }
        }
        .background(Color(red: 0.035, green: 0.07, blue: 0.13).opacity(0.97))
        .overlay(Rectangle().fill(BlueprintTheme.panelBorder).frame(width: 1), alignment: .leading)
    }
}
