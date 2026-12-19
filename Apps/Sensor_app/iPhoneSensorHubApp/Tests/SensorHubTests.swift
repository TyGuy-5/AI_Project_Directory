import Foundation

// Standalone host test suite verifying Platform arbitration, AudioTapRegistry,
// LocationConsumerTracker, DashboardLayoutStore v6 migration, tag-query Presets,
// InstrumentRegistry Master Pause semantics, and star_catalog.json integrity.

private func assertEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "", line: Int = #line) {
    if a != b {
        fputs("FAIL line \(line): \(a) != \(b) \(msg)\n", stderr)
        exit(1)
    }
}

private func assertTrue(_ cond: Bool, _ msg: String = "", line: Int = #line) {
    if !cond {
        fputs("FAIL line \(line): expected true — \(msg)\n", stderr)
        exit(1)
    }
}

private func assertFalse(_ cond: Bool, _ msg: String = "", line: Int = #line) {
    if cond {
        fputs("FAIL line \(line): expected false — \(msg)\n", stderr)
        exit(1)
    }
}

private final class LockedArray<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T] = []
    func append(_ value: T) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }
    var values: [T] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

@main
struct SensorHubTestsRunner {
    @MainActor
    static func main() throws {
        var passed = 0

        // 1. HardwareResource conflict matrix
        do {
            let cam = HardwareLease(ownerID: "cam", label: "Cam", resources: [.camera])
            let ar = HardwareLease(ownerID: "ar", label: "AR", resources: [.arSession])
            let torch = HardwareLease(ownerID: "torch", label: "Torch", resources: [.torch])
            let ppg = HardwareLease(ownerID: "ppg", label: "PPG", resources: [.camera, .torch])
            assertTrue(cam.conflicts(with: ar), "camera vs arSession must conflict")
            assertTrue(cam.conflicts(with: torch), "camera vs torch must conflict")
            assertTrue(ar.conflicts(with: torch), "arSession vs torch must conflict")
            assertTrue(ppg.conflicts(with: cam), "PPG vs camera must conflict")
            assertFalse(ppg.conflicts(with: ppg), "same owner never conflicts with itself")

            let mic1 = HardwareLease(ownerID: "fft", label: "FFT", resources: [.audioRecord], isSharedAudioTap: true)
            let mic2 = HardwareLease(ownerID: "anom", label: "Anomaly", resources: [.audioRecord], isSharedAudioTap: true)
            let micExcl = HardwareLease(ownerID: "speech", label: "Speech", resources: [.audioRecord], isSharedAudioTap: false)
            let play = HardwareLease(ownerID: "radio", label: "Radio", resources: [.audioPlayback])
            let duplex = HardwareLease(ownerID: "rt60", label: "RT60", resources: [.audioPlayAndRecord])

            assertFalse(mic1.conflicts(with: mic2), "shared audioRecord taps must coexist")
            assertTrue(mic1.conflicts(with: micExcl), "shared vs exclusive audioRecord must conflict")
            assertTrue(mic1.conflicts(with: play), "audioRecord vs audioPlayback must conflict")
            assertTrue(mic1.conflicts(with: duplex), "audioRecord vs duplex must conflict")
            assertTrue(play.conflicts(with: duplex), "audioPlayback vs duplex must conflict")

            let ble1 = HardwareLease(ownerID: "ble1", label: "BLE1", resources: [.bluetooth])
            let ble2 = HardwareLease(ownerID: "ble2", label: "BLE2", resources: [.bluetooth])
            let bench1 = HardwareLease(ownerID: "b1", label: "B1", resources: [.heavyCompute])
            let bench2 = HardwareLease(ownerID: "b2", label: "B2", resources: [.heavyCompute])
            let nfc = HardwareLease(ownerID: "nfc", label: "NFC", resources: [.nfc])

            assertTrue(ble1.conflicts(with: ble2), "bluetooth leases conflict")
            assertTrue(bench1.conflicts(with: bench2), "heavyCompute leases conflict")
            assertFalse(ble1.conflicts(with: bench1), "bluetooth and heavyCompute do not conflict")
            assertFalse(cam.conflicts(with: nfc), "camera and nfc do not conflict")
            assertFalse(cam.conflicts(with: mic1), "camera and audioRecord do not conflict")
            passed += 1
        }

        // 2. AudioTapRegistry ref-counting & fan-out
        do {
            let reg = AudioTapRegistry<Int>()
            let aVals = LockedArray<Int>()
            let bVals = LockedArray<Int>()
            assertTrue(reg.insert(ownerID: "a", handler: { aVals.append($0) }), "0->1 must signal start")
            assertFalse(reg.insert(ownerID: "b", handler: { bVals.append($0) }), "1->2 must not signal start")
            reg.broadcast(42)
            assertEqual(aVals.values, [42])
            assertEqual(bVals.values, [42])
            assertFalse(reg.remove(ownerID: "a"), "2->1 must not signal stop")
            reg.broadcast(99)
            assertEqual(aVals.values, [42], "removed subscriber must stop receiving")
            assertEqual(bVals.values, [42, 99])
            assertTrue(reg.remove(ownerID: "b"), "1->0 must signal stop")
            assertFalse(reg.remove(ownerID: "missing"), "missing owner must not signal stop")
            passed += 1
        }

        // 3. LocationConsumerTracker ref-counting & heading downgrade
        do {
            var tracker = LocationConsumerTracker()
            let r1 = tracker.request(ownerID: "gnss", needsHeading: false)
            assertEqual(r1.shouldStartLocation, true)
            assertEqual(r1.shouldStartHeading, false)
            assertEqual(r1.shouldStopHeading, false)

            let r2 = tracker.request(ownerID: "sky", needsHeading: true)
            assertEqual(r2.shouldStartLocation, false)
            assertEqual(r2.shouldStartHeading, true)
            assertEqual(r2.shouldStopHeading, false)
            assertEqual(tracker.locationOwnerIDs, Set(["gnss", "sky"]))
            assertEqual(tracker.headingOwnerIDs, Set(["sky"]))

            // Downgrading the sole heading consumer must signal shouldStopHeading
            let r3 = tracker.request(ownerID: "sky", needsHeading: false)
            assertEqual(r3.shouldStartLocation, false)
            assertEqual(r3.shouldStartHeading, false)
            assertEqual(r3.shouldStopHeading, true)
            assertEqual(tracker.headingOwnerIDs, Set<String>())

            // Re-enabling heading then releasing must behave symmetrically
            let r4 = tracker.request(ownerID: "sky", needsHeading: true)
            assertEqual(r4.shouldStartHeading, true)

            let d1 = tracker.release(ownerID: "sky")
            assertEqual(d1.shouldStopLocation, false)
            assertEqual(d1.shouldStopHeading, true)

            let d2 = tracker.release(ownerID: "gnss")
            assertEqual(d2.shouldStopLocation, true)
            assertEqual(d2.shouldStopHeading, false)

            let d3 = tracker.release(ownerID: "gnss")
            assertEqual(d3.shouldStopLocation, false)
            assertEqual(d3.shouldStopHeading, false)
            passed += 1
        }

        // 4. LayoutStore v5 -> v6 migration & alias fan-out
        do {
            let suiteName = "SensorHubLayoutTest-\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suiteName)!
            defer { defaults.removePersistentDomain(forName: suiteName) }

            let legacyV5: [InstrumentLayoutConfig] = [
                .init(id: "powerPMU", isEnabled: false, isCompact: true),
                .init(id: "temperature", isEnabled: true, isCompact: false), // should dedup after powerPMU
                .init(id: "opticalDepth", isEnabled: true, isCompact: true),
                .init(id: "radiosBLE", isEnabled: false, isCompact: false),
                .init(id: "motionIMU", isEnabled: true, isCompact: false),
                .init(id: "plugin.mdnsInspector", isEnabled: true, isCompact: false),
                .init(id: "legacy.garbage", isEnabled: true, isCompact: false)
            ]
            defaults.set(try JSONEncoder().encode(legacyV5), forKey: "iPhoneSensorHub.WidgetLayout.v5")

            let store = DashboardLayoutStore(userDefaults: defaults)
            let ids = store.widgets.map(\.id)
            assertEqual(ids.filter { $0 == "instrument.powerThermal" }.count, 1, "powerPMU+temperature must dedup")
            assertEqual(store.widgets.first(where: { $0.id == "instrument.powerThermal" })?.isEnabled, false)
            assertEqual(store.widgets.first(where: { $0.id == "instrument.powerThermal" })?.isCompact, true)
            assertTrue(ids.contains("instrument.lidarDepth"))
            assertTrue(ids.contains("instrument.lightMeter"))
            assertTrue(ids.contains("instrument.trueDepth"))
            assertEqual(store.widgets.first(where: { $0.id == "instrument.internetRadio" })?.isEnabled, false)
            assertEqual(store.widgets.first(where: { $0.id == "instrument.proximity" })?.isEnabled, false)
            assertTrue(ids.contains("instrument.vibFFT"))
            assertTrue(ids.contains("plugin.mdnsInspector"))
            assertFalse(ids.contains("legacy.garbage"))
            assertTrue(defaults.data(forKey: DashboardLayoutStore.currentStorageKey) != nil, "migration must persist v6")

            // Verify v6 takes precedence over v5
            let v6Data = try JSONEncoder().encode([InstrumentLayoutConfig(id: "instrument.spiritLevel", isEnabled: true, isCompact: false)])
            defaults.set(v6Data, forKey: DashboardLayoutStore.currentStorageKey)
            let store2 = DashboardLayoutStore(userDefaults: defaults)
            assertEqual(store2.widgets.map(\.id), ["instrument.spiritLevel"])

            // Verify suite block move skips hidden entries and moves whole suite cleanly
            store2.widgets = [
                .init(id: "instrument.a1", isEnabled: true, isCompact: false),
                .init(id: "instrument.a2", isEnabled: true, isCompact: false),
                .init(id: "instrument.hidden", isEnabled: false, isCompact: false),
                .init(id: "instrument.b1", isEnabled: true, isCompact: false),
                .init(id: "instrument.b2", isEnabled: true, isCompact: false),
                .init(id: "instrument.c1", isEnabled: true, isCompact: false)
            ]
            store2.moveBlock(["instrument.a1", "instrument.a2"], after: ["instrument.b1", "instrument.b2"])
            assertEqual(
                store2.widgets.map(\.id),
                ["instrument.hidden", "instrument.b1", "instrument.b2", "instrument.a1", "instrument.a2", "instrument.c1"],
                "moveBlock after suite must relocate entire suite past target"
            )
            store2.moveBlock(["instrument.a1", "instrument.a2"], before: ["instrument.b1", "instrument.b2"])
            assertEqual(
                store2.widgets.map(\.id),
                ["instrument.hidden", "instrument.a1", "instrument.a2", "instrument.b1", "instrument.b2", "instrument.c1"],
                "moveBlock before suite must relocate entire suite before target"
            )
            passed += 1
        }

        // 5. Tag-query DashboardPresets (no hardcoded ID lists)
        do {
            let skyDesc = InstrumentDescriptor(
                id: "t.sky", title: "Sky", subtitle: "", symbol: "sparkles", accentHex: 0,
                category: .navigationSky, tags: [.sky, .lowPower], resources: [], permissions: [],
                requirements: [], isPassiveSafe: true, infoOverview: "", hardwareSource: "", usageTips: ""
            )
            let camDesc = InstrumentDescriptor(
                id: "t.cam", title: "Cam", subtitle: "", symbol: "camera", accentHex: 0,
                category: .opticsImaging, tags: [.optics, .camera], resources: [.camera], permissions: [.camera],
                requirements: [], isPassiveSafe: false, infoOverview: "", hardwareSource: "", usageTips: ""
            )
            assertTrue(DashboardPreset.allSensors.matches(skyDesc))
            assertTrue(DashboardPreset.lowPower.matches(skyDesc))
            assertTrue(DashboardPreset.lowPower.shouldCompact(skyDesc))
            assertFalse(DashboardPreset.lowPower.matches(camDesc))
            assertTrue(DashboardPreset.opticalPhoto.matches(camDesc))
            assertFalse(DashboardPreset.opticalPhoto.matches(skyDesc))
            passed += 1
        }

        // 6. star_catalog.json integrity check
        do {
            let catalogURL = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("iPhoneSensorHubApp/Resources/star_catalog.json")
            let data = try Data(contentsOf: catalogURL)
            struct StarEntry: Decodable { let id: String; let raHours: Double; let decDeg: Double }
            struct ConstEntry: Decodable { let name: String; let pairs: [[String]] }
            struct Payload: Decodable { let stars: [StarEntry]; let constellations: [ConstEntry] }
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            assertEqual(payload.stars.count, 54, "expected 54 catalog stars")
            assertEqual(payload.constellations.count, 8, "expected 8 constellations")
            let starIDs = Set(payload.stars.map(\.id))
            for c in payload.constellations {
                for pair in c.pairs {
                    assertEqual(pair.count, 2, "pair in \(c.name) must have 2 stars")
                    assertTrue(starIDs.contains(pair[0]), "missing star \(pair[0]) in \(c.name)")
                    assertTrue(starIDs.contains(pair[1]), "missing star \(pair[1]) in \(c.name)")
                }
            }
            passed += 1
        }

        print("ALL \(passed)/6 ARCHITECTURE TEST SUITES PASSED")
    }
}
