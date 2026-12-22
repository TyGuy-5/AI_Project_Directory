import SwiftUI
import RocketCore

struct SelectedPartInspectorBar: View {
    @Environment(AppState.self) private var appState
    @Binding var selectedPartId: UUID?

    private var selectedIndex: Int? {
        guard let id = selectedPartId else { return nil }
        return appState.activeDesign.parts.firstIndex { $0.id == id }
    }

    var body: some View {
        if let index = selectedIndex,
           index < appState.activeDesign.parts.count,
           let def = appState.catalog.part(id: appState.activeDesign.parts[index].partId) {
            let placed = appState.activeDesign.parts[index]

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(def.name)
                        .font(.caption.bold())
                        .foregroundStyle(BlueprintTheme.comYellow)
                    Text("Slot \(index + 1) of \(appState.activeDesign.parts.count)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }

                Spacer()

                if def.category == .fin || def.id == "rcs_block" {
                    Menu {
                        ForEach([2, 3, 4], id: \.self) { count in
                            Button("\(count)x \(def.category == .fin ? "Fins" : "RCS")") {
                                appState.setSymmetry(for: placed.id, symmetry: count)
                            }
                        }
                    } label: {
                        Text("\(placed.symmetry)x")
                            .font(.caption.monospaced().bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(BlueprintTheme.accentCyan.opacity(0.2))
                            .foregroundStyle(BlueprintTheme.accentCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .accessibilityLabel("\(def.name) symmetry \(placed.symmetry)x")
                }

                Button {
                    appState.moveParts(from: IndexSet(integer: index), to: index - 1)
                } label: {
                    Image(systemName: "arrow.up")
                }
                .disabled(index == 0)
                .accessibilityLabel("Move \(def.name) up toward nose")

                Button {
                    appState.moveParts(from: IndexSet(integer: index), to: index + 2)
                } label: {
                    Image(systemName: "arrow.down")
                }
                .disabled(index >= appState.activeDesign.parts.count - 1)
                .accessibilityLabel("Move \(def.name) down toward engine")

                Button(role: .destructive) {
                    let removeId = placed.id
                    selectedPartId = nil
                    appState.removePart(id: removeId)
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Remove \(def.name)")
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(BlueprintTheme.panel.opacity(0.95))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(BlueprintTheme.comYellow.opacity(0.6), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
