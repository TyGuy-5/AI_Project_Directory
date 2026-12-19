import SwiftUI

struct MacroBracketView: View {
    @ObservedObject var cameraExtras: CameraExtrasManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                MetricCell(label: "BRACKET", value: cameraExtras.isBracketing ? "RUNNING" : "READY")
            } else {
                macroFocusBracketSection
            }
        }
    }

private var macroFocusBracketSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            Text(cameraExtras.bracketStatusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
            Spacer()
            Button(cameraExtras.isBracketing ? "Stop" : "Run Bracket") {
                if cameraExtras.isBracketing { cameraExtras.stopAll() } else { cameraExtras.startFocusBracket() }
            }
            .buttonStyle(LabActionButtonStyle(color: cameraExtras.isBracketing ? LabTheme.crimson : LabTheme.teal, isActive: cameraExtras.isBracketing, filledWhenInactive: true))
        }
        HStack {
            Text(String(format: "Near: %.2f", cameraExtras.nearPosition)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
            Slider(value: $cameraExtras.nearPosition, in: 0.0...0.95)
        }
        HStack {
            Text(String(format: "Far: %.2f", cameraExtras.farPosition)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
            Slider(value: $cameraExtras.farPosition, in: 0.05...1.0)
        }
        HStack {
            Stepper("Slices: \(cameraExtras.bracketSteps)", value: $cameraExtras.bracketSteps, in: 2...15).font(.system(size: 12, weight: .semibold))
            Spacer()
            Toggle("Photos", isOn: $cameraExtras.saveBracketsToPhotos).font(.system(size: 12, weight: .semibold)).fixedSize()
        }
        if !cameraExtras.lastThumbnails.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(cameraExtras.lastThumbnails.enumerated()), id: \.offset) { _, img in
                        Image(uiImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}
}
