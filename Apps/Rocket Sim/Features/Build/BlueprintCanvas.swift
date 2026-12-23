import SwiftUI
import RocketCore

struct BlueprintCanvas: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var selectedPartId: UUID?
    @State private var isDropTargeted = false

    var body: some View {
        let stats = appState.currentStats

        GeometryReader { geo in
            ZStack {
                BlueprintTheme.background

                // Blueprint coordinate grid
                Canvas { context, size in
                    let spacing: CGFloat = 28
                    var path = Path()
                    stride(from: 0, through: size.width, by: spacing).forEach { x in
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    stride(from: 0, through: size.height, by: spacing).forEach { y in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(path, with: .color(BlueprintTheme.gridLine), lineWidth: 0.75)

                    // Centerline
                    var center = Path()
                    center.move(to: CGPoint(x: size.width / 2, y: 12))
                    center.addLine(to: CGPoint(x: size.width / 2, y: size.height - 12))
                    context.stroke(
                        center,
                        with: .color(BlueprintTheme.accentCyan.opacity(0.25)),
                        style: StrokeStyle(lineWidth: 1, dash: [6, 4])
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

                // Floating CoM / CoP Legend + Mission 1 Onboarding
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        HStack(spacing: 12) {
                            Label("CoM", systemImage: "circle.fill")
                                .foregroundStyle(BlueprintTheme.comYellow)
                            Label("CoP", systemImage: "target")
                                .foregroundStyle(BlueprintTheme.cpRed)
                            Text(String(format: "Margin: %+.2f cal", stats.stabilityMarginCalibers))
                                .foregroundStyle(marginColor(stats.stabilityMarginCalibers))
                        }
                        .font(.caption.monospaced().bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BlueprintTheme.panel.opacity(0.9))
                        .clipShape(Capsule())
                        Spacer()
                    }
                    OnboardingCoachBar()
                    Spacer()
                }
                .padding(12)

                // Bottom Touch-First Inspector Bar
                VStack {
                    Spacer()
                    SelectedPartInspectorBar(selectedPartId: $selectedPartId)
                        .padding(.bottom, sizeClass == .compact ? 110 : 14)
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
                let usableHeight = max(160, geo.size.height - 110)
                let pxPerMeter = min(46.0, usableHeight / totalMeters)
                let topY = (geo.size.height - totalMeters * pxPerMeter) * 0.5
                let layouts = partLayouts(pxPerMeter: pxPerMeter, topY: topY)
                let insertIdx = layouts.firstIndex(where: { location.y < $0.midY }) ?? appState.activeDesign.parts.count
                appState.addPart(def, at: insertIdx)
                selectedPartId = appState.activeDesign.parts[min(insertIdx, max(0, appState.activeDesign.parts.count - 1))].id
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
        }
        .rocketAccessibilitySummary(design: appState.activeDesign, stats: stats)
    }

    @ViewBuilder
    private func rocketBlueprintDrawing(in size: CGSize, stats: RocketStats) -> some View {
        let totalMeters = max(stats.totalHeight, 2.0)
        let usableHeight = max(160, size.height - 110)
        let pxPerMeter = min(46.0, usableHeight / totalMeters)
        let bodyWidth = stats.referenceDiameter * pxPerMeter
        let topY = (size.height - totalMeters * pxPerMeter) * 0.5
        let centerX = size.width * 0.5

        ZStack {
            // Render stacked parts (reflecting 3D X/Y offset & warning tint)
            ForEach(Array(partLayouts(pxPerMeter: pxPerMeter, topY: topY).enumerated()), id: \.element.placed.id) { index, layout in
                let isOffAxisEngine = layout.def.category == .engine && hypot(layout.placed.offsetX, layout.placed.offsetZ) > 0.08
                let isDetached = hypot(layout.placed.offsetX, layout.placed.offsetZ) > stats.referenceDiameter * 0.75 || abs(layout.placed.offsetY) > 0.45
                partGraphic(
                    placed: layout.placed,
                    def: layout.def,
                    width: bodyWidth,
                    height: layout.heightPx,
                    isSelected: selectedPartId == layout.placed.id,
                    hasWarning: isOffAxisEngine || isDetached
                )
                .position(
                    x: centerX + CGFloat(layout.placed.offsetX) * pxPerMeter,
                    y: layout.midY - CGFloat(layout.placed.offsetY) * pxPerMeter
                )
                .onTapGesture {
                    selectedPartId = (selectedPartId == layout.placed.id) ? nil : layout.placed.id
                    HapticsManager.partSnap()
                }
                .accessibilityLabel("\(layout.def.name), slot \(index + 1)")
                .accessibilityHint("Double tap to select, reorder, or remove")
            }

            // Height dimension ruler on the left edge of the rocket
            let rulerX = max(28, centerX - bodyWidth * 1.9 - 22)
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

            // CoM Marker (Yellow dot directly on centerline + dashed leader line to side label)
            let comY = topY + stats.centerOfMassWet * pxPerMeter
            let comLabelX = centerX + bodyWidth * 0.7 + 28
            Path { p in
                p.move(to: CGPoint(x: centerX + 7, y: comY))
                p.addLine(to: CGPoint(x: comLabelX - 16, y: comY))
            }
            .stroke(
                BlueprintTheme.comYellow.opacity(0.85),
                style: StrokeStyle(lineWidth: 1.25, dash: [4, 3])
            )
            Circle()
                .fill(BlueprintTheme.comYellow)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(.black, lineWidth: 2))
                .position(x: centerX, y: comY)
            Text("CoM")
                .font(.caption2.monospaced().bold())
                .foregroundStyle(BlueprintTheme.comYellow)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.9))
                .clipShape(Capsule())
                .position(x: comLabelX + 4, y: comY)

            // CoP Marker (Red target directly on centerline + dashed leader line to side label)
            let cpY = topY + stats.centerOfPressure * pxPerMeter
            let cpLabelX = centerX - bodyWidth * 0.7 - 28
            Path { p in
                p.move(to: CGPoint(x: centerX - 8, y: cpY))
                p.addLine(to: CGPoint(x: cpLabelX + 16, y: cpY))
            }
            .stroke(
                BlueprintTheme.cpRed.opacity(0.85),
                style: StrokeStyle(lineWidth: 1.25, dash: [4, 3])
            )
            Image(systemName: "target")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(BlueprintTheme.cpRed)
                .position(x: centerX, y: cpY)
            Text("CoP")
                .font(.caption2.monospaced().bold())
                .foregroundStyle(BlueprintTheme.cpRed)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.9))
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
            let hPx = max(16, def.height * pxPerMeter)
            let midY = cursor + hPx * 0.5
            cursor += hPx
            return PartLayout(placed: placed, def: def, midY: midY, heightPx: hPx)
        }
    }

    @ViewBuilder
    private func partGraphic(placed: PlacedPart, def: PartDefinition, width: CGFloat, height: CGFloat, isSelected: Bool, hasWarning: Bool = false) -> some View {
        let strokeColor = hasWarning ? BlueprintTheme.cpRed : (isSelected ? BlueprintTheme.comYellow : BlueprintTheme.accentCyan)

        switch def.category {
        case .nose:
            NoseShape()
                .fill(BlueprintTheme.panel)
                .overlay(NoseShape().stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                .frame(width: width, height: height)

        case .command:
            if def.id == "pod_capsule" {
                CapsulePodShape()
                    .fill(BlueprintTheme.panel)
                    .overlay(CapsulePodShape().stroke(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.textPrimary, lineWidth: isSelected ? 2.5 : 1.6))
                    .overlay(Image(systemName: "person.fill").font(.system(size: 8)).foregroundStyle(BlueprintTheme.accentCyan).offset(y: 2))
                    .frame(width: width * 1.1, height: height)
            } else if def.id == "rcs_block" {
                ZStack {
                    Rectangle()
                        .fill(BlueprintTheme.panel)
                        .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                        .frame(width: width, height: height)
                    HStack(spacing: width + 4) {
                        Rectangle().fill(BlueprintTheme.textPrimary).frame(width: 6, height: height * 0.55)
                        Rectangle().fill(BlueprintTheme.textPrimary).frame(width: 6, height: height * 0.55)
                    }
                    Text("RCS \(placed.symmetry)x")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundStyle(BlueprintTheme.accentCyan)
                }
            } else {
                RoundedRectangle(cornerRadius: 2)
                    .fill(BlueprintTheme.accentCyan.opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                    .overlay(Image(systemName: "gyroscope").font(.system(size: 9)).foregroundStyle(BlueprintTheme.accentCyan))
                    .frame(width: width, height: height)
            }

        case .landing:
            ZStack {
                Rectangle()
                    .fill(BlueprintTheme.panel)
                    .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                    .frame(width: width, height: height)
                HStack(spacing: width * 0.8) {
                    Path { p in
                        p.move(to: CGPoint(x: 10, y: 0))
                        p.addLine(to: CGPoint(x: 0, y: height))
                    }
                    .stroke(BlueprintTheme.warnAmber, lineWidth: 2.5)
                    .frame(width: 10, height: height)
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 0))
                        p.addLine(to: CGPoint(x: 10, y: height))
                    }
                    .stroke(BlueprintTheme.warnAmber, lineWidth: 2.5)
                    .frame(width: 10, height: height)
                }
            }

        case .utility:
            if def.id == "heat_shield" {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.orange.opacity(0.45))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(isSelected ? BlueprintTheme.comYellow : BlueprintTheme.cpRed, lineWidth: isSelected ? 2.5 : 1.5))
                    .frame(width: width * 1.12, height: height)
            } else {
                ZStack {
                    Rectangle()
                        .fill(BlueprintTheme.panel)
                        .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                        .frame(width: width, height: height)
                    HStack(spacing: width + 2) {
                        Rectangle().fill(Color.blue.opacity(0.75)).overlay(Rectangle().stroke(BlueprintTheme.accentCyan, lineWidth: 0.8)).frame(width: width * 0.55, height: height * 0.65)
                        Rectangle().fill(Color.blue.opacity(0.75)).overlay(Rectangle().stroke(BlueprintTheme.accentCyan, lineWidth: 0.8)).frame(width: width * 0.55, height: height * 0.65)
                    }
                }
            }

        case .chute:
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.orange.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(isSelected ? BlueprintTheme.comYellow : Color.orange, lineWidth: isSelected ? 2.5 : 1.5)
                )
                .overlay(Image(systemName: "umbrella.fill").font(.caption2).foregroundStyle(.orange))
                .frame(width: width, height: height)

        case .tank:
            RoundedRectangle(cornerRadius: 3)
                .fill(BlueprintTheme.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5)
                )
                .overlay(
                    Text("\(Int(def.fuelMass))kg")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(BlueprintTheme.textSecondary)
                )
                .frame(width: width, height: height)

        case .decoupler:
            Rectangle()
                .fill(BlueprintTheme.comYellow.opacity(0.25))
                .overlay(Rectangle().stroke(BlueprintTheme.comYellow, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2])))
                .frame(width: width * 1.04, height: height)

        case .fin:
            ZStack {
                // Body core
                Rectangle()
                    .fill(BlueprintTheme.panel)
                    .overlay(Rectangle().stroke(strokeColor, lineWidth: 1.2))
                    .frame(width: width, height: height)

                // Left & Right Fins
                HStack(spacing: width) {
                    FinShape(isLeft: true)
                        .fill(BlueprintTheme.accentCyan.opacity(0.25))
                        .overlay(FinShape(isLeft: true).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                        .frame(width: width * 0.85, height: height)
                    FinShape(isLeft: false)
                        .fill(BlueprintTheme.accentCyan.opacity(0.25))
                        .overlay(FinShape(isLeft: false).stroke(strokeColor, lineWidth: isSelected ? 2.5 : 1.5))
                        .frame(width: width * 0.85, height: height)
                }

                Text("\(placed.symmetry)x")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(BlueprintTheme.accentCyan)
            }

        case .engine:
            EngineNozzleShape()
                .fill(Color.gray.opacity(0.35))
                .overlay(EngineNozzleShape().stroke(isSelected ? BlueprintTheme.comYellow : Color.white.opacity(0.8), lineWidth: isSelected ? 2.5 : 1.5))
                .frame(width: width * 0.86, height: height)
        }
    }

    private func marginColor(_ margin: Double) -> Color {
        if margin < 0.0 { return BlueprintTheme.cpRed }
        if margin < 0.5 { return BlueprintTheme.warnAmber }
        return BlueprintTheme.okGreen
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