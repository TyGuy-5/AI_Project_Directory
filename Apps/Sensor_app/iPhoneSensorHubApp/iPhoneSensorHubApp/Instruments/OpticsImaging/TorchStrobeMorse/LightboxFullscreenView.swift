import SwiftUI
import UIKit

struct LightboxFullscreenView: View {
    @ObservedObject var flashlight: FlashlightLabManager
    @Environment(\.dismiss) private var dismiss
    @State private var previousBrightness: CGFloat = 0.5

    var body: some View {
        ZStack {
            kelvinColor(flashlight.lightboxKelvin).ignoresSafeArea()
            VStack {
                HStack {
                    Text(String(format: "SCREEN LIGHTBOX | %.0f K", flashlight.lightboxKelvin))
                        .font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.black).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16)
                Spacer()
                VStack(spacing: 8) {
                    Slider(value: $flashlight.lightboxKelvin, in: 2200...9000, step: 100)
                    HStack {
                        Text("2200K Warm"); Spacer(); Text("5500K Daylight"); Spacer(); Text("9000K Cool")
                    }
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.black)
                }
                .padding(14).background(Color.white.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 12)).padding(16)
            }
        }
        .onAppear {
            previousBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1.0
        }
        .onDisappear {
            UIScreen.main.brightness = previousBrightness
        }
    }

    private func kelvinColor(_ kelvin: Double) -> Color {
        let k = Swift.max(1800.0, Swift.min(kelvin, 10000.0)) / 100.0
        let r = k <= 66 ? 255.0 : Swift.min(Swift.max(329.698727 * Darwin.pow(k - 60.0, -0.1332047592), 0), 255)
        let g = k <= 66 ? Swift.min(Swift.max(99.4708025861 * Darwin.log(k) - 161.1195681661, 0), 255) : Swift.min(Swift.max(288.1221695283 * Darwin.pow(k - 60.0, -0.0755148492), 0), 255)
        let b = k >= 66 ? 255.0 : (k <= 19 ? 0.0 : Swift.min(Swift.max(138.5177312231 * Darwin.log(k - 10.0) - 305.0447927307, 0), 255))
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }
}
