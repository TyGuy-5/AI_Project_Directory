import Foundation

public enum BlueprintCodecError: Error, LocalizedError {
    case invalidJSON
    case emptyBlueprint

    public var errorDescription: String? {
        switch self {
        case .invalidJSON: return "Could not read blueprint JSON."
        case .emptyBlueprint: return "Blueprint contains no valid rocket parts."
        }
    }
}

/// Encodes native RocketDesign JSON and decodes both native v2 blueprints and legacy web-prototype exports.
public enum BlueprintCodec {
    private struct NativeEnvelope: Codable {
        let formatVersion: Int
        let design: RocketDesign
    }

    private struct WebLegacyPartObject: Codable {
        let id: String?
        let partId: String?
        let type: String?
        let symmetry: Int?
    }

    private struct WebLegacyBlueprint: Codable {
        let name: String?
        let finSymmetry: Int?
        let parts: [WebLegacyPartEntry]?
    }

    private enum WebLegacyPartEntry: Codable {
        case string(String)
        case object(WebLegacyPartObject)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let str = try? container.decode(String.self) {
                self = .string(str)
            } else {
                self = .object(try container.decode(WebLegacyPartObject.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let s): try container.encode(s)
            case .object(let o): try container.encode(o)
            }
        }
    }

    public static func encode(_ design: RocketDesign) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(NativeEnvelope(formatVersion: 2, design: design))
    }

    public static func encodeString(_ design: RocketDesign) throws -> String {
        let data = try encode(design)
        return String(decoding: data, as: UTF8.self)
    }

    public static func decode(data: Data, catalog: PartCatalog = .default) throws -> RocketDesign {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // 1. Try native envelope v2
        if let envelope = try? decoder.decode(NativeEnvelope.self, from: data),
           !envelope.design.parts.isEmpty {
            return envelope.design
        }

        // 2. Try raw RocketDesign
        if let rawDesign = try? decoder.decode(RocketDesign.self, from: data),
           !rawDesign.parts.isEmpty {
            return rawDesign
        }

        // 3. Fallback: Web prototype JSON format
        if let legacy = try? decoder.decode(WebLegacyBlueprint.self, from: data),
           let rawParts = legacy.parts, !rawParts.isEmpty {
            let defaultSymmetry = max(2, min(4, legacy.finSymmetry ?? 4))
            let mappedParts: [PlacedPart] = rawParts.compactMap { entry in
                let rawKey: String
                let explicitSymmetry: Int?
                switch entry {
                case .string(let s):
                    rawKey = s
                    explicitSymmetry = nil
                case .object(let o):
                    rawKey = o.partId ?? o.id ?? o.type ?? ""
                    explicitSymmetry = o.symmetry
                }
                guard let resolvedId = mapLegacyPartId(rawKey, catalog: catalog) else { return nil }
                let resolvedPart = catalog.part(id: resolvedId)
                let usesSymmetry = resolvedPart?.category == .fin || resolvedId == "rcs_block"
                return PlacedPart(
                    partId: resolvedId,
                    symmetry: usesSymmetry ? (explicitSymmetry ?? defaultSymmetry) : 1
                )
            }
            guard !mappedParts.isEmpty else { throw BlueprintCodecError.emptyBlueprint }
            return RocketDesign(name: legacy.name ?? "Imported Rocket", parts: mappedParts)
        }

        throw BlueprintCodecError.invalidJSON
    }

    private static func mapLegacyPartId(_ raw: String, catalog: PartCatalog) -> String? {
        if catalog.part(id: raw) != nil { return raw }
        let normalized = raw.lowercased().replacingOccurrences(of: "-", with: "_")

        if catalog.part(id: normalized) != nil { return normalized }

        let legacyMap: [String: String] = [
            "nose": "nose_ogive",
            "nose_cone": "nose_ogive",
            "nose_std": "nose_ogive",
            "nose_heavy": "nose_payload",
            "chute": "chute_mk1",
            "parachute": "chute_mk1",
            "parachute_mk1": "chute_mk1",
            "parachute_heavy": "chute_heavy",
            "drogue": "chute_drogue",
            "drogue_chute": "chute_drogue",
            "tank": "tank_small",
            "tank_sm": "tank_small",
            "tank_md": "tank_medium",
            "tank_lg": "tank_large",
            "small_tank": "tank_small",
            "medium_tank": "tank_medium",
            "large_tank": "tank_large",
            "decoupler": "decoupler_mk1",
            "stage_decoupler": "decoupler_mk1",
            "fin": "fin_small",
            "fins": "fin_small",
            "fin_set": "fin_small",
            "fin_std": "fin_small",
            "fin_lg": "fin_large",
            "fin_large_set": "fin_large",
            "engine": "engine_spark",
            "engine_sm": "engine_spark",
            "engine_md": "engine_kestrel",
            "engine_lg": "engine_titan",
            "spark": "engine_spark",
            "kestrel": "engine_kestrel",
            "titan": "engine_titan",
            "pod": "pod_capsule",
            "capsule": "pod_capsule",
            "crew_capsule": "pod_capsule",
            "rcs": "rcs_block",
            "gyro": "reaction_wheel",
            "reaction_wheel": "reaction_wheel",
            "legs": "landing_legs",
            "heatshield": "heat_shield",
            "solar": "solar_panel",
            "valiant": "engine_valiant",
            "hawk": "engine_hawk",
            "kolibri": "engine_kolibri",
            "frontier": "engine_frontier",
            "ion": "engine_ion",
            "srb": "engine_booster_srb",
            "docking": "docking_port",
            "dock": "docking_port",
            "fairing": "fairing_6",
            "wheels": "rover_wheels",
            "rover": "rover_wheels",
            "probe": "probe_core"
        ]
        return legacyMap[normalized]
    }
}