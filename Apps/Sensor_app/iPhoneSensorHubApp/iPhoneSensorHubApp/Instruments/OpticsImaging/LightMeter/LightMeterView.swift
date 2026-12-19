import SwiftUI

struct LightMeterView: View {
    @ObservedObject var optical: OpticalDepthManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    if optical.mode == .lightMeter { optical.setMode(.off) }
                    else { optical.setMode(.lightMeter) }
                } label: {
                    Label(optical.mode == .lightMeter ? "Stop Meter" : "Light Meter", systemImage: "sun.max")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, isActive: optical.mode == .lightMeter))

                Button {
                    if optical.mode == .photometerSweep { optical.setMode(.off) }
                    else { optical.setMode(.photometerSweep) }
                } label: {
                    Label(optical.mode == .photometerSweep ? "Stop Sweep" : "4-Lens Lux", systemImage: "camera.filters")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: optical.mode == .photometerSweep))
            }
            if !compact {
                if optical.mode == .photometerSweep {
                    photometerSection
                } else {
                    lightMeterSection
                }
            }
        }
    }

private var lightMeterSection: some View {
    let res = optical.computedExposureResult()
    let lux = optical.activeLuxForLightMeter

    return VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 8) {
            MetricCell(label: "MEASURED LUX", value: LabFormatters.formatLux(lux))
            MetricCell(label: "EV100", value: String(format: "%.2f EV", res.ev100))
        }
        HStack(spacing: 8) {
            exposureSolutionBox(title: "ISO", value: "\(Int(res.iso.rounded()))", isSolved: optical.lightMeterPriority == .isoPriority)
            exposureSolutionBox(title: "SHUTTER", value: OpticalDepthManager.formatShutter(res.shutter), isSolved: optical.lightMeterPriority == .aperturePriority)
            exposureSolutionBox(title: "F-STOP", value: String(format: "f/%.1f", res.aperture), isSolved: optical.lightMeterPriority == .shutterPriority)
        }
        LabSegmentBar(items: LightMeterPriority.allCases, selection: $optical.lightMeterPriority, title: \.rawValue, accent: LabTheme.teal)
        VStack(alignment: .leading, spacing: 10) {
            if optical.lightMeterPriority != .isoPriority {
                parameterChipStrip(label: "TARGET ISO: \(Int(optical.meterISO))", values: OpticalDepthManager.standardISOs, active: optical.meterISO, format: { "\(Int($0))" }, onPick: { optical.meterISO = $0 })
            }
            if optical.lightMeterPriority != .shutterPriority {
                parameterChipStrip(label: String(format: "TARGET APERTURE: f/%.1f", optical.meterAperture), values: OpticalDepthManager.standardApertures, active: optical.meterAperture, format: { String(format: "f/%.1f", $0) }, onPick: { optical.meterAperture = $0 })
            }
            if optical.lightMeterPriority != .aperturePriority {
                parameterChipStrip(label: "TARGET SHUTTER: \(OpticalDepthManager.formatShutter(optical.meterShutterSeconds))", values: OpticalDepthManager.standardShutters, active: optical.meterShutterSeconds, format: { OpticalDepthManager.formatShutter($0) }, onPick: { optical.meterShutterSeconds = $0 })
            }
            HStack {
                Text(String(format: "EV Comp: %+.1f", optical.meterEVComp)).font(.system(size: 11, weight: .bold, design: .monospaced))
                Slider(value: $optical.meterEVComp, in: -3.0...3.0, step: 0.33)
            }
            Toggle("Manual Lux Override", isOn: $optical.meterUseManualLux).font(.system(size: 12, weight: .semibold))
            if optical.meterUseManualLux {
                HStack {
                    Text(LabFormatters.formatLux(optical.meterManualLux)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
                    Slider(value: $optical.meterManualLux, in: 1...50000)
                }
            }
        }
    }
}

private func parameterChipStrip(label: String, values: [Double], active: Double, format: @escaping (Double) -> String, onPick: @escaping (Double) -> Void) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(label).font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(values, id: \.self) { val in
                    Button(format(val)) { onPick(val) }
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(abs(active - val) < 1e-6 ? LabTheme.cobalt : LabTheme.wellSurface)
                        .foregroundStyle(abs(active - val) < 1e-6 ? .white : LabTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}

private func exposureSolutionBox(title: String, value: String, isSolved: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(isSolved ? "\(title) (CALC)" : title)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(isSolved ? .white.opacity(0.85) : LabTheme.secondaryText)
        Text(value)
            .font(.system(size: 17, weight: .bold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(isSolved ? .white : LabTheme.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(isSolved ? LabTheme.teal : LabTheme.wellSurface)
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSolved ? LabTheme.teal : LabTheme.hairline, lineWidth: 1))
    .clipShape(RoundedRectangle(cornerRadius: 10))
}

private var photometerSection: some View {
    let orderedIDs = ["back-wide", "back-ultra", "back-tele", "front-true"]
    return VStack(alignment: .leading, spacing: 10) {
        Text("ACTIVE LENS: \(optical.activeSweepLensName)")
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(LabTheme.teal)
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(orderedIDs, id: \.self) { id in photometerLensTile(id: id) }
        }
    }
}

@ViewBuilder
private func photometerLensTile(id: String) -> some View {
    if let r = optical.lensReadings[id] {
        let shutterDenom = 1.0 / Swift.max(r.shutterSeconds, 1e-6)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle().fill(LabFormatters.kelvinSwatchColor(Double(r.kelvin))).frame(width: 9, height: 9).overlay(Circle().stroke(LabTheme.hairline, lineWidth: 1))
                Text(r.label).font(.system(size: 12, weight: .bold)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                Spacer()
                Text(r.positionLabel).font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.teal)
            }
            Text(LabFormatters.formatLux(r.lux)).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
            Text(String(format: "%.1f fc | EV %.1f | ISO %.0f", r.footCandles, r.ev100, r.iso)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
            Text(String(format: "%.0fK | Tint %+.0f | %.0f MK-1", r.kelvin, r.tint, r.mireds)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.teal).lineLimit(1)
            Text(String(format: "RGB %.1f/%.1f/%.1f | 1/%.0fs", r.redGain, r.greenGain, r.blueGain, shutterDenom)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
        }
        .padding(10)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    } else {
        VStack(alignment: .leading, spacing: 4) {
            Text(id).font(.system(size: 12, weight: .bold))
            Text("Sampling...").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
}
