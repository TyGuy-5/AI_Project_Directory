import SwiftUI

struct PluginWidgetCard: View {
    let plugin: any InstrumentPlugin
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var context: SharedSensorContext
    let isCompact: Bool
    var onMoveUp: (() -> Void)? = nil
    var onMoveDown: (() -> Void)? = nil
    @State private var showInfoSheet: Bool = false

    private var isActive: Bool {
        context.activePluginIDs.contains(plugin.id) || plugin.isRunning
    }

    private var unsatisfied: [DeviceRequirement] {
        PermissionService.unsatisfiedRequirements(for: plugin.descriptor.requirements)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: plugin.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(unsatisfied.isEmpty ? plugin.accent : LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background((unsatisfied.isEmpty ? plugin.accent : LabTheme.secondaryText).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    if isActive {
                        Circle()
                            .fill(LabTheme.emerald)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(unsatisfied.isEmpty ? LabTheme.primaryText : LabTheme.secondaryText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(plugin.category.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(LabTheme.secondaryText)
                        if isActive {
                            Text("LIVE")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LabTheme.emerald.opacity(0.14))
                                .foregroundStyle(LabTheme.emerald)
                                .clipShape(Capsule())
                        } else if !unsatisfied.isEmpty {
                            Text("REQUIRES \(unsatisfied[0].displayName.uppercased())")
                                .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LabTheme.wellSurface)
                                .foregroundStyle(LabTheme.secondaryText)
                                .clipShape(Capsule())
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        layout.toggleCompact(plugin.id)
                    }
                } label: {
                    Image(systemName: isCompact ? "chevron.down" : "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompact ? "Expand \(plugin.title)" : "Compact \(plugin.title)")

                Menu {
                    Button { showInfoSheet = true } label: {
                        Label("Technical Specs", systemImage: "info.circle")
                    }
                    if isActive {
                        Button(role: .destructive) {
                            plugin.pause()
                            context.setPluginActive(plugin.id, isActive: false)
                        } label: {
                            Label("Stop Instrument", systemImage: "stop.circle")
                        }
                    }
                    Divider()
                    Button { layout.toggleCompact(plugin.id) } label: {
                        Label(
                            isCompact ? "Expand Instrument" : "Compact Instrument",
                            systemImage: isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
                        )
                    }
                    Button {
                        if let onMoveUp { onMoveUp() } else { layout.moveWidget(plugin.id, direction: -1) }
                    } label: {
                        Label("Move Up", systemImage: "arrow.up")
                    }
                    Button {
                        if let onMoveDown { onMoveDown() } else { layout.moveWidget(plugin.id, direction: 1) }
                    } label: {
                        Label("Move Down", systemImage: "arrow.down")
                    }
                    Divider()
                    Button(role: .destructive) {
                        if isActive {
                            plugin.pause()
                            context.setPluginActive(plugin.id, isActive: false)
                        }
                        layout.toggleEnabled(plugin.id)
                    } label: {
                        Label("Hide Instrument", systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(plugin.title) Options")
            }

            plugin.makeBody(compact: isCompact, context: context)
                .opacity(unsatisfied.isEmpty ? 1.0 : 0.6)
        }
        .padding(14)
        .background(LabTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? plugin.accent.opacity(0.45) : LabTheme.hairline, lineWidth: isActive ? 1.5 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        .sheet(isPresented: $showInfoSheet) {
            PluginInfoSheet(plugin: plugin)
        }
    }
}

/// Groups multiple independent InstrumentPlugins into a single tabbed dashboard card.
/// Each tab keeps its own descriptor, file, engine, and pause/resume lifecycle.
struct SuiteWidgetCard: View {
    let suite: InstrumentSuite
    let members: [any InstrumentPlugin]
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var context: SharedSensorContext
    let isCompact: Bool
    var onMoveUp: (() -> Void)? = nil
    var onMoveDown: (() -> Void)? = nil
    @State private var selectedID: String = ""
    @State private var showInfoSheet: Bool = false

    private struct TabItem: Hashable, Identifiable {
        let id: String
        let label: String
    }

    private var activeMember: (any InstrumentPlugin)? {
        members.first(where: { $0.id == selectedID }) ?? members.first
    }

    private var isAnyRunning: Bool {
        members.contains { context.activePluginIDs.contains($0.id) || $0.isRunning }
    }

    private var tabItems: [TabItem] {
        members.map { TabItem(id: $0.id, label: suite.tabLabels[$0.id] ?? $0.title) }
    }

    var body: some View {
        let current = activeMember
        let currentUnsatisfied = current.map { PermissionService.unsatisfiedRequirements(for: $0.descriptor.requirements) } ?? []
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: suite.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(currentUnsatisfied.isEmpty ? suite.accent : LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background((currentUnsatisfied.isEmpty ? suite.accent : LabTheme.secondaryText).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    if isAnyRunning {
                        Circle()
                            .fill(LabTheme.emerald)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(suite.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(currentUnsatisfied.isEmpty ? LabTheme.primaryText : LabTheme.secondaryText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(suite.category.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(LabTheme.secondaryText)
                        if isAnyRunning {
                            Text("LIVE")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LabTheme.emerald.opacity(0.14))
                                .foregroundStyle(LabTheme.emerald)
                                .clipShape(Capsule())
                        } else if !currentUnsatisfied.isEmpty {
                            Text("REQUIRES \(currentUnsatisfied[0].displayName.uppercased())")
                                .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LabTheme.wellSurface)
                                .foregroundStyle(LabTheme.secondaryText)
                                .clipShape(Capsule())
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        for m in members { layout.setCompact(m.id, isCompact: !isCompact) }
                    }
                } label: {
                    Image(systemName: isCompact ? "chevron.down" : "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompact ? "Expand \(suite.title)" : "Compact \(suite.title)")

                Menu {
                    if let current {
                        Button { showInfoSheet = true } label: {
                            Label("Specs: \(current.title)", systemImage: "info.circle")
                        }
                    }
                    if isAnyRunning {
                        Button(role: .destructive) {
                            for m in members {
                                m.pause()
                                context.setPluginActive(m.id, isActive: false)
                            }
                        } label: {
                            Label("Stop Suite", systemImage: "stop.circle")
                        }
                    }
                    Divider()
                    if onMoveUp != nil || onMoveDown != nil || members.first != nil {
                        Button {
                            if let onMoveUp { onMoveUp() }
                            else if let first = members.first { layout.moveWidget(first.id, direction: -1) }
                        } label: {
                            Label("Move Up", systemImage: "arrow.up")
                        }
                        Button {
                            if let onMoveDown { onMoveDown() }
                            else if let first = members.first { layout.moveWidget(first.id, direction: 1) }
                        } label: {
                            Label("Move Down", systemImage: "arrow.down")
                        }
                    }
                    Divider()
                    Button(role: .destructive) {
                        for m in members {
                            m.pause()
                            context.setPluginActive(m.id, isActive: false)
                            layout.setEnabled(m.id, isEnabled: false)
                        }
                    } label: {
                        Label("Hide Suite", systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(suite.title) Options")
            }

            if members.count > 1 && !isCompact {
                LabSegmentBar(
                    items: tabItems,
                    selection: Binding(
                        get: { tabItems.first(where: { $0.id == current?.id }) ?? tabItems[0] },
                        set: { selectedID = $0.id }
                    ),
                    title: \.label,
                    accent: suite.accent
                )
            }

            if let current {
                current.makeBody(compact: isCompact, context: context)
                    .opacity(currentUnsatisfied.isEmpty ? 1.0 : 0.6)
            }
        }
        .padding(14)
        .background(LabTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isAnyRunning ? suite.accent.opacity(0.45) : LabTheme.hairline, lineWidth: isAnyRunning ? 1.5 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        .onAppear {
            if selectedID.isEmpty || !members.contains(where: { $0.id == selectedID }) {
                selectedID = members.first?.id ?? ""
            }
        }
        .sheet(isPresented: $showInfoSheet) {
            if let current {
                PluginInfoSheet(plugin: current)
            }
        }
    }
}

struct PluginInfoSheet: View {
    let plugin: any InstrumentPlugin
    var isEmbedded: Bool = false
    @Environment(\.dismiss) private var dismiss

    private var designNote: InstrumentDesignNote? {
        InstrumentDesignStore.note(for: plugin.id)
    }

    var body: some View {
        if isEmbedded {
            articleBody
        } else {
            NavigationStack {
                articleBody
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { dismiss() }.fontWeight(.semibold)
                        }
                    }
            }
        }
    }

    private var articleBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Editorial Header
                VStack(alignment: .leading, spacing: 8) {
                    Text(plugin.category.rawValue.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LabTheme.cobalt)
                        .tracking(0.4)

                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: plugin.icon)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(LabTheme.cobalt)
                            .frame(width: 42, height: 42)
                            .background(LabTheme.cobalt.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(plugin.title)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(LabTheme.primaryText)
                            Text(plugin.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                    }

                    Text(architectureSummaryLine)
                        .font(.footnote.monospaced())
                        .foregroundStyle(LabTheme.secondaryText)
                        .padding(.top, 4)
                }
                .padding(.bottom, 18)

                Divider()
                    .padding(.bottom, 22)

                let unsatisfied = PermissionService.unsatisfiedRequirements(for: plugin.descriptor.requirements)
                if !unsatisfied.isEmpty {
                    EditorialProseSection(
                        heading: "Availability & Requirements",
                        paragraphs: [
                            "This instrument requires \(unsatisfied.map(\.displayName).joined(separator: ", ")), which is not currently available on this device or build configuration. On builds where the underlying capability flag is disabled or on hardware that lacks the dedicated silicon, the dashboard keeps the entry visibly marked as unavailable so saved layout preferences are never silently deleted."
                        ]
                    )
                    Divider().padding(.vertical, 20)
                }

                if let note = designNote {
                    EditorialProseSection(heading: "Overview & Purpose", paragraphs: note.overview)
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Design Decisions & Engineering Rationale", paragraphs: note.designDecisions)
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Hardware, Frameworks & Lifecycle", paragraphs: note.hardwareAndArchitecture)
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Calibration, Operating Notes & Limitations", paragraphs: note.calibrationAndLimits)
                } else {
                    EditorialProseSection(heading: "Overview & Purpose", paragraphs: splitParagraphs(plugin.infoOverview))
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Hardware & Frameworks", paragraphs: splitParagraphs(plugin.hardwareSource))
                    Divider().padding(.vertical, 20)
                    EditorialProseSection(heading: "Operating Notes", paragraphs: splitParagraphs(plugin.usageTips))
                }

                let related = SensorTheoryStore.relatedEntries(for: plugin.id)
                if !related.isEmpty {
                    Divider().padding(.vertical, 20)
                    SensorTheoryLinkSection(entries: related, accent: LabTheme.cobalt)
                }
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
        }
        .background(LabTheme.cardSurface.ignoresSafeArea())
        .navigationTitle("Technical Notes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var architectureSummaryLine: String {
        let leaseText = plugin.descriptor.resources.isEmpty
            ? "No exclusive hardware lease"
            : "Leases: \(plugin.descriptor.resources.map(\.rawValue).sorted().joined(separator: ", "))"
        let lifecycleText = plugin.descriptor.isPassiveSafe ? "Passive-safe auto-resume" : "Manual start/stop"
        return "\(leaseText) · \(lifecycleText)"
    }
}
