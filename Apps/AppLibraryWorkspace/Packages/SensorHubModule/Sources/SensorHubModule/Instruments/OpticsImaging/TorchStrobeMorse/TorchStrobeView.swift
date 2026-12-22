import SwiftUI

struct TorchStrobeView: View {
    @ObservedObject var flashlight: FlashlightLabManager
    let compact: Bool
    @State private var showLightbox: Bool = false

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    HStack(spacing: 8) {
        Button { flashlight.toggleTorch() } label: {
            Label(flashlight.isTorchOn && !flashlight.isStrobeActive && !flashlight.isMorseActive ? "Torch Off" : "Torch On", systemImage: flashlight.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: flashlight.isTorchOn && !flashlight.isStrobeActive && !flashlight.isMorseActive))

        Button { flashlight.toggleStrobe() } label: {
            Label(flashlight.isStrobeActive ? "Stop Strobe" : "Strobe RPM", systemImage: "bolt.circle")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LabActionButtonStyle(color: flashlight.isStrobeActive ? LabTheme.crimson : LabTheme.cobalt, isActive: flashlight.isStrobeActive))

        Button { showLightbox = true } label: {
            Label("Box", systemImage: "rectangle.inset.filled")
        }
        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
    }

    Text(flashlight.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)

    if !compact {
        HStack(spacing: 8) {
            MetricCell(label: "STROBE HZ", value: String(format: "%.2f Hz", flashlight.strobeHz))
            MetricCell(label: "EQUIV RPM", value: String(format: "%.0f RPM", flashlight.strobeRPM))
            MetricCell(label: "DUTY", value: String(format: "%.0f%%", flashlight.strobeDutyCycle * 100))
        }

        VStack(spacing: 6) {
            HStack {
                Text(String(format: "LED Output: %.0f%%", flashlight.brightness * 100)).font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                Button("÷2") { flashlight.multiplyStrobe(0.5) }.font(.system(size: 11, weight: .bold, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
                Button("×2") { flashlight.multiplyStrobe(2.0) }.font(.system(size: 11, weight: .bold, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
            }
            Slider(value: $flashlight.brightness, in: 0.05...1.0)
            Slider(value: $flashlight.strobeHz, in: 1.0...60.0, step: 0.25)
            HStack {
                Text("Duty Cycle").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Slider(value: $flashlight.strobeDutyCycle, in: 0.10...0.80, step: 0.05)
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("OPTICAL MORSE TRANSMITTER").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.amber)
                Spacer()
                Text("TX: \(flashlight.activeMorseSymbol)").font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            HStack(spacing: 8) {
                TextField("Morse Text", text: $flashlight.morseMessage).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                Button(flashlight.isMorseActive ? "Stop" : "Send") { flashlight.toggleMorse() }
                    .buttonStyle(LabActionButtonStyle(color: flashlight.isMorseActive ? LabTheme.crimson : LabTheme.amber, isActive: true))
                Button("SOS") { flashlight.toggleMorse(presetText: "SOS") }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson))
            }
            HStack {
                Text("Speed: \(Int(flashlight.morseWPM)) WPM").font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Slider(value: $flashlight.morseWPM, in: 5...20, step: 1)
            }
        }
        .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
    }
    }
        .fullScreenCover(isPresented: $showLightbox) {
            LightboxFullscreenView(flashlight: flashlight)
        }
    }
}
