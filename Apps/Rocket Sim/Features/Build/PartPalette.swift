import SwiftUI
import RocketCore

struct PartPalette: View {
    @Environment(AppState.self) private var appState
    @State private var selectedCategory: PartCategory = .engine
    @State private var finSymmetry: Int = 4

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PartCategory.allCases) { category in
                        Button {
                            selectedCategory = category
                        } label: {
                            Text(category.displayName)
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selectedCategory == category ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                                .foregroundStyle(selectedCategory == category ? .black : BlueprintTheme.textPrimary)
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 12)
            }

            if selectedCategory == .fin || selectedCategory == .command {
                HStack {
                    Text(selectedCategory == .fin ? "Fin Symmetry" : "RCS Symmetry")
                        .font(.caption.bold())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                    Spacer()
                    Picker("Symmetry", selection: $finSymmetry) {
                        Text("2x").tag(2)
                        Text("3x").tag(3)
                        Text("4x").tag(4)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
                .padding(.horizontal, 12)
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(appState.catalog.parts(in: selectedCategory)) { part in
                        Button {
                            appState.addPart(part, symmetry: finSymmetry)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(part.name)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(BlueprintTheme.textPrimary)
                                    Spacer()
                                    Text("$\(part.cost)")
                                        .font(.caption.monospaced().bold())
                                        .foregroundStyle(BlueprintTheme.comYellow)
                                }
                                Text(part.description)
                                    .font(.caption)
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                                    .multilineTextAlignment(.leading)
                                HStack(spacing: 10) {
                                    Text("Mass: \(Int(part.dryMass))kg")
                                    if part.fuelMass > 0 { Text("Fuel: \(Int(part.fuelMass))kg") }
                                    if part.thrust > 0 { Text("Thrust: \(Int(part.thrust / 1000))kN") }
                                    if part.gimbalDegrees > 0 { Text(String(format: "Gimbal ±%.0f°", part.gimbalDegrees)) }
                                    if part.controlTorque > 0 { Text("Torque: \(Int(part.controlTorque))N·m") }
                                    if part.rcsTorque > 0 { Text("RCS: \(Int(part.rcsTorque))N·m") }
                                    if part.safeLandingBonus > 0 { Text("+\(Int(part.safeLandingBonus))m/s land") }
                                    if part.heatTolerance > 0 { Text("\(Int(part.heatTolerance))K") }
                                    if part.chuteDragArea > 0 { Text("Drag: \(Int(part.chuteDragArea))m²") }
                                }
                                .font(.caption2.monospaced())
                                .foregroundStyle(BlueprintTheme.accentCyan)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .blueprintCard()
                        }
                        .buttonStyle(.plain)
                        .draggable(part.id) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(BlueprintTheme.accentCyan)
                                Text(part.name)
                                    .font(.caption.bold())
                                    .foregroundStyle(BlueprintTheme.textPrimary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BlueprintTheme.panel)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(BlueprintTheme.accentCyan, lineWidth: 1.5))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .padding(.top, 8)
        .background(BlueprintTheme.background)
    }
}