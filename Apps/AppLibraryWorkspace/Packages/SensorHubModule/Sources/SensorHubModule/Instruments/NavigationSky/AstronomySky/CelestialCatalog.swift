import Foundation
import Darwin

struct CatalogStar: Identifiable, Codable, Sendable {
    let id: String
    let name: String
    let raHours: Double
    let decDeg: Double
    let magnitude: Double
    let colorHex: UInt32
}

struct CatalogConstellation: Codable, Sendable {
    let name: String
    let pairs: [[String]]
}

private struct StarCatalogPayload: Codable, Sendable {
    let stars: [CatalogStar]
    let constellations: [CatalogConstellation]
}

enum StarSkyCatalog {
    private static let loaded: StarCatalogPayload = {
        guard let url = Bundle.module.url(forResource: "star_catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(StarCatalogPayload.self, from: data) else {
            return StarCatalogPayload(stars: [], constellations: [])
        }
        return payload
    }()

    static let stars: [CatalogStar] = loaded.stars
    static let constellations: [CatalogConstellation] = loaded.constellations

    static func localSiderealTimeDeg(date: Date, lonDeg: Double) -> Double {
        let jd = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let d = jd - 2451545.0
        let gmst = (280.46061837 + 360.98564736629 * d).truncatingRemainder(dividingBy: 360.0)
        var lst = (gmst + lonDeg).truncatingRemainder(dividingBy: 360.0)
        if lst < 0 { lst += 360.0 }
        return lst
    }

    static func equatorialToHorizontal(raHours: Double, decDeg: Double, latDeg: Double, lstDeg: Double) -> (az: Double, alt: Double) {
        let d2r = Double.pi / 180.0, r2d = 180.0 / Double.pi
        var ha = (lstDeg - raHours * 15.0).truncatingRemainder(dividingBy: 360.0)
        if ha < -180 { ha += 360 }; if ha > 180 { ha -= 360 }
        let latR = latDeg * d2r, decR = decDeg * d2r, haR = ha * d2r
        let sinAlt = Darwin.sin(latR) * Darwin.sin(decR) + Darwin.cos(latR) * Darwin.cos(decR) * Darwin.cos(haR)
        let altR = Darwin.asin(Swift.min(Swift.max(sinAlt, -1.0), 1.0))
        let cosAz = (Darwin.sin(decR) - Darwin.sin(latR) * Darwin.sin(altR)) / Swift.max(Darwin.cos(latR) * Darwin.cos(altR), 1e-6)
        var az = Darwin.acos(Swift.min(Swift.max(cosAz, -1.0), 1.0)) * r2d
        if Darwin.sin(haR) > 0 { az = 360.0 - az }
        return (az, altR * r2d)
    }
}
