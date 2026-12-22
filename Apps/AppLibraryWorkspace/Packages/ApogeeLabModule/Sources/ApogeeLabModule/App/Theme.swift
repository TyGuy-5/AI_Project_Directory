import SwiftUI

enum BlueprintTheme {
    static let background = Color(red: 0.04, green: 0.08, blue: 0.14)
    static let panel = Color(red: 0.07, green: 0.12, blue: 0.21)
    static let panelBorder = Color(red: 0.16, green: 0.30, blue: 0.48)
    static let gridLine = Color(red: 0.12, green: 0.24, blue: 0.40).opacity(0.45)

    static let accentCyan = Color(red: 0.22, green: 0.78, blue: 0.98)
    static let comYellow = Color(red: 0.98, green: 0.78, blue: 0.18)
    static let cpRed = Color(red: 0.98, green: 0.34, blue: 0.34)
    static let okGreen = Color(red: 0.22, green: 0.85, blue: 0.52)
    static let warnAmber = Color(red: 0.98, green: 0.64, blue: 0.18)
    static let textPrimary = Color(red: 0.91, green: 0.96, blue: 1.0)
    static let textSecondary = Color(red: 0.58, green: 0.70, blue: 0.84)
}

struct BlueprintCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(BlueprintTheme.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(BlueprintTheme.panelBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    func blueprintCard() -> some View {
        modifier(BlueprintCardModifier())
    }
}