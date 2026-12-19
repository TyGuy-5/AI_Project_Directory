import Foundation
import Combine
import CoreLocation
import Darwin

struct SolarPosition: Sendable {
    let azimuthDeg: Double
    let elevationDeg: Double
    var phaseLabel: String {
        if elevationDeg > 6 { return "Daylight" }
        if elevationDeg > 0 { return "Golden Hour" }
        if elevationDeg > -6 { return "Civil Twilight" }
        if elevationDeg > -12 { return "Nautical Twilight" }
        if elevationDeg > -18 { return "Astronomical Twilight" }
        return "Night"
    }
}

struct MoonTelemetry: Sendable {
    let phaseName: String
    let sfSymbol: String
    let illuminationPct: Double
    let ageDays: Double
    let phaseFraction: Double
    let azimuthDeg: Double?
    let elevationDeg: Double?
}

struct RangedBeaconRecord: Sendable {
    let uuid: String
    let major: Int
    let minor: Int
    let rssi: Int
    let accuracyM: Double
    let proximityText: String
}

/// Single app-wide owner of CLLocationManager, CLGeocoder, and CLBeaconIdentityConstraint ranging.
/// Ref-counted so GPS/heading updates only run when at least one consumer requests them.
@MainActor
final class LocationHub: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var lastLocation: CLLocation? = nil
    @Published var latitude: Double? = nil
    @Published var longitude: Double? = nil
    @Published var altitudeMeters: Double? = nil
    @Published var horizontalAccuracyM: Double? = nil
    @Published var verticalAccuracyM: Double? = nil
    @Published var speedMps: Double? = nil
    @Published var courseDeg: Double? = nil
    @Published var floorLevel: Int? = nil
    @Published var gpsTimestamp: Date? = nil

    @Published var trueHeadingDeg: Double? = nil
    @Published var magneticHeadingDeg: Double? = nil
    @Published var headingAccuracyDeg: Double? = nil
    @Published var solarPosition: SolarPosition? = nil
    @Published var moonTelemetry: MoonTelemetry = LocationHub.computeMoonTelemetry(latDeg: nil, lonDeg: nil, date: Date())
    @Published var resolvedCountryCode: String? = nil
    @Published var resolvedState: String? = nil
    @Published var resolvedCity: String? = nil
    @Published var isActive: Bool = false

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodeDate: Date? = nil
    private var consumers = LocationConsumerTracker()
    private var suspendedConsumers: (location: Set<String>, heading: Set<String>)? = nil
    private var suspendedBeaconConstraints: [String: CLBeaconIdentityConstraint] = [:]

    // Beacon ranging fan-out so BluetoothLab never instantiates a second CLLocationManager.
    private var beaconConstraints: [String: CLBeaconIdentityConstraint] = [:]
    private var beaconHandlers: [String: @MainActor ([RangedBeaconRecord]) -> Void] = [:]
    private var authChangeHandlers: [String: @MainActor (CLAuthorizationStatus) -> Void] = [:]

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.headingFilter = 0.5
        authorizationStatus = manager.authorizationStatus
        requestLocation(ownerID: "app.default", needsHeading: true)
    }

    var activeConsumerCount: Int {
        consumers.activeOwnerIDs.count
    }

    func requestWhenInUseAuthorizationIfNeeded() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    func requestLocation(ownerID: String, needsHeading: Bool = false) {
        let delta = consumers.request(ownerID: ownerID, needsHeading: needsHeading)
        isActive = consumers.needsLocation
        if delta.shouldStartLocation || delta.shouldStartHeading {
            requestWhenInUseAuthorizationIfNeeded()
        }
        if delta.shouldStartLocation {
            manager.startUpdatingLocation()
        }
        if delta.shouldStartHeading && CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
        if delta.shouldStopHeading {
            manager.stopUpdatingHeading()
        }
    }

    func releaseLocation(ownerID: String) {
        let delta = consumers.release(ownerID: ownerID)
        isActive = consumers.needsLocation
        if delta.shouldStopLocation {
            manager.stopUpdatingLocation()
        }
        if delta.shouldStopHeading {
            manager.stopUpdatingHeading()
        }
    }

    /// Convenience wrappers matching the legacy default consumer API.
    func start() {
        requestLocation(ownerID: "app.default", needsHeading: true)
    }

    func stop() {
        releaseLocation(ownerID: "app.default")
    }

    func suspendAll() {
        let active = consumers.activeOwnerIDs
        let hasBeacons = !beaconConstraints.isEmpty
        guard !active.isEmpty || isActive || hasBeacons else { return }
        // Preserve exact per-owner location vs heading intent so resume never leaks heading updates.
        if suspendedConsumers == nil && !active.isEmpty {
            suspendedConsumers = (consumers.locationOwnerIDs, consumers.headingOwnerIDs)
        }
        if hasBeacons {
            for (owner, constraint) in beaconConstraints {
                suspendedBeaconConstraints[owner] = constraint
                manager.stopRangingBeacons(satisfying: constraint)
            }
        }
        consumers.clearAll()
        isActive = false
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    func resumeSuspended() {
        if let prev = suspendedConsumers {
            suspendedConsumers = nil
            for id in prev.location {
                requestLocation(ownerID: id, needsHeading: prev.heading.contains(id))
            }
        }
        if !suspendedBeaconConstraints.isEmpty {
            let toRestore = suspendedBeaconConstraints
            suspendedBeaconConstraints.removeAll()
            for (owner, constraint) in toRestore where beaconConstraints[owner] != nil {
                manager.startRangingBeacons(satisfying: constraint)
            }
        }
    }

    func setAuthorizationObserver(ownerID: String, handler: (@MainActor (CLAuthorizationStatus) -> Void)?) {
        if let handler {
            authChangeHandlers[ownerID] = handler
        } else {
            authChangeHandlers.removeValue(forKey: ownerID)
        }
    }

    func startRangingBeacons(
        uuid: UUID,
        ownerID: String,
        handler: @escaping @MainActor ([RangedBeaconRecord]) -> Void
    ) {
        stopRangingBeacons(ownerID: ownerID)
        let constraint = CLBeaconIdentityConstraint(uuid: uuid)
        beaconConstraints[ownerID] = constraint
        beaconHandlers[ownerID] = handler
        requestWhenInUseAuthorizationIfNeeded()
        manager.startRangingBeacons(satisfying: constraint)
    }

    func stopRangingBeacons(ownerID: String) {
        suspendedBeaconConstraints.removeValue(forKey: ownerID)
        if let old = beaconConstraints.removeValue(forKey: ownerID) {
            manager.stopRangingBeacons(satisfying: old)
        }
        beaconHandlers.removeValue(forKey: ownerID)
    }

    nonisolated static func computeSolarPosition(latDeg: Double, lonDeg: Double, date: Date) -> SolarPosition {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let n: Double = jd - 2451545.0
        let degToRad: Double = .pi / 180.0
        let radToDeg: Double = 180.0 / .pi

        let L: Double = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360.0)
        let g: Double = (357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360.0)
        let gRad: Double = g * degToRad

        let lambdaDeg: Double = L + 1.915 * Darwin.sin(gRad) + 0.020 * Darwin.sin(2.0 * gRad)
        let lambdaRad: Double = lambdaDeg * degToRad
        let epsRad: Double = (23.439 - 0.0000004 * n) * degToRad

        let sinDec: Double = Darwin.sin(epsRad) * Darwin.sin(lambdaRad)
        let decRad: Double = Darwin.asin(Swift.min(Swift.max(sinDec, -1.0), 1.0))

        let raRad: Double = Darwin.atan2(Darwin.cos(epsRad) * Darwin.sin(lambdaRad), Darwin.cos(lambdaRad))
        var raDeg: Double = raRad * radToDeg
        if raDeg < 0 { raDeg += 360.0 }

        let gmstDeg: Double = (280.46061837 + 360.98564736629 * n).truncatingRemainder(dividingBy: 360.0)
        let lmstDeg: Double = gmstDeg + lonDeg
        var haDeg: Double = (lmstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
        if haDeg < -180.0 { haDeg += 360.0 }
        if haDeg > 180.0 { haDeg -= 360.0 }

        let latRad: Double = latDeg * degToRad
        let haRad: Double = haDeg * degToRad
        let sinAlt: Double = Darwin.sin(latRad) * Darwin.sin(decRad) + Darwin.cos(latRad) * Darwin.cos(decRad) * Darwin.cos(haRad)
        let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAlt, -1.0), 1.0))

        let denom: Double = Swift.max(Darwin.cos(latRad) * Darwin.cos(altRad), 1e-6)
        let cosAz: Double = (Darwin.sin(decRad) - Darwin.sin(latRad) * Darwin.sin(altRad)) / denom
        var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAz, -1.0), 1.0)) * radToDeg
        if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

        return SolarPosition(azimuthDeg: azDeg, elevationDeg: altRad * radToDeg)
    }

    nonisolated static func computeMoonTelemetry(latDeg: Double?, lonDeg: Double?, date: Date) -> MoonTelemetry {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let synodicMonth: Double = 29.53058867
        let knownNewMoonJD: Double = 2451550.1
        var age: Double = (jd - knownNewMoonJD).truncatingRemainder(dividingBy: synodicMonth)
        if age < 0 { age += synodicMonth }
        let phaseFrac: Double = age / synodicMonth
        let illum: Double = 0.5 * (1.0 - Darwin.cos(2.0 * .pi * phaseFrac)) * 100.0

        let phaseName: String
        let symbol: String
        switch phaseFrac {
        case 0.0..<0.03, 0.97...1.0: phaseName = "New Moon"; symbol = "moonphase.new.moon"
        case 0.03..<0.22:            phaseName = "Waxing Crescent"; symbol = "moonphase.waxing.crescent"
        case 0.22..<0.28:            phaseName = "First Quarter"; symbol = "moonphase.first.quarter"
        case 0.28..<0.47:            phaseName = "Waxing Gibbous"; symbol = "moonphase.waxing.gibbous"
        case 0.47..<0.53:            phaseName = "Full Moon"; symbol = "moonphase.full.moon"
        case 0.53..<0.72:            phaseName = "Waning Gibbous"; symbol = "moonphase.waning.gibbous"
        case 0.72..<0.78:            phaseName = "Last Quarter"; symbol = "moonphase.last.quarter"
        default:                     phaseName = "Waning Crescent"; symbol = "moonphase.waning.crescent"
        }

        var azOut: Double? = nil
        var elOut: Double? = nil

        if let latDeg, let lonDeg {
            let d: Double = jd - 2451545.0
            let degToRad: Double = .pi / 180.0
            let radToDeg: Double = 180.0 / .pi

            let L: Double = (218.316 + 13.176396 * d).truncatingRemainder(dividingBy: 360.0)
            let M: Double = (134.963 + 13.064993 * d).truncatingRemainder(dividingBy: 360.0)
            let F: Double = (93.272 + 13.229350 * d).truncatingRemainder(dividingBy: 360.0)

            let lambdaRad: Double = (L + 6.289 * Darwin.sin(M * degToRad)) * degToRad
            let betaRad: Double = (5.128 * Darwin.sin(F * degToRad)) * degToRad
            let oblRad: Double = 23.4397 * degToRad

            let sinLam: Double = Darwin.sin(lambdaRad)
            let cosLam: Double = Darwin.cos(lambdaRad)
            let sinBet: Double = Darwin.sin(betaRad)
            let cosBet: Double = Darwin.cos(betaRad)
            let sinObl: Double = Darwin.sin(oblRad)
            let cosObl: Double = Darwin.cos(oblRad)

            let raRad: Double = Darwin.atan2(sinLam * cosObl - Darwin.tan(betaRad) * sinObl, cosLam)
            var raDeg: Double = raRad * radToDeg
            if raDeg < 0 { raDeg += 360.0 }

            let sinDecRaw: Double = sinBet * cosObl + cosBet * sinObl * sinLam
            let decRad: Double = Darwin.asin(Swift.min(Swift.max(sinDecRaw, -1.0), 1.0))

            let gmstDeg: Double = (280.46061837 + 360.98564736629 * d).truncatingRemainder(dividingBy: 360.0)
            let lmstDeg: Double = gmstDeg + lonDeg
            var haDeg: Double = (lmstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
            if haDeg < -180.0 { haDeg += 360.0 }
            if haDeg > 180.0 { haDeg -= 360.0 }

            let latRad: Double = latDeg * degToRad
            let haRad: Double = haDeg * degToRad
            let sinAltRaw: Double = Darwin.sin(latRad) * Darwin.sin(decRad) + Darwin.cos(latRad) * Darwin.cos(decRad) * Darwin.cos(haRad)
            let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAltRaw, -1.0), 1.0))

            let denom: Double = Swift.max(Darwin.cos(latRad) * Darwin.cos(altRad), 1e-6)
            let cosAzRaw: Double = (Darwin.sin(decRad) - Darwin.sin(latRad) * Darwin.sin(altRad)) / denom
            var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAzRaw, -1.0), 1.0)) * radToDeg
            if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

            azOut = azDeg
            elOut = altRad * radToDeg
        }

        return MoonTelemetry(
            phaseName: phaseName,
            sfSymbol: symbol,
            illuminationPct: illum,
            ageDays: age,
            phaseFraction: phaseFrac,
            azimuthDeg: azOut,
            elevationDeg: elOut
        )
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            if (status == .authorizedWhenInUse || status == .authorizedAlways) {
                if self.consumers.needsLocation { self.manager.startUpdatingLocation() }
                if self.consumers.needsHeading && CLLocationManager.headingAvailable() { self.manager.startUpdatingHeading() }
                for (owner, constraint) in self.beaconConstraints where self.suspendedBeaconConstraints[owner] == nil {
                    self.manager.startRangingBeacons(satisfying: constraint)
                }
            }
            for handler in self.authChangeHandlers.values {
                handler(status)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        let alt = loc.altitude
        let hAcc = loc.horizontalAccuracy
        let vAcc = loc.verticalAccuracy
        let spd = loc.speed >= 0 ? loc.speed : 0
        let crs = loc.course >= 0 ? loc.course : nil
        let flr = loc.floor?.level
        let ts = loc.timestamp
        let now = Date()
        let sun = Self.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
        let moon = Self.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)

        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.lastLocation = loc
            self.latitude = lat
            self.longitude = lon
            self.altitudeMeters = alt
            self.horizontalAccuracyM = hAcc
            self.verticalAccuracyM = vAcc
            self.speedMps = spd
            self.courseDeg = crs
            self.floorLevel = flr
            self.gpsTimestamp = ts
            self.solarPosition = sun
            self.moonTelemetry = moon
            self.maybeReverseGeocode(location: loc)
        }
    }

    private func maybeReverseGeocode(location: CLLocation) {
        guard isActive else { return }
        if let last = lastGeocodeDate, Date().timeIntervalSince(last) < 120 { return }
        lastGeocodeDate = Date()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let place = placemarks?.first else { return }
            let cc = place.isoCountryCode
            let st = place.administrativeArea
            let ct = place.locality
            Task { @MainActor [weak self] in
                self?.resolvedCountryCode = cc
                self?.resolvedState = st
                self?.resolvedCity = ct
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let trueH = newHeading.trueHeading >= 0 ? newHeading.trueHeading : nil
        let magH = newHeading.magneticHeading >= 0 ? newHeading.magneticHeading : nil
        let acc = newHeading.headingAccuracy
        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.trueHeadingDeg = trueH
            self.magneticHeadingDeg = magH
            self.headingAccuracyDeg = acc
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didRange beacons: [CLBeacon], satisfying beaconConstraint: CLBeaconIdentityConstraint) {
        let mapped: [RangedBeaconRecord] = beacons.map { b in
            let prox: String
            switch b.proximity {
            case .immediate: prox = "Immediate"
            case .near:      prox = "Near"
            case .far:       prox = "Far"
            default:         prox = "Unknown"
            }
            return RangedBeaconRecord(
                uuid: b.uuid.uuidString,
                major: b.major.intValue,
                minor: b.minor.intValue,
                rssi: b.rssi,
                accuracyM: b.accuracy,
                proximityText: prox
            )
        }.sorted { $0.rssi > $1.rssi }

        let targetUUID = beaconConstraint.uuid
        Task { @MainActor [weak self] in
            guard let self else { return }
            for (owner, constraint) in self.beaconConstraints where constraint.uuid == targetUUID {
                self.beaconHandlers[owner]?(mapped)
            }
        }
    }
}
