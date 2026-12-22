#if HEALTHKIT_ENABLED
import Combine
import Foundation
import HealthKit

// MARK: - HealthKit Read-Only Telemetry Inspector

struct HealthMetricRow: Identifiable, Sendable {
    let id: String
    let label: String
    let sourceNote: String
    let valueText: String
}

@MainActor
final class HealthKitPlugin: ObservableObject {
    let id = "plugin.healthKit"
    var isRunning: Bool { isQuerying }

    @Published var isAvailable: Bool = HKHealthStore.isHealthDataAvailable()
    @Published var isAuthorized: Bool = false
    @Published var isQuerying: Bool = false
    @Published var statusText: String = HKHealthStore.isHealthDataAvailable() ? "Tap Authorize & Read" : "HealthKit unavailable on this device"
    @Published var metrics: [HealthMetricRow] = []

    private let store = HKHealthStore()

    private var readTypes: Set<HKObjectType> {
        var set: Set<HKObjectType> = []
        let qtyIDs: [HKQuantityTypeIdentifier] = [
            .stepCount,
            .walkingSpeed,
            .walkingStepLength,
            .walkingAsymmetryPercentage,
            .walkingDoubleSupportPercentage,
            .appleWalkingSteadiness,
            .headphoneAudioExposure,
            .heartRate,
            .restingHeartRate,
            .heartRateVariabilitySDNN,
            .oxygenSaturation
        ]
        for q in qtyIDs {
            if let t = HKQuantityType.quantityType(forIdentifier: q) { set.insert(t) }
        }
        return set
    }

    func authorizeAndFetch() {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusText = "HealthKit unavailable here"
            return
        }
        isQuerying = true
        statusText = "Requesting HealthKit read permission..."
        store.requestAuthorization(toShare: nil, read: readTypes) { [weak self] success, error in
            let errText = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let errText {
                    self.isQuerying = false
                    self.statusText = "Auth error: \(errText)"
                    return
                }
                self.isAuthorized = success
                await self.fetchAllMetrics()
            }
        }
    }

    private func fetchAllMetrics() async {
        statusText = "Querying HealthKit store..."
        var rows: [HealthMetricRow] = []

        // Today cumulative steps
        if let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) {
            let steps = await queryTodaySum(type: stepType, unit: .count())
            rows.append(HealthMetricRow(
                id: "steps",
                label: "Steps Today",
                sourceNote: "iPhone / Watch",
                valueText: steps.map { String(format: "%.0f", $0) } ?? "--"
            ))
        }

        let specs: [(HKQuantityTypeIdentifier, String, String, HKUnit, String)] = [
            (.walkingSpeed, "Walking Speed", "iPhone", HKUnit.meter().unitDivided(by: .second()), "%.2f m/s"),
            (.walkingStepLength, "Step Length", "iPhone", .meter(), "%.2f m"),
            (.walkingAsymmetryPercentage, "Walking Asymmetry", "iPhone", .percent(), "%.1f%%"),
            (.walkingDoubleSupportPercentage, "Double Support", "iPhone", .percent(), "%.1f%%"),
            (.appleWalkingSteadiness, "Walking Steadiness", "iPhone", .percent(), "%.0f%%"),
            (.headphoneAudioExposure, "Headphone Audio", "iPhone", .decibelAWeightedSoundPressureLevel(), "%.1f dBA"),
            (.heartRate, "Heart Rate", "Watch / Ext", HKUnit.count().unitDivided(by: .minute()), "%.0f BPM"),
            (.restingHeartRate, "Resting HR", "Watch / Ext", HKUnit.count().unitDivided(by: .minute()), "%.0f BPM"),
            (.heartRateVariabilitySDNN, "HRV (SDNN)", "Watch / Ext", .secondUnit(with: .milli), "%.0f ms"),
            (.oxygenSaturation, "Blood Oxygen (SpO2)", "Watch / Ext", .percent(), "%.0f%%")
        ]

        for (id, label, src, unit, fmt) in specs {
            if let qType = HKQuantityType.quantityType(forIdentifier: id) {
                let raw = await queryLatestSample(type: qType, unit: unit)
                let scaled = (unit == .percent() ? raw.map { $0 * 100.0 } : raw)
                rows.append(HealthMetricRow(
                    id: id.rawValue,
                    label: label,
                    sourceNote: src,
                    valueText: scaled.map { String(format: fmt, $0) } ?? "--"
                ))
            }
        }

        metrics = rows
        isQuerying = false
        let populated = rows.filter { $0.valueText != "--" }.count
        statusText = "Loaded \(populated)/\(rows.count) metrics (read-only)"
    }

    private func queryTodaySum(type: HKQuantityType, unit: HKUnit) async -> Double? {
        await withCheckedContinuation { cont in
            let start = Calendar.current.startOfDay(for: Date())
            let pred = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
            let q = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: pred, options: .cumulativeSum) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }

    private func queryLatestSample(type: HKQuantityType, unit: HKUnit) async -> Double? {
        await withCheckedContinuation { cont in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let q = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                let val = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
                cont.resume(returning: val)
            }
            store.execute(q)
        }
    }

    func pause() { isQuerying = false }
    func resume() {}

}
#endif
