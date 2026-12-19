import SwiftUI

struct LabActionButtonStyle: ButtonStyle {
    var color: Color
    var isActive: Bool = false
    var filledWhenInactive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let solid = isActive || filledWhenInactive
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .frame(minHeight: LabTheme.minTap)
            .padding(.horizontal, 12)
            .background(solid ? color : color.opacity(0.11))
            .foregroundStyle(solid ? .white : color)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(solid ? Color.clear : color.opacity(0.24), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
