import SwiftUI
import SwiftData
import UIKit
import RocketCore

struct SavedDesignsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \SavedDesignRecord.updatedAt, order: .reverse)
    private var savedRecords: [SavedDesignRecord]

    @State private var compareTarget: RocketDesign?
    @State private var importJSONText: String = ""
    @State private var showImportAlert: Bool = false
    @State private var importError: String?
    @State private var exportString: String = ""
    @State private var showExportSheet: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("Current Rocket") {
                    HStack {
                        TextField("Rocket Name", text: Binding(
                            get: { appState.activeDesign.name },
                            set: { newName in appState.mutateDesign { $0.name = newName } }
                        ))
                        .font(.headline)

                        Button("Save") {
                            appState.saveActiveDesign(context: modelContext)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.accentCyan)
                    }

                    HStack(spacing: 12) {
                        Button("Duplicate") {
                            appState.saveActiveDesign(context: modelContext, asNewCopy: true)
                        }
                        .buttonStyle(.bordered)

                        Button("Export JSON") {
                            exportString = (try? BlueprintCodec.encodeString(appState.activeDesign)) ?? ""
                            showExportSheet = true
                        }
                        .buttonStyle(.bordered)

                        Button("Import JSON") {
                            importJSONText = ""
                            importError = nil
                            showImportAlert = true
                        }
                        .buttonStyle(.bordered)
                    }
                    .font(.caption.bold())
                }
                .listRowBackground(BlueprintTheme.panel)

                if let other = compareTarget {
                    Section("Comparison: Active vs. \(other.name)") {
                        comparisonTable(active: appState.activeDesign, other: other)
                    }
                    .listRowBackground(BlueprintTheme.panel)
                }

                Section("Preset Rockets") {
                    ForEach([RocketDesign.sfsTwoStageOrbital, .sfsMoonLander, .orbitalFalcon, .lunarLander, .twoStageExplorer, .starterHopper], id: \.name) { preset in
                        let stats = StatsCalculator.calculate(
                            design: preset,
                            environment: appState.environment,
                            catalog: appState.catalog
                        )
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name).font(.subheadline.bold())
                                Text(String(
                                    format: "%d parts • %.0f kg • TWR %.2f • %d m/s",
                                    preset.parts.count, stats.wetMass, stats.launchTWR, Int(stats.totalDeltaV)
                                ))
                                .font(.caption2.monospaced())
                                .foregroundStyle(BlueprintTheme.textSecondary)
                            }
                            Spacer()
                            Button("Load") {
                                appState.mutateDesign { $0 = preset }
                                dismiss()
                            }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                            .tint(BlueprintTheme.okGreen)
                            .foregroundStyle(.black)
                        }
                    }
                }
                .listRowBackground(BlueprintTheme.panel)

                Section("Saved Hangar (\(savedRecords.count))") {
                    ForEach(savedRecords) { record in
                        if let design = record.design {
                            let stats = StatsCalculator.calculate(
                                design: design,
                                environment: appState.environment,
                                catalog: appState.catalog
                            )
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(design.name).font(.subheadline.bold())
                                    Text(String(
                                        format: "%d parts • %.0f kg • TWR %.2f • %d m/s • $%d",
                                        design.parts.count, stats.wetMass, stats.launchTWR, Int(stats.totalDeltaV), stats.totalCost
                                    ))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(BlueprintTheme.textSecondary)
                                }
                                Spacer()
                                Button("Compare") {
                                    compareTarget = (compareTarget?.id == design.id) ? nil : design
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)

                                Button("Load") {
                                    appState.mutateDesign { $0 = design }
                                    dismiss()
                                }
                                .font(.caption.bold())
                                .buttonStyle(.borderedProminent)
                                .tint(BlueprintTheme.accentCyan)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            modelContext.delete(savedRecords[index])
                        }
                        try? modelContext.save()
                    }
                }
                .listRowBackground(BlueprintTheme.panel)
            }
            .scrollContentBackground(.hidden)
            .background(BlueprintTheme.background)
            .navigationTitle("Hangar & Blueprints")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showExportSheet) {
                NavigationStack {
                    VStack(spacing: 12) {
                        TextEditor(text: .constant(exportString))
                            .font(.caption.monospaced())
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(BlueprintTheme.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        HStack {
                            Button("Copy JSON") {
                                UIPasteboard.general.string = exportString
                                HapticsManager.success()
                            }
                            .buttonStyle(.borderedProminent)

                            ShareLink(item: exportString, subject: Text(appState.activeDesign.name)) {
                                Label("Share Blueprint", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                    .background(BlueprintTheme.background)
                    .navigationTitle("Export Blueprint")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { showExportSheet = false }
                        }
                    }
                }
            }
            .sheet(isPresented: $showImportAlert) {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Paste a native or web-prototype JSON blueprint:")
                            .font(.caption)
                            .foregroundStyle(BlueprintTheme.textSecondary)

                        TextEditor(text: $importJSONText)
                            .font(.caption.monospaced())
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(BlueprintTheme.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        if let importError {
                            Text(importError)
                                .font(.caption.bold())
                                .foregroundStyle(BlueprintTheme.cpRed)
                        }

                        HStack {
                            Button("Paste Clipboard") {
                                importJSONText = UIPasteboard.general.string ?? ""
                            }
                            .buttonStyle(.bordered)

                            Spacer()

                            Button("Import Rocket") {
                                do {
                                    let decoded = try BlueprintCodec.decode(
                                        data: Data(importJSONText.utf8),
                                        catalog: appState.catalog
                                    )
                                    appState.mutateDesign { $0 = decoded }
                                    appState.saveActiveDesign(context: modelContext)
                                    showImportAlert = false
                                    dismiss()
                                } catch {
                                    importError = error.localizedDescription
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(BlueprintTheme.accentCyan)
                        }
                    }
                    .padding()
                    .background(BlueprintTheme.background)
                    .navigationTitle("Import Blueprint")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Cancel") { showImportAlert = false }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func comparisonTable(active: RocketDesign, other: RocketDesign) -> some View {
        let a = StatsCalculator.calculate(design: active, environment: appState.environment, catalog: appState.catalog)
        let b = StatsCalculator.calculate(design: other, environment: appState.environment, catalog: appState.catalog)

        VStack(spacing: 6) {
            compareRow("Metric", "Active", other.name, isHeader: true)
            compareRow("Wet Mass", "\(Int(a.wetMass)) kg", "\(Int(b.wetMass)) kg")
            compareRow("TWR", String(format: "%.2f", a.launchTWR), String(format: "%.2f", b.launchTWR))
            compareRow("Delta-V", "\(Int(a.totalDeltaV)) m/s", "\(Int(b.totalDeltaV)) m/s")
            compareRow("Margin", String(format: "%+.2f cal", a.stabilityMarginCalibers), String(format: "%+.2f cal", b.stabilityMarginCalibers))
            compareRow("Cost", "$\(a.totalCost)", "$\(b.totalCost)")
        }
    }

    private func compareRow(_ label: String, _ left: String, _ right: String, isHeader: Bool = false) -> some View {
        HStack {
            Text(label)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(isHeader ? BlueprintTheme.accentCyan : BlueprintTheme.textSecondary)
            Text(left)
                .frame(width: 86, alignment: .trailing)
            Text(right)
                .frame(width: 86, alignment: .trailing)
        }
        .font(isHeader ? .caption2.bold() : .caption2.monospaced())
    }
}
