import SwiftUI
import RocketCore

struct BlueprintCanvas: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var selectedPartId: UUID?
    @State private var isDropTargeted = false
    @State private var showTweakPopover = false

    private let gridStep: CGFloat = 28

    var body: some View {
        let stats = appState.currentStats

        GeometryReader { geo in
            ZStack {
                BlueprintTheme.background

                // 2D Snapping Blueprint Grid + Center Symmetry Axis
                Canvas { context, size in
                    var path = Path()
                    stride(from: 0, through: size.width, by: gridStep).forEach { x in
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    stride(from: 0, through: size.height, by: gridStep).forEach { y in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(path, with: .color(BlueprintTheme.gridLine), lineWidth: 0.75)

                    var center = Path()
                    center.move(to: CGPoint(x: size.width / 2, y: 12))
                    center.addLine(to: CGPoint(x: size.width / 2, y: size.height - 12))
                    context.stroke(
                        center,
                        with: .color(appState.symmetryMirrorEnabled ? BlueprintTheme.comYellow.opacity(0.65) : BlueprintTheme.accentCyan.opacity(0.28)),
                        style: StrokeStyle(lineWidth: appState.symmetryMirrorEnabled ? 1.8 : 1.0, dash: [6, 4])
                    )
                }

                if appState.activeDesign.parts.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "plus.square.dashed")
                            .font(.system(size: 40))
                            .foregroundStyle(BlueprintTheme.accentCyan)
                        Text("Tap a part to assemble your rocket")
                            .font(.headline)
                            .foregroundStyle(BlueprintTheme.textSecondary)
                    }
                } else {
                    rocketBlueprintDrawing(in: geo.size, stats: stats)
                }

                // Top Floating Overlay: CoM/CoP Stability + Symmetry Toggle + Warnings
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 10) {
                            Label("CoM", systemImage: "circle.fill")
                                .foregroundStyle(BlueprintTheme.comYellow)
                            Label("CoP", systemImage: "target")
                                .foregroundStyle(BlueprintTheme.cpRed)
                            Text(String(format: "%+.2f cal", stats.stabilityMarginCalibers))
                                .foregroundStyle(marginColor(stats.stabilityMarginCalibers))
                        }
                        .font(.caption2.monospaced().bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BlueprintTheme.panel.opacity(0.92))
                        .clipShape(Capsule())

                        Spacer()

                        Button {
                            appState.symmetryMirrorEnabled.toggle()
                        } label: {
                            Label("Symmetry", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                .font(.caption2.bold())
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(appState.symmetryMirrorEnabled ? BlueprintTheme.comYellow : BlueprintTheme.panel.opacity(0.92))
                                .foregroundStyle(appState.symmetryMirrorEnabled ? .black : BlueprintTheme.textPrimary)
                                .clipShape(Capsule())
                        }
                    }

                    if let firstWarn = stats.warnings.first {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text("\(firstWarn.title): \(firstWarn.detail)")
                                .lineLimit(1)
                        }
                        .font(.caption2.bold())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(firstWarn.severity == .critical ? BlueprintTheme.cpRed : BlueprintTheme.warnAmber)
                        .clipShape(Capsule())
                    }

                    OnboardingCoachBar()
                    Spacer()

                    // SFS Live Bottom Readout: Mass (t), Thrust (t), TWR, Total Delta-V
                    HStack {
                        Spacer()
                        HStack(spacing: 14) {
                            statTag("MASS", String(format: "%.1f t", stats.wetMass / 1000.0))
                            statTag("THRUST", String(format: "%.1f t", stats.launchThrust / 9800.0))
                            statTag("TWR", String(format: "%.2f", stats.launchTWR), highlight: stats.launchTWR < 1.0 ? BlueprintTheme.cpRed : BlueprintTheme.okGreen)
                            statTag("Δv", "\(Int(stats.totalDeltaV)) m/s", highlight: BlueprintTheme.accentCyan)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(BlueprintTheme.panel.opacity(0.94))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        Spacer()
                    }
                    .padding(.bottom, selectedPartId != nil ? (sizeClass == .compact ? 174 : 76) : (sizeClass == .compact ? 104 : 12))
                }
                .padding(12)

                // Bottom Touch-First Inspector Bar (with Tweak trigger!)
                VStack {
                    Spacer()
                    if selectedPartId != nil {
                        VStack(spacing: 6) {
                            HStack {
                                Spacer()
                                Button {
                                    showTweakPopover = true
                                } label: {
                                    Label("Tweak Part (Skin / Fuel / Grid X)", systemImage: "slider.horizontal.3")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(BlueprintTheme.accentCyan)
                                        .foregroundStyle(.black)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 14)
                            SelectedPartInspectorBar(selectedPartId: $selectedPartId)
                        }
                        .padding(.bottom, sizeClass == .compact ? 106 : 12)
                    }
                }

                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(BlueprintTheme.accentCyan, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                        .padding(6)
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: String.self) { items, location in
                guard let partId = items.first,
                      let def = appState.catalog.part(id: partId) else { return false }
                let totalMeters = max(stats.totalHeight, 2.0)
                let usableHeight = max(160, geo.size.height - 170)
                let pxPerMeter = min(44.0, usableHeight / totalMeters)
                let topY = (geo.size.height - totalMeters * pxPerMeter) * 0.46
                let layouts = partLayouts(pxPerMeter: pxPerMeter, topY: topY)
                let insertIdx = layouts.firstIndex(where: { location.y < $0.midY }) ?? appState.activeDesign.parts.count
                let gridX = Int(((location.x - geo.size.width * 0.5) / max(1, pxPerMeter * 0.5)).rounded())
                let clampedX = abs(gridX) <= 1 ? 0 : max(-8, min(8, gridX))
                appState.addPart(def, at: insertIdx, gridX: clampedX)
                selectedPartId = appState.activeDesign.parts[min(insertIdx, max(0, appState.activeDesign.parts.count - 1))].id
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
        }
        .sheet(isPresented: $showTweakPopover) {
            if let id = selectedPartId {
                PartTweakerSheet(partUUID: id)
                    .presentationDetents([.fraction(0.55), .large])
            }
        }
        .rocketAccessibilitySummary(design: appState.activeDesign, stats: stats)
    }

    @ViewBuilder
    private func rocketBlueprintDrawing(in size: CGSize, stats: RocketStats) -> some View {
        let totalMeters = max(stats.totalHeight, 2.0)
        let usableHeight = max(150, size.height - 200)
        let pxPerMeter = min(42.0, usableHeight / totalMeters)
        let refBodyWidth = stats.referenceDiameter * pxPerMeter
        let topY = (size.height - totalMeters * pxPerMeter) * 0.44
        let centerX = size.width * 0.5

        ZStack {
            // Stacked + side-mounted parts reflecting 2D gridX, skins, fuel fill %, and 3D offsets
            ForEach(Array(partLayouts(pxPerMeter: pxPerMeter, topY: topY).enumerated()), id: \.element.placed.id) { index, layout in
                let isOffAxisEngine = layout.def.category == .engine && layout.placed.gridX == 0 && hypot(layout.placed.offsetX, layout.placed.offsetZ) > 0.08
                let isDetached = hypot(layout.placed.offsetX, layout.placed.offsetZ) > stats.referenceDiameter * 0.75 || abs(layout.placed.offsetY) > 0.45
                let w = max(10, layout.def.diameter * pxPerMeter)
                let gridOffsetX = CGFloat(layout.placed.gridX) * (pxPerMeter * 0.5)
                partGraphic(
                    placed: layout.placed,
                    def: layout.def,
                    width: w,
                    height: layout.heightPx,
                    isSelected: selectedPartId == layout.placed.id,
                    hasWarning: isOffAxisEngine || isDetached
                )
                .position(
                    x: centerX + gridOffsetX + CGFloat(layout.placed.offsetX) * pxPerMeter,
                    y: layout.midY - CGFloat(layout.placed.offsetY) * pxPerMeter
                )
                .onTapGesture {
                    if selectedPartId == layout.placed.id {
                        showTweakPopover = true
                    } else {
                        selectedPartId = layout.placed.id
                    }
                    HapticsManager.partSnap()
                }
                .accessibilityLabel("\(layout.def.name), slot \(index + 1)")
                .accessibilityHint("Tap to select, tap again to tweak skin, fuel, and grid offset")
            }

            // Height dimension ruler on the left
            let rulerX = max(24, centerX - refBodyWidth * 1.4 - 28)
            Path { p in
                p.move(to: CGPoint(x: rulerX, y: topY))
                p.addLine(to: CGPoint(x: rulerX, y: topY + totalMeters * pxPerMeter))
                p.move(to: CGPoint(x: rulerX - 5, y: topY))
                p.addLine(to: CGPoint(x: rulerX + 5, y: topY))
                p.move(to: CGPoint(x: rulerX - 5, y: topY + totalMeters * pxPerMeter))
                p.addLine(to: CGPoint(x: rulerX + 5, y: topY + totalMeters * pxPerMeter))
            }
            .stroke(BlueprintTheme.textSecondary.opacity(0.55), lineWidth: 1)
            Text(String(format: "%.1fm", stats.totalHeight))
                .font(.caption2.monospaced().bold())
                .foregroundStyle(BlueprintTheme.textSecondary)
                .position(x: rulerX, y: topY - 12)

            // CoM Marker (directly on centerline + dashed leader line to right label)
            let comY = topY + stats.centerOfMassWet * pxPerMeter
            let comLabelX = min(size.width - 36, centerX + refBodyWidth * 0.7 + 34)
            Path { p in
                p.move(to: CGPoint(x: centerX + 7, y: comY))
                p.addLine(to: CGPoint(x: comLabelX - 18, y: comY))
            }
            .stroke(BlueprintTheme.comYellow.opacity(0.85), style: StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
            Circle()
                .fill(BlueprintTheme.comYellow)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(.black, lineWidth: 2))
                .position(x: centerX, y: comY)
            Text("CoM")
                .font(.caption2.monospaced().bold())
                .foregroundStyle(BlueprintTheme.comYellow)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.92))
                .clipShape(Capsule())
                .position(x: comLabelX + 4, y: comY)

            // CoP Marker (directly on centerline + dashed leader line to left label)
            let cpY = topY + stats.centerOfPressure * pxPerMeter
            let cpLabelX = max(36, centerX - refBodyWidth * 0.7 - 34)
            Path { p in
                p.move(to: CGPoint(x: centerX - 8, y: cpY))
                p.addLine(to: CGPoint(x: cpLabelX + 18, y: cpY))
            }
            .stroke(BlueprintTheme.cpRed.opacity(0.85), style: StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
            Image(systemName: "target")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(BlueprintTheme.cpRed)
                .position(x: centerX, y: cpY)
            Text("CoP")
                .font(.caption2.monospaced().bold())
                .foregroundStyle(BlueprintTheme.cpRed)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.92))
                .clipShape(Capsule())
                .position(x: cpLabelX - 4, y: cpY)
        }
    }

    private struct PartLayout {
        let placed: PlacedPart
        let def: PartDefinition
        let midY: CGFloat
        let heightPx: CGFloat
    }

    private func partLayouts(pxPerMeter: CGFloat, topY: CGFloat) -> [PartLayout] {
        var cursor = topY
        return appState.activeDesign.parts.compactMap { placed in
            guard let def = appState.catalog.part(id: placed.partId) else { return nil }
            let hPx = max(12, def.height * pxPerMeter)
            let midY: CGFloat
            if placed.gridX == 0 {
                midY = cursor + hPx * 0.5
                cursor += hPx
            } else {
                midY = topY + CGFloat(placed.gridY) * (pxPerMeter * 0.5) + hPx * 0.5
            }
            return PartLayout(placed: placed, def: def, midY: midY, heightPx: hPx)
        }
    }

    @ViewBuilder
    private func partGraphic(placed: PlacedPart, def: PartDefinition, width: CGFloat, height: CGFloat, isSelected: Bool, hasWarning: Bool = false) -> some View {
        let strokeColor = hasWarning ? BlueprintTheme.cpRed : (isSelected ? BlueprintTheme.comYellow : BlueprintTheme.accentCyan)
        let tankFill = skinColor(placed.skin)

        switch def.category {
        case .nose:
            NoseShape()
                .fill(tankFill.opacity(0.85))
                .overlay(NoseShape().stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                .frame(width: width, height: height)

        case .command:
            if def.id == "pod_capsule" || def.id == "capsule_mk1" {
                CapsulePodShape()
                    .fill(tankFill.opacity(0.92))
                    .overlay(CapsulePodShape().stroke(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.textPrimary, lineWidth: isSelected ? 2.5 : 1.6))
                    .overlay(Image(systemName: "person.fill").font(.system(size: 8)).foregroundStyle(BlueprintTheme.accentCyan).offset(y: 2))
                    .frame(width: width * 1.05, height: height)
            } else if def.isRCS {
                ZStack {
                    Rectangle()
                        .fill(BlueprintTheme.panel)
                        .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                        .frame(width: width, height: height)
                    Text(placed.symmetry > 1 ? "RCS \(placed.symmetry)x" : "RCS")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundStyle(BlueprintTheme.accentCyan)
                }
            } else {
                RoundedRectangle(cornerRadius: 2)
                    .fill(BlueprintTheme.accentCyan.opacity(0.22))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                    .overlay(Image(systemName: def.id == "probe_core" ? "cpu" : "gyroscope").font(.system(size: 9)).foregroundStyle(BlueprintTheme.accentCyan))
                    .frame(width: width, height: height)
            }

        case .landing:
            if def.isRoverWheel {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(white: 0.25))
                    .overlay(Circle().stroke(BlueprintTheme.comYellow, lineWidth: 2).padding(2))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.2))
                    .frame(width: width, height: height)
            } else {
                ZStack {
                    Rectangle()
                        .fill(BlueprintTheme.panel)
                        .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                        .frame(width: width, height: height)
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(placed.preDeployed ? BlueprintTheme.okGreen : BlueprintTheme.warnAmber)
                }
            }

        case .staging:
            Rectangle()
                .fill(BlueprintTheme.comYellow.opacity(0.55))
                .overlay(Rectangle().stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.4))
                .overlay(Text("DOCK").font(.system(size: 6, weight: .bold, design: .monospaced)).foregroundStyle(.black))
                .frame(width: width, height: height)

        case .utility:
            if def.isHeatShield {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.orange.opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.cpRed, lineWidth: isSelected ? 2.5 : 1.5))
                    .frame(width: width * 1.08, height: height)
            } else if def.isFairing {
                NoseShape()
                    .fill(tankFill.opacity(0.45))
                    .overlay(NoseShape().stroke(strokeColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))
                    .frame(width: width * 1.05, height: height)
            } else {
                ZStack {
                    Rectangle()
                        .fill(BlueprintTheme.panel)
                        .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                        .frame(width: width, height: height)
                    HStack(spacing: width + 2) {
                        Rectangle().fill(Color.blue.opacity(0.8)).frame(width: width * 0.55, height: height * 0.65)
                        Rectangle().fill(Color.blue.opacity(0.8)).frame(width: width * 0.55, height: height * 0.65)
                    }
                }
            }

        case .chute:
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.orange.opacity(0.28))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(isSelected ? BlueprintTheme.comYellow : Color.orange, lineWidth: isSelected ? 2.5 : 1.5))
                .overlay(Image(systemName: "umbrella.fill").font(.caption2).foregroundStyle(.orange))
                .frame(width: width, height: height)

        case .tank:
            RoundedRectangle(cornerRadius: 3)
                .fill(tankFill.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                .overlay(
                    Text("\(Int(placed.fuelFillPercent * 100))%")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(placed.skin == .black ? .white : .black.opacity(0.85))
                )
                .frame(width: width, height: height)

        case .decoupler:
            Rectangle()
                .fill(BlueprintTheme.comYellow.opacity(0.32))
                .overlay(Rectangle().stroke(BlueprintTheme.comYellow, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2])))
                .frame(width: width * 1.04, height: height)

        case .fin:
            ZStack {
                Rectangle()
                    .fill(BlueprintTheme.panel)
                    .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                    .frame(width: width, height: height)
                HStack(spacing: width) {
                    FinShape(isLeft: true)
                        .fill(BlueprintTheme.accentCyan.opacity(0.3))
                        .overlay(FinShape(isLeft: true).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                        .frame(width: width * 0.65, height: height)
                    FinShape(isLeft: false)
                        .fill(BlueprintTheme.accentCyan.opacity(0.3))
                        .overlay(FinShape(isLeft: false).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                        .frame(width: width * 0.65, height: height)
                }
                Text("\(placed.symmetry)x")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(BlueprintTheme.accentCyan)
            }

        case .engine:
            EngineNozzleShape()
                .fill(def.isSolidBooster ? Color.orange.opacity(0.45) : (placed.engineEnabled ? Color.gray.opacity(0.65) : Color.red.opacity(0.35)))
                .overlay(EngineNozzleShape().stroke(isSelected ? BlueprintTheme.comYellow : Color.white.opacity(0.85), lineWidth: isSelected ? 2.5 : 1.5))
                .frame(width: width * 0.86, height: height)
        }
    }

    private func skinColor(_ skin: PartSkin) -> Color {
        switch skin {
        case .standard: return Color(white: 0.86)
        case .metallic: return Color(red: 0.72, green: 0.78, blue: 0.84)
        case .orange:   return Color(red: 0.88, green: 0.45, blue: 0.16)
        case .black:    return Color(white: 0.22)
        case .striped:  return Color(red: 0.75, green: 0.86, blue: 0.94)
        }
    }

    private func statTag(_ label: String, _ value: String, highlight: Color = BlueprintTheme.textPrimary) -> some View {
        VStack(spacing: 1) {
            Text(label).font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(BlueprintTheme.textSecondary)
            Text(value).font(.caption2.monospaced().bold()).foregroundStyle(highlight)
        }
    }

    private func marginColor(_ margin: Double) -> Color {
        if margin < 0.0 { return BlueprintTheme.cpRed }
        if margin < 0.5 { return BlueprintTheme.warnAmber }
        return BlueprintTheme.okGreen
    }
}

/// Pre-flight part tweaking sheet (Fuel %, Skin, Symmetry, Lateral Grid X, Engine Armed, Pre-Deployed, Delete)
private struct PartTweakerSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let partUUID: UUID

    var body: some View {
        NavigationStack {
            if let idx = appState.activeDesign.parts.firstIndex(where: { $0.id == partUUID }),
               let def = appState.catalog.part(id: appState.activeDesign.parts[idx].partId) {
                Form {
                    Section(def.name) {
                        if def.fuelMass > 0 {
                            VStack(alignment: .leading) {
                                Text("Fuel Fill: \(Int(appState.activeDesign.parts[idx].fuelFillPercent * 100))%")
                                Slider(value: Binding(
                                    get: { appState.activeDesign.parts[idx].fuelFillPercent },
                                    set: { val in appState.mutateDesign { $0.parts[idx].fuelFillPercent = val } }
                                ), in: 0...1, step: 0.05)
                            }
                        }

                        Picker("Skin", selection: Binding(
                            get: { appState.activeDesign.parts[idx].skin },
                            set: { val in appState.mutateDesign { $0.parts[idx].skin = val } }
                        )) {
                            ForEach(PartSkin.allCases) { Text($0.rawValue).tag($0) }
                        }

                        Stepper("Lateral Grid X: \(appState.activeDesign.parts[idx].gridX)", value: Binding(
                            get: { appState.activeDesign.parts[idx].gridX },
                            set: { val in appState.mutateDesign { $0.parts[idx].gridX = val } }
                        ), in: -8...8)

                        if def.finSpan > 0 || def.id == "rcs_block" {
                            Picker("Symmetry", selection: Binding(
                                get: { appState.activeDesign.parts[idx].symmetry },
                                set: { val in appState.mutateDesign { $0.parts[idx].symmetry = val } }
                            )) {
                                Text("2x").tag(2); Text("3x").tag(3); Text("4x").tag(4)
                            }
                            .pickerStyle(.segmented)
                        }

                        if def.category == .engine && !def.isRCS {
                            Toggle("Engine Armed at Launch", isOn: Binding(
                                get: { appState.activeDesign.parts[idx].engineEnabled },
                                set: { val in appState.mutateDesign { $0.parts[idx].engineEnabled = val } }
                            ))
                        }

                        if def.isLandingLeg || def.id == "solar_panel" {
                            Toggle("Pre-Deployed", isOn: Binding(
                                get: { appState.activeDesign.parts[idx].preDeployed },
                                set: { val in appState.mutateDesign { $0.parts[idx].preDeployed = val } }
                            ))
                        }
                    }

                    Section {
                        Button("Remove Part", role: .destructive) {
                            appState.removePart(id: partUUID)
                            dismiss()
                        }
                    }
                }
                .navigationTitle("Tweak Part")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            }
        }
    }
}

private struct NoseShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.midY * 0.7))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.midY * 0.7))
        p.closeSubpath()
        return p
    }
}

private struct CapsulePodShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.25, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct FinShape: Shape {
    let isLeft: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isLeft {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY * 0.75))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.75))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

private struct EngineNozzleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.25, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
