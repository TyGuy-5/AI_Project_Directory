import SwiftUI

struct CalibrationCenterView: View {
    @ObservedObject var store: CalibrationStore
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    @State private var refSPLText = "60.0"
    @State private var refLuxText = "300.0"
    @State private var refBaroText = "1013.25"
    @State private var statusMsg = "Offsets are stamped into every CSV, JSON, GPX & report export."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "SPL OFF", value: String(format: "%+.1f dB", store.offsets.splOffsetDB), accent: LabTheme.crimson)
                MetricCell(label: "LUX OFF", value: String(format: "%+.0f lx", store.offsets.luxOffset), accent: LabTheme.teal)
                MetricCell(label: "BARO", value: String(format: "%+.2f hPa", store.offsets.barometerOffsetHPa), accent: LabTheme.cobalt)
            }

            if !compact {
                VStack(alignment: .leading, spacing: 10) {
                    // Sound level
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Sound Level (SPL Offset)")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(String(format: "%+.1f dB", store.offsets.splOffsetDB))
                                .font(.caption.monospacedDigit())
                        }
                        Slider(value: $store.offsets.splOffsetDB, in: -25...25, step: 0.5)
                        HStack {
                            TextField("Ref dB", text: $refSPLText)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.decimalPad)
                                .font(.caption.monospaced())
                            Button("Match Live SPL") {
                                guard let ref = Double(refSPLText),
                                      let live = context.audioSPLProvider?(), live.isActive else {
                                    statusMsg = "Start Acoustic FFT first to capture live SPL."
                                    return
                                }
                                store.calibrateSPL(currentRawDB: Double(live.estimatedSPL), referenceDB: ref)
                                statusMsg = String(format: "SPL calibrated (%+.1f dB).", store.offsets.splOffsetDB)
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson))
                        }
                    }

                    Divider()

                    // Lux
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Illuminance (Lux Scale & Offset)")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(String(format: "×%.3f  %+.0f lx", store.offsets.luxScale, store.offsets.luxOffset))
                                .font(.caption.monospacedDigit())
                        }
                        Slider(value: $store.offsets.luxScale, in: 0.5...2.0, step: 0.01)
                        Slider(value: $store.offsets.luxOffset, in: -500...500, step: 5)
                    }

                    Divider()

                    // Level
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Spirit Level Zero")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(String(format: "R %+.2f° · P %+.2f°", store.offsets.levelRollOffsetDeg, store.offsets.levelPitchOffsetDeg))
                                .font(.caption.monospacedDigit())
                        }
                        Button("Capture Current Surface as 0°") {
                            guard let m = context.motion, m.isActive else {
                                statusMsg = "Start MotionHub (Spirit Level / IMU) first."
                                return
                            }
                            store.zeroLevel(currentRollDeg: m.rollDeg, currentPitchDeg: m.pitchDeg)
                            statusMsg = "Level zero captured from live attitude."
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.copper))
                    }

                    Divider()

                    // Barometer
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Barometer Offset (hPa)")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(String(format: "%+.2f hPa", store.offsets.barometerOffsetHPa))
                                .font(.caption.monospacedDigit())
                        }
                        Slider(value: $store.offsets.barometerOffsetHPa, in: -30...30, step: 0.1)
                        HStack {
                            TextField("Ref hPa", text: $refBaroText)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.decimalPad)
                                .font(.caption.monospaced())
                            Button("Match Live QNH") {
                                guard let ref = Double(refBaroText),
                                      let kPa = context.motion?.pressureKPa else {
                                    statusMsg = "Start Motion/Barometer first to read live hPa."
                                    return
                                }
                                store.calibrateBarometer(currentRawHPa: kPa * 10.0, referenceHPa: ref)
                                statusMsg = String(format: "Barometer calibrated (%+.2f hPa).", store.offsets.barometerOffsetHPa)
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        }
                    }
                }
                .padding(10)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Text(store.stampHeaderComment())
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(3)

                HStack {
                    Text(statusMsg)
                        .font(.system(size: 10.5))
                        .foregroundStyle(LabTheme.secondaryText)
                    Spacer()
                    Button("Reset All") {
                        store.resetAll()
                        statusMsg = "Reset all calibration offsets to neutral."
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }
            }
        }
    }
}
