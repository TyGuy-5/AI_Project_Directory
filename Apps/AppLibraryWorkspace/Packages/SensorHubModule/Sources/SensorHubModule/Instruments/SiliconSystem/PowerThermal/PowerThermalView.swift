import SwiftUI

extension PowerTelemetryManager {
    var thermalColor: Color {
        switch thermalLevelIndex {
        case 0: return LabTheme.emerald
        case 1: return LabTheme.amber
        case 2: return LabTheme.copper
        case 3: return LabTheme.crimson
        default: return LabTheme.secondaryText
        }
    }
}

enum PowerThermalTab: String, CaseIterable, Identifiable {
    case power = "Power & PMU"
    case thermal = "Thermal & Air"
    var id: String { rawValue }
}

struct PowerThermalView: View {
    @ObservedObject var power: PowerTelemetryManager
    @ObservedObject var temperature: TemperatureTelemetryManager
    @ObservedObject var location: LocationHub
    let compact: Bool
    @State private var powerTab: PowerThermalTab = .power

    var body: some View {
let wattValueText: String = {
    if let w = power.netWatts { return String(format: "%+.2f W", w) }
    if let ceilW = power.estimatedUpperBoundW { return String(format: "< %.1f W", ceilW) }
    return "-- W"
}()

return VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 8) {
            MetricCell(label: "BATTERY", value: "\(power.batteryPercent)% · \(power.batteryStateText)")
            MetricCell(label: power.isDirectPMUAvailable ? "NET WATTS" : "EST WATTS", value: wattValueText)
            MetricCell(label: "THERMAL", value: power.thermalStateText, accent: power.thermalColor)
        }

        if !compact {
            LabSegmentBar(items: PowerThermalTab.allCases, selection: $powerTab, title: \.rawValue, accent: powerTab == .power ? LabTheme.emerald : LabTheme.crimson)

            if powerTab == .power {
                powerDetailRows
                SparklineChartView(
                    values: power.wattageHistory,
                    color: LabTheme.emerald,
                    title: power.isDirectPMUAvailable ? "LIVE PMU POWER (WATTS)" : "ESTIMATED POWER RATE (WATTS)",
                    unit: "W"
                )
                Text(power.pmuAccessMode)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            } else {
                HStack(spacing: 8) {
                    MetricCell(label: "INTERNAL PROBE", value: power.batteryTempC != nil ? temperature.formatTemp(power.batteryTempC) : "Sandboxed")
                    MetricCell(label: "LOCAL AIR", value: temperature.formatTemp(temperature.ambientTempC))
                    MetricCell(label: "FEELS LIKE", value: temperature.formatTemp(temperature.apparentTempC))
                }
                HStack(spacing: 8) {
                    MetricCell(label: "DIE ENVELOPE", value: temperature.estimatedDieEnvelopeRangeC(for: power.thermalLevelIndex))
                    MetricCell(label: "DEW POINT", value: temperature.formatTemp(temperature.dewPointC))
                }
                HStack(spacing: 8) {
                    MetricCell(label: "HUMIDITY", value: temperature.relativeHumidityPct.map { String(format: "%.0f%%", $0) } ?? "--")
                    MetricCell(label: "STATION PRESS", value: temperature.stationPressureHPa.map { String(format: "%.1f hPa", $0) } ?? "--")
                }
                HStack(spacing: 8) {
                    Button {
                        temperature.fetchLocalAmbientTemperature(lat: location.latitude, lon: location.longitude)
                    } label: {
                        Label(temperature.isFetchingAmbient ? "Querying..." : "Fetch Local Air Temp", systemImage: "cloud.sun")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson))
                    .disabled(temperature.isFetchingAmbient)

                    Button(temperature.useFahrenheit ? "°F" : "°C") {
                        temperature.useFahrenheit.toggle()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }
                SparklineChartView(
                    values: temperature.thermalEnvelopeHistory,
                    color: power.thermalColor,
                    title: power.batteryTempC != nil ? "INTERNAL BATTERY TEMP (C)" : "THERMAL STATE INDEX (0-3)",
                    unit: power.batteryTempC != nil ? "C" : "lvl"
                )
                Text(temperature.ambientStatusText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            }
        }
    }
    }

    private var powerDetailRows: some View {
    let voltText = power.voltageV.map { String(format: "%.2f V", $0) } ?? "--"
    let ampText = power.amperageA.map { String(format: "%+.2f A", $0) } ?? "--"
    let tempText = power.batteryTempC.map { temperature.formatTemp($0) } ?? (power.isLowPowerMode ? "Low Power ON" : "Std Mode")
    let adapterOrTimer = power.adapterWatts.map { String(format: "%.0f W PD", $0) } ?? "\(power.stepElapsedSec)s step"
    let cycleOrEta = power.cycleCount.map { "\($0) cycles" } ?? power.estimatedTimeRemainingText

    return HStack(spacing: 8) {
        MetricCell(label: power.isDirectPMUAvailable ? "VOLT / AMP" : "STEP TIMER", value: power.isDirectPMUAvailable ? "\(voltText) / \(ampText)" : adapterOrTimer)
        MetricCell(label: power.isDirectPMUAvailable ? "BATT TEMP" : "POWER MODE", value: tempText)
        MetricCell(label: power.isDirectPMUAvailable ? "CYCLES" : "EST TIME", value: cycleOrEta)
    }
}
}
