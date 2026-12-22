import SwiftUI
import RocketCore

struct StatsPanel: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedPartId: UUID?
    @State private var estimatedApogee: Double?

    private var estimateKey: String {
        let partsKey = appState.activeDesign.parts.map { "\($0.partId):\($0.symmetry):\(String(format: "%.2f,%.2f", $0.offsetX, $0.offsetY))" }.joined(separator: ",")
        return "\(partsKey)|\(appState.environment.body.rawValue)|\(appState.environment.airDensityMultiplier)"
    }

    var body: some View {
        let stats = appState.currentStats

        List {
            if let mission = appState.activeMission {
                Section("Mission Check: \(mission.title)") {
                    if let est = estimatedApogee {
                        let targetOk: Bool = {
                            if let maxA = mission.maxApogee {
                                return est >= mission.minApogee && est <= maxA
                            }
                            return est >= mission.minApogee
                        }()
                        statRow(
                            "Est. Apogee",
                            formatAlt(est),
                            color: targetOk ? BlueprintTheme.okGreen : BlueprintTheme.warnAmber
                        )
                    }
                    if let budget = mission.maxBudget {
                        statRow(
                            "Budget",
                            "$\(stats.totalCost) / $\(budget)",
                            color: stats.totalCost <= budget ? BlueprintTheme.okGreen : BlueprintTheme.cpRed
                        )
                    }
                    if let maxMass = mission.maxWetMass {
                        statRow(
                            "Launch Mass",
                            "\(Int(stats.wetMass)) / \(Int(maxMass)) kg",
                            color: stats.wetMass <= maxMass ? BlueprintTheme.okGreen : BlueprintTheme.cpRed
                        )
                    }
                }
                .listRowBackground(BlueprintTheme.panel)
            }

            Section("Live Telemetry") {
                statRow("Launch Mass", "\(Int(stats.wetMass)) kg (Dry \(Int(stats.dryMass)) kg)")
                statRow(
                    "Launch TWR",
                    String(format: "%.2f (%@)", stats.launchTWR, appState.environment.body.displayName),
                    color: stats.launchTWR >= 1.2 ? BlueprintTheme.okGreen : BlueprintTheme.cpRed
                )
                statRow("Total Delta-V", "\(Int(stats.totalDeltaV)) m/s")
                if let est = estimatedApogee {
                    statRow("Est. Peak Apogee", formatAlt(est), color: BlueprintTheme.accentCyan)
                }
                statRow(
                    "Stability",
                    String(format: "%+.2f cal", stats.stabilityMarginCalibers),
                    color: stats.stabilityMarginCalibers >= 0.5 ? BlueprintTheme.okGreen : BlueprintTheme.cpRed
                )
                statRow("Build Cost", "$\(stats.totalCost)")
                statRow("Control Torque", "\(Int(stats.totalControlTorque)) N·m" + (stats.totalRCSTorque > 0 ? " + \(Int(stats.totalRCSTorque)) RCS" : ""))
                statRow("Safe Touchdown", "≤ \(Int(stats.safeLandingSpeedLimit)) m/s • Heat \(Int(stats.maxHeatTolerance)) K")
                if let landSpeed = stats.estimatedLandingSpeed {
                    statRow(
                        "Est. Chute Landing",
                        String(format: "%.1f m/s", landSpeed),
                        color: landSpeed <= 12.0 ? BlueprintTheme.okGreen : BlueprintTheme.warnAmber
                    )
                }
            }
            .listRowBackground(BlueprintTheme.panel)

            if !stats.warnings.isEmpty {
                Section("Pre-Flight Check") {
                    ForEach(stats.warnings) { warning in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: warning.severity == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(warning.severity == .critical ? BlueprintTheme.cpRed : BlueprintTheme.warnAmber)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(warning.title).font(.caption.bold())
                                Text(warning.detail).font(.caption2).foregroundStyle(BlueprintTheme.textSecondary)
                            }
                        }
                    }
                }
                .listRowBackground(BlueprintTheme.panel)
            }

            if stats.stages.count > 1 {
                Section("Stages (\(stats.stages.count))") {
                    ForEach(stats.stages) { stage in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Stage \(stage.stageNumber)")
                                    .font(.caption.bold())
                                Text(String(format: "TWR %.2f • Burn %.1fs", stage.initialTWR, stage.burnTime))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                            }
                            Spacer()
                            Text("\(Int(stage.deltaV)) m/s")
                                .font(.caption.monospaced().bold())
                                .foregroundStyle(BlueprintTheme.accentCyan)
                        }
                    }
                }
                .listRowBackground(BlueprintTheme.panel)
            }

            Section("Vehicle Stack (Drag to Reorder)") {
                if appState.activeDesign.parts.isEmpty {
                    Text("No parts installed")
                        .font(.caption)
                        .foregroundStyle(BlueprintTheme.textSecondary)
                } else {
                    ForEach(appState.activeDesign.parts) { placed in
                        if let def = appState.catalog.part(id: placed.partId) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(def.name)
                                        .font(.caption.bold())
                                        .foregroundStyle(selectedPartId == placed.id ? BlueprintTheme.comYellow : BlueprintTheme.textPrimary)
                                    Spacer()
                                    Text("\(Int(StatsCalculator.partDryMass(placed, def) + def.fuelMass)) kg")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(BlueprintTheme.textSecondary)
                                }
                                if def.category == .fin || def.id == "rcs_block" {
                                    Picker("Symmetry", selection: Binding(
                                        get: { placed.symmetry },
                                        set: { appState.setSymmetry(for: placed.id, symmetry: $0) }
                                    )) {
                                        Text("2x").tag(2)
                                        Text("3x").tag(3)
                                        Text("4x").tag(4)
                                    }
                                    .pickerStyle(.segmented)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedPartId = placed.id
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    appState.removePart(id: placed.id)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .onMove { source, destination in
                        appState.moveParts(from: source, to: destination)
                    }
                }
            }
            .listRowBackground(BlueprintTheme.panel)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(BlueprintTheme.background)
        .environment(\.editMode, .constant(.active))
        .task(id: estimateKey) {
            let design = appState.activeDesign
            let env = appState.environment
            let catalog = appState.catalog
            if design.parts.isEmpty {
                estimatedApogee = nil
                return
            }
            let alt = await Task.detached(priority: .utility) {
                StatsCalculator.estimateApogee(design: design, environment: env, catalog: catalog)
            }.value
            estimatedApogee = alt
        }
    }

    private func formatAlt(_ meters: Double) -> String {
        meters >= 1000 ? String(format: "%.2f km", meters / 1000.0) : "\(Int(meters)) m"
    }

    private func statRow(_ label: String, _ value: String, color: Color = BlueprintTheme.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(BlueprintTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced().bold())
                .foregroundStyle(color)
        }
    }
}
