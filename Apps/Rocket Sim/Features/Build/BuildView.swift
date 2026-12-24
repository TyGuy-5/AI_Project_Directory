import SwiftUI
import RocketCore

struct BuildView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var selectedPartId: UUID?
    @AppStorage("apogee_builder_3d_mode") private var is3DMode = false
    @State private var showTweakPopover = false
    @State private var showPartsSheet = false
    @State private var showStatsSheet = false
    @State private var showHangarSheet = false
    @State private var showClearConfirm = false
    @State private var showStagingDrawer = false
    @State private var trayCategory: PartCategory = .engine

    var body: some View {
        NavigationStack {
            Group {
                if sizeClass == .regular {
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
                    // iPhone: full canvas + non-blocking docked SFS Parts Strip (tap OR drag straight onto rocket!)
                    VStack(spacing: 0) {
                        ZStack(alignment: .bottom) {
                            HStack(spacing: 0) {
                                canvasView
                                if showStagingDrawer {
                                    StagingDrawerView(selectedPartId: $selectedPartId) {
                                        withAnimation(.snappy) { showStagingDrawer = false }
                                    }
                                    .frame(width: 210)
                                    .transition(.move(edge: .trailing))
                                }
                            }

                            VStack(spacing: 6) {
                                SelectedPartInspectorBar(
                                    selectedPartId: $selectedPartId,
                                    onOpenTweak: { showTweakPopover = true }
                                )
                                compactStatsPill
                            }
                            .padding(.bottom, 8)
                        }

                        compactSFSPartsDock
                    }
                }
            }
            .background(BlueprintTheme.background)
            .navigationTitle(appState.activeDesign.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { appState.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                        .disabled(!appState.canUndo)
                        .accessibilityLabel("Undo")

                    Button { appState.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                        .disabled(!appState.canRedo)
                        .accessibilityLabel("Redo")

                    Button {
                        showClearConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(appState.activeDesign.parts.isEmpty)
                    .accessibilityLabel("Clear Rocket")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Picker("View Mode", selection: $is3DMode) {
                        Text("2D").tag(false)
                        Text("3D").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 72)

                    if sizeClass != .regular {
                        Button {
                            withAnimation(.snappy) { showStagingDrawer.toggle() }
                        } label: {
                            Image(systemName: "square.stack.3d.up.fill")
                                .foregroundStyle(showStagingDrawer ? BlueprintTheme.comYellow : BlueprintTheme.accentCyan)
                        }
                        .accessibilityLabel("Toggle Staging Drawer")
                    }

                    Button { showHangarSheet = true } label: {
                        Image(systemName: "folder")
                    }
                    .accessibilityLabel("Open Hangar and Saved Designs")

                    Button {
                        appState.selectedTab = .launch
                    } label: {
                        let critCount = appState.currentStats.warnings.filter { $0.severity == .critical }.count
                        Label(critCount > 0 ? "\(critCount)!" : "Launch", systemImage: critCount > 0 ? "exclamationmark.triangle.fill" : "flame.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.currentStats.warnings.contains(where: { $0.severity == .critical }) ? BlueprintTheme.warnAmber : BlueprintTheme.okGreen)
                }
            }
            .confirmationDialog("Clear all parts from \(appState.activeDesign.name)?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear Rocket", role: .destructive) {
                    selectedPartId = nil
                    appState.clearDesign()
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showPartsSheet) {
                NavigationStack {
                    PartPalette()
                        .navigationTitle("Parts Catalog")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { Button("Done") { showPartsSheet = false } }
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
                            ToolbarItem(placement: .topBarTrailing) { Button("Done") { showStatsSheet = false } }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showHangarSheet) {
                SavedDesignsSheet()
            }
            .sheet(isPresented: $showTweakPopover) {
                if let id = selectedPartId {
                    PartTweakerSheet(partUUID: id)
                        .presentationDetents([.fraction(0.55), .large])
                }
            }
        }
    }

    @ViewBuilder
    private var canvasView: some View {
        if is3DMode {
            Rocket3DCanvas(selectedPartId: $selectedPartId)
        } else {
            BlueprintCanvas(selectedPartId: $selectedPartId, showTweakPopover: $showTweakPopover)
        }
    }

    private var compactStatsPill: some View {
        let stats = appState.currentStats
        return HStack(spacing: 12) {
            miniStat("MASS", String(format: "%.1ft", stats.wetMass / 1000.0), BlueprintTheme.textPrimary)
            miniStat("THR", String(format: "%.1ft", stats.launchThrust / 9800.0), BlueprintTheme.textPrimary)
            miniStat("TWR", String(format: "%.2f", stats.launchTWR), stats.launchTWR < 1.0 ? BlueprintTheme.cpRed : BlueprintTheme.okGreen)
            miniStat("Δv", "\(Int(stats.totalDeltaV))", BlueprintTheme.accentCyan)
            Button { showStatsSheet = true } label: {
                Image(systemName: "list.bullet.rectangle")
                    .font(.caption.bold())
                    .foregroundStyle(BlueprintTheme.accentCyan)
            }
            .accessibilityLabel("Open Specs & Stack")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(BlueprintTheme.panel.opacity(0.94))
        .overlay(Capsule().stroke(BlueprintTheme.panelBorder, lineWidth: 1))
        .clipShape(Capsule())
    }

    private func miniStat(_ label: String, _ val: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(label).font(.system(size: 7.5, weight: .bold, design: .monospaced)).foregroundStyle(BlueprintTheme.textSecondary)
            Text(val).font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
    }

    /// Docked non-blocking SFS-style Parts Strip: tap to add OR drag directly onto the Blueprint Canvas!
    private var compactSFSPartsDock: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(PartCategory.allCases) { cat in
                            Button {
                                trayCategory = cat
                            } label: {
                                Text(cat.displayName)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(trayCategory == cat ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                                    .foregroundStyle(trayCategory == cat ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.leading, 10)
                }

                Button {
                    showPartsSheet = true
                } label: {
                    Image(systemName: "rectangle.grid.2x2")
                        .font(.caption.bold())
                        .padding(7)
                        .background(BlueprintTheme.panel)
                        .foregroundStyle(BlueprintTheme.accentCyan)
                        .clipShape(Circle())
                }
                .padding(.trailing, 8)
                .accessibilityLabel("Expand full parts catalog")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.catalog.parts(in: trayCategory, challengeMode: appState.gameMode == .challenge)) { part in
                        Button {
                            appState.addPart(part, symmetry: 4)
                            selectedPartId = appState.activeDesign.parts.last?.id
                        } label: {
                            VStack(spacing: 3) {
                                SFSPartArt(
                                    placed: PlacedPart(partId: part.id, symmetry: 4),
                                    def: part,
                                    width: min(34, max(16, CGFloat(part.diameter * 11))),
                                    height: min(38, max(14, CGFloat(part.height * 10)))
                                )
                                .frame(height: 40)

                                Text(part.name)
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(BlueprintTheme.textPrimary)
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 4)
                            .background(BlueprintTheme.panel)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .draggable(part.id) {
                            SFSPartArt(
                                placed: PlacedPart(partId: part.id, symmetry: 4),
                                def: part,
                                width: min(44, max(22, CGFloat(part.diameter * 16))),
                                height: min(56, max(22, CGFloat(part.height * 14)))
                            )
                            .padding(6)
                            .background(BlueprintTheme.panel.opacity(0.95), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(.bottom, 6)
        }
        .padding(.top, 6)
        .background(Color(red: 0.03, green: 0.06, blue: 0.11))
        .overlay(Rectangle().fill(BlueprintTheme.panelBorder).frame(height: 1), alignment: .top)
    }
}
