import SwiftUI
import RocketCore

struct BuildView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var selectedPartId: UUID?
    @AppStorage("apogee_builder_3d_mode") private var is3DMode = true
    @State private var showPartsSheet = false
    @State private var showStatsSheet = false
    @State private var showHangarSheet = false

    var body: some View {
        NavigationStack {
            Group {
                if sizeClass == .regular {
                    // iPad 3-column layout: Palette | Blueprint / 3D XYZ | Stats
                    HStack(spacing: 0) {
                        PartPalette()
                            .frame(width: 280)
                        Divider().background(BlueprintTheme.panelBorder)
                        canvasView
                            .frame(maxWidth: .infinity)
                        Divider().background(BlueprintTheme.panelBorder)
                        StatsPanel(selectedPartId: $selectedPartId)
                            .frame(width: 300)
                    }
                } else {
                    // iPhone layout: full-screen canvas + quick bottom bar to sheets
                    ZStack(alignment: .bottom) {
                        canvasView

                        compactBottomControls
                    }
                }
            }
            .background(BlueprintTheme.background)
            .navigationTitle(appState.activeDesign.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { appState.undo() } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(!appState.canUndo)
                    .accessibilityLabel("Undo")

                    Button { appState.redo() } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(!appState.canRedo)
                    .accessibilityLabel("Redo")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Picker("View Mode", selection: $is3DMode) {
                        Text("2D").tag(false)
                        Text("3D").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 82)
                    .accessibilityLabel("Switch between 2D blueprint and 3D XYZ builder")

                    Button {
                        showHangarSheet = true
                    } label: {
                        Image(systemName: "folder")
                    }
                    .accessibilityLabel("Open Hangar and Saved Designs")

                    Button {
                        appState.selectedTab = .launch
                    } label: {
                        let critCount = appState.currentStats.warnings.filter { $0.severity == .critical }.count
                        Label(critCount > 0 ? "Pad (\(critCount)!)" : "Pad", systemImage: critCount > 0 ? "exclamationmark.triangle.fill" : "flame.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.currentStats.warnings.contains(where: { $0.severity == .critical }) ? BlueprintTheme.warnAmber : BlueprintTheme.okGreen)
                }
            }
            .sheet(isPresented: $showPartsSheet) {
                NavigationStack {
                    PartPalette()
                        .navigationTitle("Parts Catalog")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { showPartsSheet = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showStatsSheet) {
                NavigationStack {
                    StatsPanel(selectedPartId: $selectedPartId)
                        .navigationTitle("Specs & Stack")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { showStatsSheet = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showHangarSheet) {
                SavedDesignsSheet()
            }
        }
    }

    @ViewBuilder
    private var canvasView: some View {
        if is3DMode {
            Rocket3DCanvas(selectedPartId: $selectedPartId)
        } else {
            BlueprintCanvas(selectedPartId: $selectedPartId)
        }
    }

    private var compactBottomControls: some View {
        let stats = appState.currentStats
        return VStack(spacing: 8) {
            if let mission = appState.activeMission {
                Text("Mission: \(mission.title)")
                    .font(.caption2.bold())
                    .foregroundStyle(BlueprintTheme.accentCyan)
            }

            HStack(spacing: 10) {
                Button {
                    showPartsSheet = true
                } label: {
                    Label("Parts", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(BlueprintTheme.accentCyan)
                .foregroundStyle(.black)

                Button {
                    showStatsSheet = true
                } label: {
                    Label(
                        String(format: "TWR %.2f • %dΔv", stats.launchTWR, Int(stats.totalDeltaV)),
                        systemImage: "gauge.medium"
                    )
                    .font(.caption.monospaced().bold())
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(stats.warnings.contains(where: { $0.severity == .critical }) ? BlueprintTheme.cpRed : BlueprintTheme.textPrimary)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(BlueprintTheme.panelBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}
