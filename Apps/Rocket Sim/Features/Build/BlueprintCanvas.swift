import SwiftUI
import RocketCore

struct BlueprintCanvas: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var selectedPartId: UUID?
    @Binding var showTweakPopover: Bool

    @State private var isDropTargeted = false
    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var pinchScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @GestureState private var activePan: CGSize = .zero

    // Direct drag-to-reposition state for placed parts
    @State private var draggingPartId: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragSnapPreview: (gridX: Int, gridY: Int, insertIndex: Int?, deleting: Bool)?

    private let gridStep: CGFloat = 24

    private var effectiveZoom: CGFloat {
        max(0.45, min(3.5, zoomScale * pinchScale))
    }

    var body: some View {
        let stats = appState.currentStats

        GeometryReader { geo in
            let totalMeters = max(stats.totalHeight, 2.0)
            let reservedBottom: CGFloat = sizeClass == .compact ? 170 : 96
            let usableHeight = max(140, geo.size.height - reservedBottom - 80)
            let basePxPerMeter = min(38.0, max(9.0, usableHeight / totalMeters))
            let pxPerMeter = basePxPerMeter * effectiveZoom
            let centerX = geo.size.width * 0.5 + panOffset.width + activePan.width
            let topY = (geo.size.height - reservedBottom * 0.55 - totalMeters * pxPerMeter) * 0.5 + panOffset.height + activePan.height
            let trashY = geo.size.height - (sizeClass == .compact ? 148 : 80)

            ZStack {
                // Authentic SFS Blueprint Deep Navy Background
                Color(red: 0.045, green: 0.095, blue: 0.165)
                    .ignoresSafeArea()

                // Fine minor + major blueprint grid + symmetry axis
                Canvas { context, size in
                    let step = max(12, gridStep * effectiveZoom * 0.65)
                    let ox = (panOffset.width + activePan.width).truncatingRemainder(dividingBy: step * 4)
                    let oy = (panOffset.height + activePan.height).truncatingRemainder(dividingBy: step * 4)

                    var minor = Path()
                    var major = Path()
                    var xi: CGFloat = -step * 4 + ox
                    var col = 0
                    while xi <= size.width + step * 4 {
                        if col % 4 == 0 {
                            major.move(to: CGPoint(x: xi, y: 0))
                            major.addLine(to: CGPoint(x: xi, y: size.height))
                        } else {
                            minor.move(to: CGPoint(x: xi, y: 0))
                            minor.addLine(to: CGPoint(x: xi, y: size.height))
                        }
                        xi += step; col += 1
                    }
                    var yi: CGFloat = -step * 4 + oy
                    var row = 0
                    while yi <= size.height + step * 4 {
                        if row % 4 == 0 {
                            major.move(to: CGPoint(x: 0, y: yi))
                            major.addLine(to: CGPoint(x: size.width, y: yi))
                        } else {
                            minor.move(to: CGPoint(x: 0, y: yi))
                            minor.addLine(to: CGPoint(x: size.width, y: yi))
                        }
                        yi += step; row += 1
                    }
                    context.stroke(minor, with: .color(Color.cyan.opacity(0.06)), lineWidth: 0.6)
                    context.stroke(major, with: .color(Color.cyan.opacity(0.14)), lineWidth: 0.9)

                    var axis = Path()
                    axis.move(to: CGPoint(x: centerX, y: 0))
                    axis.addLine(to: CGPoint(x: centerX, y: size.height))
                    context.stroke(
                        axis,
                        with: .color(appState.symmetryMirrorEnabled ? BlueprintTheme.comYellow.opacity(0.65) : BlueprintTheme.accentCyan.opacity(0.28)),
                        style: StrokeStyle(lineWidth: appState.symmetryMirrorEnabled ? 1.8 : 1.0, dash: [6, 5])
                    )
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedPartId = nil
                }
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .updating($activePan) { value, state, _ in
                            if draggingPartId == nil {
                                state = value.translation
                            }
                        }
                        .onEnded { value in
                            if draggingPartId == nil {
                                panOffset.width += value.translation.width
                                panOffset.height += value.translation.height
                            }
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .updating($pinchScale) { value, state, _ in state = value }
                        .onEnded { value in
                            zoomScale = max(0.45, min(3.5, zoomScale * value))
                        }
                )

                // Rocket Assembly + Auto-Width Adapters + Direct Part Dragging
                if appState.activeDesign.parts.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "plus.square.dashed")
                            .font(.system(size: 40))
                            .foregroundStyle(BlueprintTheme.accentCyan)
                        Text("Drag or tap a part below to build")
                            .font(.headline)
                            .foregroundStyle(BlueprintTheme.textSecondary)
                    }
                } else {
                    rocketBlueprintDrawing(
                        in: geo.size,
                        stats: stats,
                        pxPerMeter: pxPerMeter,
                        centerX: centerX,
                        topY: topY,
                        trashY: trashY
                    )
                }

                // Drop-to-delete zone when dragging a part
                if draggingPartId != nil {
                    let isDeleting = dragSnapPreview?.deleting == true
                    VStack {
                        Spacer()
                        HStack(spacing: 6) {
                            Image(systemName: "trash.fill")
                            Text("Drop to Remove")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(isDeleting ? BlueprintTheme.cpRed : BlueprintTheme.cpRed.opacity(0.32))
                        .foregroundStyle(.white)
                        .overlay(Capsule().stroke(BlueprintTheme.cpRed, lineWidth: 1.5))
                        .clipShape(Capsule())
                        .padding(.bottom, sizeClass == .compact ? 142 : 76)
                    }
                    .allowsHitTesting(false)
                }

                // Clean single top HUD strip (no clutter!)
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Circle().fill(BlueprintTheme.comYellow).frame(width: 7, height: 7)
                            Text("CoM")
                                .foregroundStyle(BlueprintTheme.comYellow)
                            Image(systemName: "target")
                                .foregroundStyle(BlueprintTheme.cpRed)
                            Text("CoP")
                                .foregroundStyle(BlueprintTheme.cpRed)
                            Text(String(format: "%+.2f cal", stats.stabilityMarginCalibers))
                                .foregroundStyle(marginColor(stats.stabilityMarginCalibers))
                        }
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(BlueprintTheme.panel.opacity(0.92))
                        .clipShape(Capsule())

                        Spacer()

                        // Compact zoom buttons + Fit
                        HStack(spacing: 4) {
                            Button { zoomScale = max(0.45, zoomScale * 0.8) } label: {
                                Image(systemName: "minus").frame(width: 24, height: 24)
                            }
                            Button {
                                withAnimation(.spring(duration: 0.25)) {
                                    zoomScale = 1.0
                                    panOffset = .zero
                                }
                            } label: {
                                Image(systemName: "arrow.up.left.and.down.right.magnifyingglass").frame(width: 24, height: 24)
                            }
                            Button { zoomScale = min(3.5, zoomScale * 1.25) } label: {
                                Image(systemName: "plus").frame(width: 24, height: 24)
                            }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(BlueprintTheme.panel.opacity(0.92))
                        .foregroundStyle(BlueprintTheme.textPrimary)
                        .clipShape(Capsule())

                        Button {
                            appState.symmetryMirrorEnabled.toggle()
                            HapticsManager.partSnap()
                        } label: {
                            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                                .font(.system(size: 11, weight: .bold))
                                .padding(7)
                                .background(appState.symmetryMirrorEnabled ? BlueprintTheme.comYellow : BlueprintTheme.panel.opacity(0.92))
                                .foregroundStyle(appState.symmetryMirrorEnabled ? .black : BlueprintTheme.textPrimary)
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Toggle X-Axis Mirror Symmetry")
                    }

                    if let firstWarn = stats.warnings.first, draggingPartId == nil {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(firstWarn.title)
                                .lineLimit(1)
                        }
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(firstWarn.severity == .critical ? BlueprintTheme.cpRed : BlueprintTheme.warnAmber)
                        .clipShape(Capsule())
                    }

                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)

                // Drop border cue for dragging new parts from palette/tray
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
                let layouts = partLayouts(pxPerMeter: pxPerMeter, topY: topY)
                let gridX = Int(((location.x - centerX) / max(1, pxPerMeter * 0.5)).rounded())
                let clampedX = abs(gridX) <= 1 ? 0 : max(-8, min(8, gridX))
                let insertIdx = layouts.firstIndex(where: { $0.placed.gridX == 0 && location.y < $0.midY }) ?? appState.activeDesign.parts.count
                appState.addPart(def, at: insertIdx, gridX: clampedX)
                if clampedX == 0 && insertIdx < appState.activeDesign.parts.count {
                    selectedPartId = appState.activeDesign.parts[insertIdx].id
                } else {
                    selectedPartId = appState.activeDesign.parts.last?.id
                }
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
        }
        .rocketAccessibilitySummary(design: appState.activeDesign, stats: stats)
    }

    @ViewBuilder
    private func rocketBlueprintDrawing(
        in size: CGSize,
        stats: RocketStats,
        pxPerMeter: CGFloat,
        centerX: CGFloat,
        topY: CGFloat,
        trashY: CGFloat
    ) -> some View {
        let layouts = partLayouts(pxPerMeter: pxPerMeter, topY: topY)
        let refBodyWidth = stats.referenceDiameter * pxPerMeter
        let centerlineLayouts = layouts.filter { $0.placed.gridX == 0 }

        ZStack {
            // Auto-width tapered adapters connecting adjacent centerline parts of different widths
            ForEach(0..<max(0, centerlineLayouts.count - 1), id: \.self) { i in
                let upper = centerlineLayouts[i]
                let lower = centerlineLayouts[i + 1]
                let wTop = max(10, upper.def.diameter * pxPerMeter)
                let wBot = max(10, lower.def.diameter * pxPerMeter)
                if abs(wTop - wBot) > 4, upper.def.category != .engine, lower.def.category != .engine {
                    let seamY = upper.midY + upper.heightPx * 0.5
                    AdapterSkirtShape(topWidth: wTop, bottomWidth: wBot)
                        .fill(LinearGradient(colors: [Color(white: 0.42), Color(white: 0.78), Color(white: 0.35)], startPoint: .leading, endPoint: .trailing))
                        .overlay(AdapterSkirtShape(topWidth: wTop, bottomWidth: wBot).stroke(Color.black.opacity(0.65), lineWidth: 0.8))
                        .frame(width: max(wTop, wBot), height: max(5, min(14, abs(wTop - wBot) * 0.38)))
                        .position(x: centerX, y: seamY)
                        .allowsHitTesting(false)
                }
            }

            // Snap preview ghost while dragging an existing part
            if let dragId = draggingPartId,
               let preview = dragSnapPreview, !preview.deleting,
               let layout = layouts.first(where: { $0.placed.id == dragId }) {
                let gw = max(10, layout.def.diameter * pxPerMeter)
                let gh = layout.heightPx
                let gx = centerX + CGFloat(preview.gridX) * (pxPerMeter * 0.5)
                let gy = topY + CGFloat(preview.gridY) * (pxPerMeter * 0.5) + gh * 0.5
                RoundedRectangle(cornerRadius: 4)
                    .fill(BlueprintTheme.accentCyan.opacity(0.24))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(BlueprintTheme.accentCyan, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                    .frame(width: gw, height: gh)
                    .position(x: gx, y: gy)
                    .allowsHitTesting(false)
                if appState.symmetryMirrorEnabled && preview.gridX != 0 {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(BlueprintTheme.comYellow.opacity(0.18))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(BlueprintTheme.comYellow, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                        .frame(width: gw, height: gh)
                        .position(x: centerX - CGFloat(preview.gridX) * (pxPerMeter * 0.5), y: gy)
                        .allowsHitTesting(false)
                }
            }

            // Placed SFS vector parts with tap-to-select + drag-to-move/reorder/delete!
            ForEach(Array(layouts.enumerated()), id: \.element.placed.id) { index, layout in
                let isDraggingThis = draggingPartId == layout.placed.id
                let isSelected = selectedPartId == layout.placed.id
                let isOffAxisEngine = layout.def.category == .engine && layout.placed.gridX == 0 && hypot(layout.placed.offsetX, layout.placed.offsetZ) > 0.08
                let w = max(10, layout.def.diameter * pxPerMeter)
                let baseX = centerX + CGFloat(layout.placed.gridX) * (pxPerMeter * 0.5) + CGFloat(layout.placed.offsetX) * pxPerMeter
                let baseY = layout.midY - CGFloat(layout.placed.offsetY) * pxPerMeter
                let liveX = baseX + (isDraggingThis ? dragTranslation.width : 0)
                let liveY = baseY + (isDraggingThis ? dragTranslation.height : 0)

                SFSPartArt(
                    placed: layout.placed,
                    def: layout.def,
                    width: w,
                    height: layout.heightPx,
                    isSelected: isSelected,
                    hasWarning: isOffAxisEngine
                )
                .rotationEffect(.degrees(Double(layout.placed.rotationDeg)))
                .shadow(color: isDraggingThis ? .cyan.opacity(0.6) : .clear, radius: 10)
                .scaleEffect(isDraggingThis ? 1.06 : 1.0)
                .zIndex(isDraggingThis ? 50 : (layout.placed.gridX == 0 ? 10 : 12))
                .position(x: liveX, y: liveY)
                .onTapGesture {
                    if selectedPartId == layout.placed.id {
                        showTweakPopover = true
                    } else {
                        selectedPartId = layout.placed.id
                    }
                    HapticsManager.partSnap()
                }
                .gesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .named("blueprintCanvas"))
                        .onChanged { value in
                            if draggingPartId == nil {
                                draggingPartId = layout.placed.id
                                selectedPartId = layout.placed.id
                                HapticsManager.partSnap()
                            }
                            dragTranslation = value.translation
                            let dropX = baseX + value.translation.width
                            let dropY = baseY + value.translation.height
                            let rawGX = Int(((dropX - centerX) / max(1, pxPerMeter * 0.5)).rounded())
                            let snapGX = abs(rawGX) <= 1 ? 0 : max(-8, min(8, rawGX))
                            let snapGY = max(0, Int(((dropY - topY - layout.heightPx * 0.5) / max(1, pxPerMeter * 0.5)).rounded()))
                            let insertIdx: Int? = (snapGX == 0)
                                ? (layouts.firstIndex(where: { $0.placed.id != layout.placed.id && $0.placed.gridX == 0 && dropY < $0.midY }) ?? appState.activeDesign.parts.count)
                                : nil
                            let deleting = dropY > trashY - 26
                            dragSnapPreview = (snapGX, snapGY, insertIdx, deleting)
                        }
                        .onEnded { _ in
                            let preview = dragSnapPreview
                            let draggedId = layout.placed.id
                            draggingPartId = nil
                            dragTranslation = .zero
                            dragSnapPreview = nil
                            if let preview {
                                if preview.deleting {
                                    selectedPartId = nil
                                    appState.removePart(id: draggedId)
                                } else {
                                    appState.repositionPart(
                                        id: draggedId,
                                        centerlineInsertIndex: preview.insertIndex,
                                        gridX: preview.gridX,
                                        gridY: preview.gridY
                                    )
                                }
                            }
                        }
                )
                .accessibilityLabel("\(layout.def.name), slot \(index + 1)")
                .accessibilityHint("Drag to move or reorder, tap to select, tap again to tweak")
            }

            // Height dimension ruler
            let rulerX = max(24, centerX - refBodyWidth * 1.3 - 26)
            Path { p in
                p.move(to: CGPoint(x: rulerX, y: topY))
                p.addLine(to: CGPoint(x: rulerX, y: topY + max(2.0, stats.totalHeight) * pxPerMeter))
                p.move(to: CGPoint(x: rulerX - 5, y: topY)); p.addLine(to: CGPoint(x: rulerX + 5, y: topY))
                p.move(to: CGPoint(x: rulerX - 5, y: topY + max(2.0, stats.totalHeight) * pxPerMeter))
                p.addLine(to: CGPoint(x: rulerX + 5, y: topY + max(2.0, stats.totalHeight) * pxPerMeter))
            }
            .stroke(BlueprintTheme.textSecondary.opacity(0.45), lineWidth: 1)
            .allowsHitTesting(false)
            Text(String(format: "%.1fm", stats.totalHeight))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BlueprintTheme.textSecondary)
                .position(x: rulerX, y: topY - 11)
                .allowsHitTesting(false)

            // CoM Marker (directly on centerline + dashed leader line)
            let comY = topY + stats.centerOfMassWet * pxPerMeter
            let comLabelX = min(size.width - 30, centerX + refBodyWidth * 0.65 + 32)
            Path { p in
                p.move(to: CGPoint(x: centerX + 7, y: comY))
                p.addLine(to: CGPoint(x: comLabelX - 18, y: comY))
            }
            .stroke(BlueprintTheme.comYellow.opacity(0.85), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            .allowsHitTesting(false)
            Circle()
                .fill(BlueprintTheme.comYellow)
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(.black, lineWidth: 1.8))
                .position(x: centerX, y: comY)
                .allowsHitTesting(false)
            Text("CoM")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BlueprintTheme.comYellow)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.92))
                .clipShape(Capsule())
                .position(x: comLabelX + 2, y: comY)
                .allowsHitTesting(false)

            // CoP Marker (directly on centerline + dashed leader line)
            let cpY = topY + stats.centerOfPressure * pxPerMeter
            let cpLabelX = max(30, centerX - refBodyWidth * 0.65 - 32)
            Path { p in
                p.move(to: CGPoint(x: centerX - 7, y: cpY))
                p.addLine(to: CGPoint(x: cpLabelX + 18, y: cpY))
            }
            .stroke(BlueprintTheme.cpRed.opacity(0.85), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            .allowsHitTesting(false)
            Image(systemName: "target")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(BlueprintTheme.cpRed)
                .position(x: centerX, y: cpY)
                .allowsHitTesting(false)
            Text("CoP")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BlueprintTheme.cpRed)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(BlueprintTheme.panel.opacity(0.92))
                .clipShape(Capsule())
                .position(x: cpLabelX - 2, y: cpY)
                .accessibilityLabel("CoP")
        }
        .coordinateSpace(name: "blueprintCanvas")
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

    private func marginColor(_ margin: Double) -> Color {
        if margin < 0.0 { return BlueprintTheme.cpRed }
        if margin < 0.5 { return BlueprintTheme.warnAmber }
        return BlueprintTheme.okGreen
    }
}

// MARK: - Authentic Spaceflight Simulator Vector Part Art (Shared with PartPalette & Build Strip)

struct SFSPartArt: View {
    let placed: PlacedPart
    let def: PartDefinition
    let width: CGFloat
    let height: CGFloat
    var isSelected: Bool = false
    var hasWarning: Bool = false

    private var borderColor: Color {
        hasWarning ? BlueprintTheme.cpRed : (isSelected ? BlueprintTheme.comYellow : Color.black.opacity(0.75))
    }

    private var borderWidth: CGFloat {
        (isSelected || hasWarning) ? 2.2 : 0.9
    }

    var body: some View {
        switch def.category {
        case .nose:
            noseView
        case .command:
            commandView
        case .chute:
            chuteView
        case .tank:
            tankView
        case .decoupler:
            separatorView
        case .staging:
            dockingPortView
        case .fin:
            finView
        case .landing:
            def.isRoverWheel ? AnyView(roverWheelView) : AnyView(landingLegView)
        case .utility:
            if def.isHeatShield { heatShieldView }
            else if def.isFairing { fairingView }
            else { solarPanelView }
        case .engine:
            def.isSolidBooster ? AnyView(srbView) : AnyView(liquidEngineView)
        }
    }

    private func cylinderGradient(for skin: PartSkin) -> LinearGradient {
        switch skin {
        case .standard:
            return LinearGradient(
                stops: [
                    .init(color: Color(white: 0.62), location: 0.0),
                    .init(color: Color(white: 0.96), location: 0.30),
                    .init(color: Color(white: 0.88), location: 0.65),
                    .init(color: Color(white: 0.54), location: 1.0)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        case .metallic:
            return LinearGradient(
                stops: [
                    .init(color: Color(red: 0.42, green: 0.48, blue: 0.55), location: 0.0),
                    .init(color: Color(red: 0.86, green: 0.90, blue: 0.95), location: 0.28),
                    .init(color: Color(red: 0.64, green: 0.70, blue: 0.76), location: 0.62),
                    .init(color: Color(red: 0.34, green: 0.39, blue: 0.45), location: 1.0)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        case .orange:
            return LinearGradient(
                stops: [
                    .init(color: Color(red: 0.56, green: 0.24, blue: 0.06), location: 0.0),
                    .init(color: Color(red: 0.96, green: 0.52, blue: 0.16), location: 0.30),
                    .init(color: Color(red: 0.85, green: 0.40, blue: 0.11), location: 0.68),
                    .init(color: Color(red: 0.48, green: 0.19, blue: 0.04), location: 1.0)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        case .black:
            return LinearGradient(
                stops: [
                    .init(color: Color(white: 0.08), location: 0.0),
                    .init(color: Color(white: 0.34), location: 0.28),
                    .init(color: Color(white: 0.19), location: 0.65),
                    .init(color: Color(white: 0.06), location: 1.0)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        case .striped:
            return LinearGradient(
                stops: [
                    .init(color: Color(white: 0.58), location: 0.0),
                    .init(color: Color(white: 0.98), location: 0.30),
                    .init(color: Color(white: 0.86), location: 0.70),
                    .init(color: Color(white: 0.52), location: 1.0)
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
    }

    private var tankView: some View {
        ZStack {
            Rectangle()
                .fill(cylinderGradient(for: placed.skin))

            // Saturn V Checkered Roll Pattern or Seam Rings
            if placed.skin == .striped {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Color.black.opacity(0.82)
                        Color.clear
                        Color.black.opacity(0.82)
                    }
                    .frame(height: max(3, height * 0.22))
                    Spacer()
                    HStack(spacing: 0) {
                        Color.clear
                        Color.black.opacity(0.82)
                        Color.clear
                    }
                    .frame(height: max(3, height * 0.22))
                }
            } else {
                // Machined horizontal weld seams & end flanges
                VStack(spacing: 0) {
                    Rectangle().fill(Color(white: 0.22).opacity(0.85)).frame(height: max(2, height * 0.06))
                    Spacer()
                    if height > 34 {
                        Rectangle().fill(Color.black.opacity(0.18)).frame(height: 1)
                        Spacer()
                    }
                    Rectangle().fill(Color(white: 0.22).opacity(0.85)).frame(height: max(2, height * 0.06))
                }
            }

            // Subtle vertical fuel-fill level bar inside right rim when < 100%
            if placed.fuelFillPercent < 0.99 {
                GeometryReader { g in
                    ZStack(alignment: .bottom) {
                        Rectangle().fill(Color.black.opacity(0.35)).frame(width: 4)
                        Rectangle().fill(BlueprintTheme.accentCyan).frame(width: 4, height: g.size.height * placed.fuelFillPercent)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 2)
                    .padding(.vertical, 2)
                }
            }

            Rectangle().stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
    }

    private var noseView: some View {
        ZStack {
            NoseConeShape()
                .fill(cylinderGradient(for: placed.skin))
            NoseConeShape()
                .stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
    }

    private var commandView: some View {
        Group {
            if def.id == "pod_capsule" || def.id == "capsule_mk1" {
                ZStack(alignment: .bottom) {
                    CapsuleShape()
                        .fill(cylinderGradient(for: placed.skin == .standard ? .black : placed.skin))
                    // Highlighted Apollo porthole window
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 0.52, green: 0.88, blue: 1.0), Color(red: 0.12, green: 0.42, blue: 0.72)], center: .topLeading, startRadius: 0, endRadius: width * 0.16))
                        .frame(width: max(4, width * 0.24), height: max(4, width * 0.24))
                        .overlay(Circle().stroke(Color(white: 0.85), lineWidth: 0.8))
                        .offset(y: -height * 0.38)
                    // Integrated copper ablative heat shield base
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [Color(red: 0.44, green: 0.20, blue: 0.10), Color(red: 0.76, green: 0.38, blue: 0.18), Color(red: 0.36, green: 0.15, blue: 0.08)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * 1.06, height: max(3, height * 0.15))
                    CapsuleShape()
                        .stroke(borderColor, lineWidth: borderWidth)
                }
                .frame(width: width * 1.04, height: height)
            } else if def.isRCS {
                ZStack {
                    RoundedRectangle(cornerRadius: 2).fill(cylinderGradient(for: .standard))
                    HStack(spacing: width * 0.55) {
                        TriangleNozzleShape().fill(Color(white: 0.28)).frame(width: max(4, width * 0.32), height: max(3, height * 0.36)).rotationEffect(.degrees(90))
                        TriangleNozzleShape().fill(Color(white: 0.28)).frame(width: max(4, width * 0.32), height: max(3, height * 0.36)).rotationEffect(.degrees(-90))
                    }
                    RoundedRectangle(cornerRadius: 2).stroke(borderColor, lineWidth: borderWidth)
                }
                .frame(width: width, height: height)
            } else if def.id == "probe_core" {
                ZStack {
                    Rectangle().fill(LinearGradient(colors: [Color(red: 0.65, green: 0.50, blue: 0.12), Color(red: 0.96, green: 0.80, blue: 0.26), Color(red: 0.55, green: 0.42, blue: 0.08)], startPoint: .leading, endPoint: .trailing))
                    HStack(spacing: 4) {
                        Circle().fill(Color.green).frame(width: 3, height: 3)
                        Rectangle().fill(Color(white: 0.2)).frame(width: width * 0.35, height: max(3, height * 0.35))
                        Circle().fill(Color.cyan).frame(width: 3, height: 3)
                    }
                    Rectangle().stroke(borderColor, lineWidth: borderWidth)
                }
                .frame(width: width, height: height)
            } else {
                ZStack {
                    Rectangle().fill(cylinderGradient(for: .metallic))
                    Rectangle().fill(Color(red: 0.10, green: 0.42, blue: 0.68).opacity(0.65)).padding(.vertical, height * 0.25)
                    Rectangle().stroke(borderColor, lineWidth: borderWidth)
                }
                .frame(width: width, height: height)
            }
        }
    }

    private var chuteView: some View {
        ZStack(alignment: .bottom) {
            NoseConeShape()
                .fill(LinearGradient(colors: [Color(red: 0.72, green: 0.30, blue: 0.05), Color(red: 1.0, green: 0.58, blue: 0.12), Color(red: 0.64, green: 0.25, blue: 0.04)], startPoint: .leading, endPoint: .trailing))
            Rectangle().fill(Color.white.opacity(0.9)).frame(height: max(2, height * 0.22)).padding(.bottom, height * 0.26)
            Rectangle().fill(Color(white: 0.32)).frame(height: max(2, height * 0.16))
            NoseConeShape().stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
    }

    private var separatorView: some View {
        ZStack {
            Rectangle().fill(cylinderGradient(for: .metallic))
            HStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { i in
                    Rectangle().fill(i % 2 == 0 ? Color.black.opacity(0.75) : BlueprintTheme.comYellow.opacity(0.9))
                }
            }
            .padding(.vertical, height * 0.28)
            Rectangle().stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width * 1.04, height: height)
    }

    private var dockingPortView: some View {
        ZStack {
            Rectangle().fill(cylinderGradient(for: .metallic))
            Rectangle().fill(Color(white: 0.18)).padding(.horizontal, width * 0.18).padding(.vertical, height * 0.18)
            HStack {
                Rectangle().fill(BlueprintTheme.comYellow).frame(width: max(3, width * 0.14), height: height * 0.85)
                Spacer()
                Rectangle().fill(BlueprintTheme.comYellow).frame(width: max(3, width * 0.14), height: height * 0.85)
            }
            Rectangle().stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
    }

    private var finView: some View {
        ZStack {
            Rectangle().fill(cylinderGradient(for: placed.skin))
                .frame(width: width, height: height)
            HStack(spacing: width - 1) {
                SweptFinShape(isLeft: true)
                    .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom))
                    .overlay(SweptFinShape(isLeft: true).stroke(borderColor, lineWidth: borderWidth))
                    .frame(width: max(8, width * 0.72), height: height)
                SweptFinShape(isLeft: false)
                    .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom))
                    .overlay(SweptFinShape(isLeft: false).stroke(borderColor, lineWidth: borderWidth))
                    .frame(width: max(8, width * 0.72), height: height)
            }
            Rectangle().stroke(borderColor, lineWidth: borderWidth)
                .frame(width: width, height: height)
        }
    }

    private var landingLegView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(cylinderGradient(for: .black)).frame(width: max(6, width * 0.45), height: height * 0.9)
            if placed.preDeployed {
                Path { p in
                    p.move(to: CGPoint(x: width * 0.5, y: height * 0.2))
                    p.addLine(to: CGPoint(x: placed.gridX < 0 ? -width * 0.75 : width * 1.75, y: height * 1.05))
                }
                .stroke(Color(white: 0.25), lineWidth: max(2.5, width * 0.18))
                .frame(width: width, height: height)
            } else {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color(white: 0.82))
                    .frame(width: max(3, width * 0.22), height: height * 0.92)
            }
            RoundedRectangle(cornerRadius: 2).stroke(borderColor, lineWidth: borderWidth).frame(width: max(6, width * 0.45), height: height * 0.9)
        }
    }

    private var roverWheelView: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(Color(white: 0.45)).frame(width: width * 0.35, height: height * 0.5).offset(y: -height * 0.35)
            Circle()
                .fill(Color(white: 0.14))
                .overlay(Circle().stroke(Color(white: 0.45), lineWidth: max(1.5, width * 0.08)))
                .overlay(Circle().fill(Color(white: 0.68)).padding(width * 0.26))
                .frame(width: min(width, height * 0.85), height: min(width, height * 0.85))
        }
        .frame(width: width, height: height)
    }

    private var heatShieldView: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.38, green: 0.16, blue: 0.08), Color(red: 0.82, green: 0.38, blue: 0.14), Color(red: 0.32, green: 0.13, blue: 0.06)], startPoint: .leading, endPoint: .trailing))
            Capsule(style: .continuous).stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width * 1.08, height: max(4, height))
    }

    private var fairingView: some View {
        ZStack {
            NoseConeShape().fill(cylinderGradient(for: placed.skin))
            Rectangle().fill(Color.black.opacity(0.35)).frame(width: 1)
            NoseConeShape().stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width * 1.04, height: height)
    }

    private var solarPanelView: some View {
        HStack(spacing: 1) {
            if placed.preDeployed {
                ForEach(0..<2, id: \.self) { _ in
                    ZStack {
                        Rectangle().fill(LinearGradient(colors: [Color(red: 0.06, green: 0.25, blue: 0.65), Color(red: 0.14, green: 0.45, blue: 0.90)], startPoint: .top, endPoint: .bottom))
                        HStack(spacing: max(2, width * 0.15)) {
                            ForEach(0..<3, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.35)).frame(width: 0.6) }
                        }
                        Rectangle().stroke(Color(white: 0.78), lineWidth: 1)
                    }
                    .frame(width: width * 0.95, height: max(6, height * 0.7))
                }
            } else {
                RoundedRectangle(cornerRadius: 2).fill(cylinderGradient(for: .metallic)).frame(width: width, height: height)
                RoundedRectangle(cornerRadius: 2).stroke(borderColor, lineWidth: borderWidth).frame(width: width, height: height)
            }
        }
    }

    private var srbView: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                ZStack {
                    Rectangle().fill(cylinderGradient(for: .standard))
                    VStack(spacing: 0) {
                        Rectangle().fill(Color(red: 0.88, green: 0.36, blue: 0.12)).frame(height: max(3, height * 0.12))
                        Spacer()
                        Rectangle().fill(Color.black.opacity(0.82)).frame(height: max(3, height * 0.08))
                        Spacer().frame(height: height * 0.1)
                    }
                    Rectangle().stroke(borderColor, lineWidth: borderWidth)
                }
                .frame(width: width, height: height * 0.82)
                EngineBellShape()
                    .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.60), Color(white: 0.18)], startPoint: .leading, endPoint: .trailing))
                    .overlay(EngineBellShape().stroke(Color.black.opacity(0.8), lineWidth: 0.8))
                    .frame(width: width * 0.82, height: height * 0.18)
            }
        }
        .frame(width: width, height: height)
    }

    private var liquidEngineView: some View {
        let isIon = def.id == "engine_ion"
        let isDisabled = !placed.engineEnabled
        return VStack(spacing: 0) {
            // Turbopump & plumbing block
            ZStack {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.48), Color(white: 0.16)], startPoint: .leading, endPoint: .trailing))
                HStack(spacing: 2) {
                    Rectangle().fill(Color(red: 0.72, green: 0.48, blue: 0.28)).frame(width: max(2, width * 0.12))
                    Spacer()
                    Rectangle().fill(Color(red: 0.72, green: 0.48, blue: 0.28)).frame(width: max(2, width * 0.12))
                }
                .padding(.horizontal, width * 0.14)
            }
            .frame(width: width * 0.88, height: max(4, height * 0.28))

            // Parabolic metallic engine bell with horizontal cooling ribs
            ZStack {
                EngineBellShape()
                    .fill(
                        isDisabled
                        ? LinearGradient(colors: [.red.opacity(0.4), .red.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(
                            stops: [
                                .init(color: Color(white: 0.18), location: 0.0),
                                .init(color: isIon ? Color.cyan.opacity(0.9) : Color(white: 0.72), location: 0.30),
                                .init(color: Color(white: 0.42), location: 0.65),
                                .init(color: Color(white: 0.15), location: 1.0)
                            ],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                VStack(spacing: 0) {
                    Spacer()
                    Rectangle().fill(Color.black.opacity(0.32)).frame(height: 1)
                    Spacer()
                    Rectangle().fill(Color.black.opacity(0.32)).frame(height: 1)
                    Spacer().frame(height: max(2, height * 0.12))
                }
                .mask(EngineBellShape())
                EngineBellShape().stroke(borderColor, lineWidth: borderWidth)
            }
            .frame(width: width * (def.id.contains("titan") ? 0.96 : 0.76), height: max(6, height * 0.72))
        }
        .frame(width: width, height: height)
    }
}

// MARK: - Pre-flight Part Tweaker Sheet

struct PartTweakerSheet: View {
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

                        Stepper("Rotation: \(appState.activeDesign.parts[idx].rotationDeg)°", value: Binding(
                            get: { appState.activeDesign.parts[idx].rotationDeg },
                            set: { val in appState.mutateDesign { $0.parts[idx].rotationDeg = (val % 360 + 360) % 360 } }
                        ), in: -360...360, step: 90)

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
                        Button("Duplicate Part") {
                            appState.duplicatePart(id: partUUID)
                            dismiss()
                        }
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

// MARK: - SFS Vector Shapes

private struct NoseConeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.midY * 0.55))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.midY * 0.55))
        p.closeSubpath()
        return p
    }
}

private struct CapsuleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.24, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct SweptFinShape: Shape {
    let isLeft: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isLeft {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY * 0.72))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.72))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

private struct EngineBellShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX - rect.width * 0.22, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX + rect.width * 0.22, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.minX + rect.width * 0.92, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.midX - rect.width * 0.22, y: rect.minY), control: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

private struct TriangleNozzleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct AdapterSkirtShape: Shape {
    let topWidth: CGFloat
    let bottomWidth: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX - topWidth * 0.5, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX + topWidth * 0.5, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX + bottomWidth * 0.5, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX - bottomWidth * 0.5, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
