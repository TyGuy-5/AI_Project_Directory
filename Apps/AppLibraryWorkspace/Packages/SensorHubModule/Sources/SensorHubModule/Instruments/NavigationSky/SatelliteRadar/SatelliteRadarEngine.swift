import Foundation
import Combine
import Network
import CoreTelephony
import Darwin

struct TrackedSatellite: Identifiable, Sendable {
    let id: String
    let name: String
    let constellation: String
    let azimuthDeg: Double
    let elevationDeg: Double
    let slantRangeKm: Double
    let isEmergencyRelay: Bool
}

@MainActor
final class SatelliteRadarManager: ObservableObject {
    @Published var hardwareSupportsSatellite: Bool = false
    @Published var hardwareModelLabel: String = "iPhone"
    @Published var trackedSatellites: [TrackedSatellite] = []
    @Published var primaryTarget: TrackedSatellite? = nil
    @Published var alignmentDeltaDeg: Double? = nil
    @Published var isAlignedWithTarget: Bool = false
    @Published var statusText: String = "Computing overhead orbital geometry..."

    private struct OrbitalSeed {
        let id: String
        let name: String
        let constellation: String
        let inclinationDeg: Double
        let altitudeKm: Double
        let periodMin: Double
        let raanDeg: Double
        let phaseDeg: Double
        let isRelay: Bool
    }

    // Representative Globalstar LEO (52 deg, ~1414 km) & Dual-Freq GPS/Galileo MEO orbits
    private let seeds: [OrbitalSeed] = [
        OrbitalSeed(id: "GS-073", name: "Globalstar M073", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 15, phaseDeg: 20, isRelay: true),
        OrbitalSeed(id: "GS-081", name: "Globalstar M081", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 105, phaseDeg: 140, isRelay: true),
        OrbitalSeed(id: "GS-092", name: "Globalstar M092", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 195, phaseDeg: 255, isRelay: true),
        OrbitalSeed(id: "GS-097", name: "Globalstar M097", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 285, phaseDeg: 45, isRelay: true),
        OrbitalSeed(id: "GPS-G14", name: "GPS III SV04 (L5)", constellation: "GPS MEO", inclinationDeg: 55.0, altitudeKm: 20180, periodMin: 717.9, raanDeg: 60, phaseDeg: 110, isRelay: false),
        OrbitalSeed(id: "GPS-G23", name: "GPS III SV06 (L5)", constellation: "GPS MEO", inclinationDeg: 55.0, altitudeKm: 20180, periodMin: 717.9, raanDeg: 220, phaseDeg: 300, isRelay: false),
        OrbitalSeed(id: "GAL-E19", name: "Galileo FOC-19", constellation: "Galileo MEO", inclinationDeg: 56.0, altitudeKm: 23222, periodMin: 844.7, raanDeg: 140, phaseDeg: 185, isRelay: false)
    ]

    init() {
        detectHardwareSupport()
    }

    private func detectHardwareSupport() {
        var sys = utsname()
        uname(&sys)
        let id = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        hardwareModelLabel = id
        // iPhone 14 series (iPhone14,7 / iPhone14,8 / iPhone15,2+) and newer support Globalstar satellite messaging/SOS
        if id.hasPrefix("iPhone15,") || id.hasPrefix("iPhone16,") || id.hasPrefix("iPhone17,") || id.hasPrefix("iPhone18,")
            || id == "iPhone14,7" || id == "iPhone14,8" {
            hardwareSupportsSatellite = true
        } else {
            hardwareSupportsSatellite = false
        }
    }

    func updateGeometry(latDeg: Double?, lonDeg: Double?, date: Date, phoneAzDeg: Double?, phonePitchDeg: Double) {
        let obsLat = latDeg ?? 45.14
        let obsLon = lonDeg ?? -93.15
        let minutesSinceEpoch = date.timeIntervalSince1970 / 60.0
        let degToRad = Double.pi / 180.0
        let radToDeg = 180.0 / Double.pi
        let earthR = 6371.0

        var visible: [TrackedSatellite] = []

        for s in seeds {
            let meanMotionDegPerMin = 360.0 / s.periodMin
            let uRad = ((s.phaseDeg + minutesSinceEpoch * meanMotionDegPerMin).truncatingRemainder(dividingBy: 360.0)) * degToRad
            let incRad = s.inclinationDeg * degToRad
            let earthRotDeg = (minutesSinceEpoch * 0.25068447).truncatingRemainder(dividingBy: 360.0)
            let raanEffRad = ((s.raanDeg - earthRotDeg).truncatingRemainder(dividingBy: 360.0)) * degToRad

            let subLatRad = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, Darwin.sin(incRad) * Darwin.sin(uRad))))
            let subLonOffsetRad = Darwin.atan2(Darwin.cos(incRad) * Darwin.sin(uRad), Darwin.cos(uRad))
            var subLonDeg = (raanEffRad + subLonOffsetRad) * radToDeg
            while subLonDeg > 180 { subLonDeg -= 360 }
            while subLonDeg < -180 { subLonDeg += 360 }

            let lat1 = obsLat * degToRad
            let lon1 = obsLon * degToRad
            let lat2 = subLatRad
            let lon2 = subLonDeg * degToRad
            let dLon = lon2 - lon1

            let cosGamma = Swift.max(-1.0, Swift.min(1.0, Darwin.sin(lat1) * Darwin.sin(lat2) + Darwin.cos(lat1) * Darwin.cos(lat2) * Darwin.cos(dLon)))
            let rSat = earthR + s.altitudeKm

            let slant = Darwin.sqrt((earthR * earthR) + (rSat * rSat) - (2.0 * earthR * rSat * cosGamma))
            let sinEl = (rSat * cosGamma - earthR) / Swift.max(slant, 1.0)
            let elDeg = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, sinEl))) * radToDeg

            let yAz = Darwin.sin(dLon) * Darwin.cos(lat2)
            let xAz = Darwin.cos(lat1) * Darwin.sin(lat2) - Darwin.sin(lat1) * Darwin.cos(lat2) * Darwin.cos(dLon)
            var azDeg = Darwin.atan2(yAz, xAz) * radToDeg
            if azDeg < 0 { azDeg += 360.0 }

            if elDeg >= 5.0 {
                visible.append(TrackedSatellite(
                    id: s.id,
                    name: s.name,
                    constellation: s.constellation,
                    azimuthDeg: azDeg,
                    elevationDeg: elDeg,
                    slantRangeKm: slant,
                    isEmergencyRelay: s.isRelay
                ))
            }
        }

        visible.sort { $0.elevationDeg > $1.elevationDeg }
        trackedSatellites = visible
        primaryTarget = visible.first(where: { $0.isEmergencyRelay }) ?? visible.first

        if let target = primaryTarget, let az = phoneAzDeg {
            let rawAzDiff = abs(target.azimuthDeg - az)
            let azDiff = Swift.min(rawAzDiff, 360.0 - rawAzDiff)
            let aimPitch = Swift.max(0.0, Swift.min(90.0, phonePitchDeg))
            let elDiff = abs(target.elevationDeg - aimPitch)
            let combined = Darwin.sqrt((azDiff * azDiff) + (elDiff * elDiff))
            alignmentDeltaDeg = combined
            isAlignedWithTarget = combined <= 14.0
            statusText = isAlignedWithTarget
                ? "Clear Sky Window Aligned with \(target.name)"
                : String(format: "Aim toward Az %.0f deg / El %.0f deg (%@)", target.azimuthDeg, target.elevationDeg, target.name)
        } else if primaryTarget == nil {
            alignmentDeltaDeg = nil
            isAlignedWithTarget = false
            statusText = "No modeled satellites above 5 deg elevation right now"
        } else {
            alignmentDeltaDeg = nil
            isAlignedWithTarget = false
            statusText = "Awaiting compass heading for satellite aiming"
        }
    }
}
            
