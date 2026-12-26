import Foundation
import simd
import Darwin

struct WorldCountryGeometry: Sendable {
    let code: String
    let name: String
    let rings: [[SIMD3<Float>]]
    let labelPoint: SIMD3<Float>?
    let labelLatDeg: Double?
    let labelLonDeg: Double?
}

private struct WorldCountryDTO: Codable, Sendable {
    let c: String
    let n: String
    let r: [[Double]]
    let lx: Double?
    let ly: Double?
}

private struct WorldCountriesPayload: Codable, Sendable {
    let countries: [WorldCountryDTO]
}

enum WorldGeoCatalog {
    static let countries: [WorldCountryGeometry] = loadCountries()

    static func geoToCartesian(latDeg: Double, lonDeg: Double) -> SIMD3<Float> {
        let lat = Float(latDeg * .pi / 180.0)
        let lon = Float(lonDeg * .pi / 180.0)
        let cosLat = cos(lat)
        return SIMD3<Float>(
            cosLat * sin(lon),
            sin(lat),
            cosLat * cos(lon)
        )
    }

    static func cartesianToGeo(_ v: SIMD3<Float>) -> (latDeg: Double, lonDeg: Double) {
        let n = simd_normalize(v)
        let lat = asin(Double(max(-1.0, min(1.0, n.y)))) * 180.0 / .pi
        let lon = atan2(Double(n.x), Double(n.z)) * 180.0 / .pi
        return (lat, lon)
    }

    private static func loadCountries() -> [WorldCountryGeometry] {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "world_countries", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(WorldCountriesPayload.self, from: data) else {
            return fallbackContinents
        }

        return payload.countries.compactMap { dto in
            let parsedRings: [[SIMD3<Float>]] = dto.r.compactMap { flat in
                guard flat.count >= 6 else { return nil }
                var pts: [SIMD3<Float>] = []
                pts.reserveCapacity(flat.count / 2)
                var i = 0
                while i + 1 < flat.count {
                    let lon = flat[i]
                    let lat = flat[i + 1]
                    pts.append(geoToCartesian(latDeg: lat, lonDeg: lon))
                    i += 2
                }
                return pts.count >= 3 ? pts : nil
            }
            guard !parsedRings.isEmpty else { return nil }
            let labelPt: SIMD3<Float>?
            if let lx = dto.lx, let ly = dto.ly {
                labelPt = geoToCartesian(latDeg: ly, lonDeg: lx)
            } else {
                labelPt = nil
            }
            return WorldCountryGeometry(
                code: dto.c,
                name: dto.n,
                rings: parsedRings,
                labelPoint: labelPt,
                labelLatDeg: dto.ly,
                labelLonDeg: dto.lx
            )
        }
    }

    /// Minimal fallback used only if world_countries.json is unavailable in a preview/test bundle.
    private static let fallbackContinents: [WorldCountryGeometry] = {
        let raw: [(String, String, [(Double, Double)])] = [
            ("NA", "North America", [(60, -140), (70, -160), (68, -95), (52, -55), (30, -81), (20, -97), (15, -85), (32, -117), (49, -125), (60, -140)]),
            ("SA", "South America", [(10, -75), (5, -50), (-15, -39), (-35, -54), (-54, -68), (-40, -74), (-5, -81), (10, -75)]),
            ("EU", "Europe", [(36, -9), (51, 2), (60, 10), (70, 28), (55, 38), (42, 28), (36, -9)]),
            ("AF", "Africa", [(35, -6), (32, 32), (12, 51), (-34, 25), (-34, 18), (5, -10), (20, -17), (35, -6)]),
            ("AS", "Asia", [(42, 28), (68, 60), (72, 130), (55, 160), (35, 138), (22, 114), (8, 77), (25, 58), (42, 28)]),
            ("AU", "Australia", [(-12, 130), (-20, 149), (-38, 148), (-34, 115), (-20, 114), (-12, 130)])
        ]
        return raw.map { code, name, coords in
            WorldCountryGeometry(
                code: code,
                name: name,
                rings: [coords.map { geoToCartesian(latDeg: $0.0, lonDeg: $0.1) }],
                labelPoint: nil,
                labelLatDeg: nil,
                labelLonDeg: nil
            )
        }
    }()
}
