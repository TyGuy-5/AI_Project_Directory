import Foundation
import SwiftUI

@MainActor
final class PowerThermalInstrument: InstrumentPlugin {
    let power: PowerTelemetryManager
    let temperature: TemperatureTelemetryManager
    let location: LocationHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.powerThermal",
        title: "Power, PMU & Thermal",
        subtitle: "Battery wattage, PMU, thermal & local air temp",
        symbol: "bolt.batteryblock",
        accentHex: 0x0F8547,
        category: .siliconSystem,
        tags: [.silicon, .system, .field, .lowPower, .passive],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Unified battery, PMU wattage probe / 5%-step estimator, silicon thermal state envelope, and GPS-matched meteorological air temperature, dew point, and humidity.",
        hardwareSource: "IOKit AppleSmartBattery | UIDevice | ProcessInfo | Open-Meteo",
        usageTips: "Leave the app open across a 5% battery tick when IOKit is sandboxed to estimate wattage."
    )

    init(power: PowerTelemetryManager, temperature: TemperatureTelemetryManager, location: LocationHub) {
        self.power = power
        self.temperature = temperature
        self.location = location
    }

    var isRunning: Bool { power.isActive }
    func pause() { power.stop() }
    func resume() { power.start() }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(PowerThermalView(power: power, temperature: temperature, location: location, compact: compact))
    }
}
