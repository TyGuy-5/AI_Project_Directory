import SwiftUI
import RocketCore

struct DiagnosisView: View {
    @Environment(AppState.self) private var appState
    let record: FlightRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: severityIcon)
                    .font(.title2)
                    .foregroundStyle(severityColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(record.diagnosis.headline)
                        .font(.headline)
                        .foregroundStyle(BlueprintTheme.textPrimary)
                    Text(record.diagnosis.keyMetricSummary)
                        .font(.caption.monospaced())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                Spacer()
            }

            Text(record.diagnosis.explanation)
                .font(.subheadline)
                .foregroundStyle(BlueprintTheme.textPrimary)

            if !record.milestonesEarned.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MILESTONES EARNED (\(record.bodyDisplayName.uppercased()))")
                        .font(.caption2.monospaced().bold())
                        .foregroundStyle(BlueprintTheme.comYellow)
                    ForEach(record.milestonesEarned) { m in
                        HStack(spacing: 6) {
                            Image(systemName: "star.fill").font(.caption2).foregroundStyle(BlueprintTheme.comYellow)
                            Text("\(m.bodyId.rawValue.capitalized): \(m.kind.rawValue)")
                                .font(.caption2)
                                .foregroundStyle(BlueprintTheme.textPrimary)
                        }
                    }
                }
            }

            // One-tap suggested fixes with live before -> after preview
            if !record.diagnosis.suggestedFixes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ONE-TAP FIXES")
                        .font(.caption2.monospaced().bold())
                        .foregroundStyle(BlueprintTheme.accentCyan)

                    ForEach(record.diagnosis.suggestedFixes) { fix in
                        Button {
                            appState.applySuggestedFix(fix)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fix.buttonTitle)
                                        .font(.subheadline.bold())
                                    Text(fix.previewDetail)
                                        .font(.caption.monospaced())
                                        .opacity(0.85)
                                }
                                Spacer()
                                Image(systemName: "wand.and.stars")
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(BlueprintTheme.accentCyan)
                            .foregroundStyle(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Mission checklist evaluation if flown on a mission
            if let eval = record.missionEvaluation {
                Divider().background(BlueprintTheme.panelBorder)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(eval.passed ? "MISSION COMPLETE" : "MISSION OBJECTIVES")
                            .font(.caption.monospaced().bold())
                            .foregroundStyle(eval.passed ? BlueprintTheme.okGreen : BlueprintTheme.warnAmber)
                        Spacer()
                    }
                    ForEach(eval.checks) { check in
                        HStack {
                            Image(systemName: check.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(check.passed ? BlueprintTheme.okGreen : BlueprintTheme.cpRed)
                            Text(check.label).font(.caption)
                            Spacer()
                            Text(check.actual)
                                .font(.caption.monospaced())
                                .foregroundStyle(BlueprintTheme.textSecondary)
                        }
                    }
                }
            }
        }
        .blueprintCard()
    }

    private var severityColor: Color {
        switch record.diagnosis.severity {
        case .success: return BlueprintTheme.okGreen
        case .warning: return BlueprintTheme.warnAmber
        case .failure: return BlueprintTheme.cpRed
        }
    }

    private var severityIcon: String {
        switch record.diagnosis.severity {
        case .success: return "checkmark.seal.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .failure: return "xmark.octagon.fill"
        }
    }
}
