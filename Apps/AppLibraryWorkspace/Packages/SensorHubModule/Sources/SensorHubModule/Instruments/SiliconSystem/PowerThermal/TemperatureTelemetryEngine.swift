import Foundation
import Combine
import Darwin

@MainActor
final class TemperatureTelemetryManager: ObservableObject {
    @Published var useFahrenheit: Bool = false
    @Published var isFetchingAmbient: Bool = false
    @Published var ambientTempC: Double? = nil
    @Published var apparentTempC: Double? = nil
    @Published var dewPointC: Double? = nil
    @Published var relativeHumidityPct: Double? = nil
    @Published var stationPressureHPa: Double? = nil
    @Published var ambientStatusText: String = "iPhone has no ambient air thermometer; tap Fetch for GPS meteorological telemetry."
    @Published var lastAmbientFetch: Date? = nil
    @Published var thermalEnvelopeHistory: [Double] = Array(repeating: 0, count: 60)

    private struct OpenMeteoResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double?
            let apparent_temperature: Double?
            let relative_humidity_2m: Double?
            let surface_pressure: Double?
        }
        let current: Current?
    }

    func recordThermalEnvelope(stateIndex: Int, batteryTempC: Double?) {
        let value = batteryTempC ?? Double(stateIndex)
        thermalEnvelopeHistory.append(value)
        if thermalEnvelopeHistory.count > 60 {
            thermalEnvelopeHistory.removeFirst()
        }
    }

    func estimatedDieEnvelopeRangeC(for stateIndex: Int) -> String {
        switch stateIndex {
        case 0: return useFahrenheit ? "68 - 95 F (Nominal)" : "20 - 35 C (Nominal)"
        case 1: return useFahrenheit ? "95 - 106 F (Elevated)" : "35 - 41 C (Elevated)"
        case 2: return useFahrenheit ? "106 - 115 F (Throttling)" : "41 - 46 C (Throttling)"
        default: return useFahrenheit ? "> 115 F (Critical)" : "> 46 C (Critical)"
        }
    }

    func formatTemp(_ celsius: Double?) -> String {
        guard let c = celsius else { return "--" }
        if useFahrenheit {
            let f = (c * 9.0 / 5.0) + 32.0
            return String(format: "%.1f F", f)
        }
        return String(format: "%.1f C", c)
    }

    private var fetchTask: Task<Void, Never>? = nil

    func fetchLocalAmbientTemperature(lat: Double?, lon: Double?) {
        guard let lat, let lon else {
            ambientStatusText = "Awaiting GPS coordinates to query local meteorological station."
            return
        }
        fetchTask?.cancel()
        isFetchingAmbient = true
        ambientStatusText = String(format: "Querying Open-Meteo (%.3f, %.3f)...", lat, lon)

        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,apparent_temperature,relative_humidity_2m,surface_pressure&timezone=auto"
        guard let url = URL(string: urlStr) else {
            isFetchingAmbient = false
            return
        }

        fetchTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isFetchingAmbient = false }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8.0
            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                try Task.checkCancellation()
                let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
                guard let cur = decoded.current else {
                    self.ambientStatusText = "No meteorological payload returned."
                    return
                }
                self.ambientTempC = cur.temperature_2m
                self.apparentTempC = cur.apparent_temperature
                self.relativeHumidityPct = cur.relative_humidity_2m
                self.stationPressureHPa = cur.surface_pressure

                if let t = cur.temperature_2m, let rh = cur.relative_humidity_2m, rh > 1.0 {
                    // Magnus-Tetens dew point approximation
                    let a = 17.27
                    let b = 237.7
                    let alpha = ((a * t) / (b + t)) + Darwin.log(rh / 100.0)
                    self.dewPointC = (b * alpha) / (a - alpha)
                } else {
                    self.dewPointC = nil
                }
                self.lastAmbientFetch = Date()
                self.ambientStatusText = "Local meteorological ambient telemetry locked (Open-Meteo)."
            } catch is CancellationError {
                // Superseded by newer request
            } catch {
                self.ambientStatusText = "Ambient query failed: \(error.localizedDescription)"
            }
        }
    }
}
