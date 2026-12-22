import SwiftUI

struct ArcReactorView: View {
    let state: ReactorState
    var size: CGFloat = 42

    private var accentColor: Color {
        switch state {
        case .standby: HUDTheme.cyan
        case .listening: HUDTheme.emerald
        case .analyzing: HUDTheme.amber
        case .speaking: HUDTheme.cyan
        case .scanning: HUDTheme.starkBlue
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let speed: Double = switch state {
            case .standby: 0.5
            case .listening: 1.8
            case .analyzing: 3.2
            case .speaking: 2.2
            case .scanning: 2.6
            }
            let angleOuter = Angle.degrees((t * 40 * speed).truncatingRemainder(dividingBy: 360))
            let angleInner = Angle.degrees((-t * 65 * speed).truncatingRemainder(dividingBy: 360))
            let pulse = state == .speaking || state == .listening
                ? 0.85 + 0.15 * sin(t * 7.0)
                : 0.92 + 0.08 * sin(t * 2.5)

            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.2), lineWidth: 1.5)
                    .frame(width: size, height: size)

                Circle()
                    .trim(from: 0.05, to: 0.42)
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: size * 0.92, height: size * 0.92)
                    .rotationEffect(angleOuter)

                Circle()
                    .trim(from: 0.55, to: 0.92)
                    .stroke(accentColor.opacity(0.85), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: size * 0.92, height: size * 0.92)
                    .rotationEffect(angleOuter)

                Circle()
                    .trim(from: 0.1, to: 0.72)
                    .stroke(HUDTheme.starkBlue, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    .frame(width: size * 0.66, height: size * 0.66)
                    .rotationEffect(angleInner)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white, accentColor, accentColor.opacity(0.1)],
                            center: .center,
                            startRadius: 1,
                            endRadius: size * 0.25
                        )
                    )
                    .frame(width: size * 0.34, height: size * 0.34)
                    .scaleEffect(pulse)
                    .shadow(color: accentColor.opacity(0.9), radius: 8)
            }
        }
        .frame(width: size, height: size)
    }
}
