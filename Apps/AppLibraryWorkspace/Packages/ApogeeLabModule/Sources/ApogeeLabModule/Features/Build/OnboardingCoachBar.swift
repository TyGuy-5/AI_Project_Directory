import SwiftUI
import RocketCore

struct OnboardingCoachBar: View {
    @Environment(AppState.self) private var appState
    @AppStorage("apogee_onboarding_dismissed") private var isDismissed = false

    private var guidance: (step: String, message: String)? {
        guard !isDismissed, appState.activeMission?.id == "mission_1_hop" else { return nil }
        let stats = appState.currentStats

        if stats.warnings.contains(where: { $0.id == "no_engine" || $0.id == "low_twr" }) {
            return ("Step 1", "Add a stronger engine or reduce mass until Launch TWR is above 1.2.")
        }
        if stats.stabilityMarginCalibers < 0.5 {
            return ("Step 2", "Keep CoP below CoM (margin ≥ +0.5 cal) by placing fins near the tail.")
        }
        if appState.latestFlight == nil {
            return ("Step 3", "Pre-flight looks solid! Tap Pad to launch and break 1,000 m.")
        }
        if appState.latestFlight?.missionEvaluation?.passed == true {
            return nil
        }
        return ("Iterate", "Check the Report tab to see why the flight fell short, then tweak and relaunch.")
    }

    var body: some View {
        if let guidance {
            HStack(spacing: 10) {
                Text(guidance.step.uppercased())
                    .font(.caption2.monospaced().bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(BlueprintTheme.okGreen.opacity(0.22))
                    .foregroundStyle(BlueprintTheme.okGreen)
                    .clipShape(Capsule())

                Text(guidance.message)
                    .font(.caption)
                    .foregroundStyle(BlueprintTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                Button {
                    isDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                .accessibilityLabel("Dismiss tutorial tip")
            }
            .padding(10)
            .background(BlueprintTheme.panel.opacity(0.95))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(BlueprintTheme.okGreen.opacity(0.4), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
        }
    }
}
