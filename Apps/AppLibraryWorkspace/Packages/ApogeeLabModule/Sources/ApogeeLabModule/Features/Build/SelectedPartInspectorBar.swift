import SwiftUI
import RocketCore

struct SelectedPartInspectorBar: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedPartId: UUID?
    var onOpenTweak: (() -> Void)? = nil

    private var selectedIndex: Int? {
        guard let id = selectedPartId else { return nil }
        return appState.activeDesign.parts.firstIndex { $0.id == id }
    }

    var body: some View {
        if let index = selectedIndex,
           index < appState.activeDesign.parts.count,
           let def = appState.catalog.part(id: appState.activeDesign.parts[index].partId) {
            let placed = appState.activeDesign.parts[index]

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(def.name)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(BlueprintTheme.comYellow)
                            .lineLimit(1)
                        Text("X:\(placed.gridX) • #\(index + 1)")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(BlueprintTheme.textSecondary)
                    }
                    .padding(.trailing, 4)

                    if let onOpenTweak {
                        Button(action: onOpenTweak) {
                            Label("Tweak", systemImage: "slider.horizontal.3")
                                .font(.caption2.bold())
                        }
                        .tint(BlueprintTheme.accentCyan)
                        .accessibilityLabel("Tweak \(def.name)")
                    }

                    Button {
                        appState.nudgePartGridX(id: placed.id, delta: -1)
                    } label: { Image(systemName: "arrow.left") }
                    .accessibilityLabel("Move \(def.name) left")

                    Button {
                        appState.nudgePartGridX(id: placed.id, delta: 1)
                    } label: { Image(systemName: "arrow.right") }
                    .accessibilityLabel("Move \(def.name) right")

                    Button {
                        appState.moveParts(from: IndexSet(integer: index), to: index - 1)
                    } label: { Image(systemName: "arrow.up") }
                    .disabled(index == 0 || placed.gridX != 0)
                    .accessibilityLabel("Move \(def.name) up toward nose")

                    Button {
                        appState.moveParts(from: IndexSet(integer: index), to: index + 2)
                    } label: { Image(systemName: "arrow.down") }
                    .disabled(index >= appState.activeDesign.parts.count - 1 || placed.gridX != 0)
                    .accessibilityLabel("Move \(def.name) down toward engine")

                    Button {
                        appState.rotatePart(id: placed.id)
                    } label: { Image(systemName: "rotate.right") }
                    .accessibilityLabel("Rotate \(def.name) 90 degrees")

                    Button {
                        appState.duplicatePart(id: placed.id)
                    } label: { Image(systemName: "plus.square.on.square") }
                    .accessibilityLabel("Duplicate \(def.name)")

                    Button(role: .destructive) {
                        let removeId = placed.id
                        selectedPartId = nil
                        appState.removePart(id: removeId)
                    } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Remove \(def.name)")
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .background(BlueprintTheme.panel.opacity(0.96))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(BlueprintTheme.comYellow.opacity(0.65), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
