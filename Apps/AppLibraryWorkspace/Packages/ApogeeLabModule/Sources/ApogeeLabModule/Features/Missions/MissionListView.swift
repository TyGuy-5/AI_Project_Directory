import SwiftUI
import SwiftData
import RocketCore

struct MissionListView: View {
    @Environment(AppState.self) private var appState
    @Query private var completedMissions: [MissionProgressRecord]

    private var completedLookup: [String: MissionProgressRecord] {
        Dictionary(uniqueKeysWithValues: completedMissions.map { ($0.missionId, $0) })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    // Sandbox Mode card
                    Button {
                        appState.selectMission(nil)
                        appState.selectedTab = .build
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("Sandbox Mode", systemImage: "sparkles")
                                    .font(.headline)
                                    .foregroundStyle(BlueprintTheme.comYellow)
                                Text("Unlimited budget, Earth/Mars/Moon gravity, wind, air density, and random part failures.")
                                    .font(.caption)
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            if appState.isSandboxMode {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(BlueprintTheme.okGreen)
                            }
                        }
                        .blueprintCard()
                    }
                    .buttonStyle(.plain)

                    // Progressive Missions
                    ForEach(appState.missions) { mission in
                        let progress = completedLookup[mission.id]
                        let isSelected = appState.activeMission?.id == mission.id

                        Button {
                            appState.selectMission(mission)
                            appState.selectedTab = .build
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(mission.title)
                                        .font(.headline)
                                        .foregroundStyle(BlueprintTheme.textPrimary)
                                    Spacer()
                                    difficultyBadge(mission.difficulty)
                                    if progress != nil {
                                        Image(systemName: "checkmark.seal.fill")
                                            .foregroundStyle(BlueprintTheme.okGreen)
                                    }
                                }

                                Text(mission.summary)
                                    .font(.caption)
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                                    .multilineTextAlignment(.leading)

                                HStack(spacing: 10) {
                                    Label(mission.body.displayName, systemImage: "globe")
                                    if mission.requireOrbit {
                                        Text("ORBIT")
                                            .font(.caption2.monospaced().bold())
                                            .foregroundStyle(BlueprintTheme.comYellow)
                                    } else if let maxApogee = mission.maxApogee {
                                        Text("Apogee \(Int(mission.minApogee / 1000))–\(Int(maxApogee / 1000)) km")
                                    } else {
                                        Text("Apogee ≥ \(Int(mission.minApogee)) m")
                                    }
                                    if mission.forbidParachute {
                                        Text("NO CHUTE")
                                            .foregroundStyle(BlueprintTheme.warnAmber)
                                    }
                                    if let budget = mission.maxBudget {
                                        Text("≤ $\(budget)")
                                    }
                                    if let mass = mission.maxWetMass {
                                        Text("≤ \(Int(mass)) kg")
                                    }
                                }
                                .font(.caption2.monospaced())
                                .foregroundStyle(BlueprintTheme.accentCyan)

                                if isSelected {
                                    Text("ACTIVE MISSION")
                                        .font(.caption2.monospaced().bold())
                                        .foregroundStyle(BlueprintTheme.okGreen)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .blueprintCard()
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isSelected ? BlueprintTheme.accentCyan : .clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
            }
            .background(BlueprintTheme.background)
            .navigationTitle("Missions")
        }
    }

    private func difficultyBadge(_ diff: Mission.Difficulty) -> some View {
        let color: Color = {
            switch diff {
            case .easy: return BlueprintTheme.okGreen
            case .medium: return BlueprintTheme.accentCyan
            case .hard: return BlueprintTheme.warnAmber
            case .expert: return BlueprintTheme.cpRed
            }
        }()
        return Text(diff.rawValue.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.2))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}
