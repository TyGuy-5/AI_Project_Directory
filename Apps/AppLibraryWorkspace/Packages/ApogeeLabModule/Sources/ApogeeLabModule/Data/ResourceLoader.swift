import Foundation
import RocketCore

enum ResourceLoader {
    static func loadPartCatalog() -> PartCatalog {
        guard let url = Bundle.module.url(forResource: "parts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let defs = try? JSONDecoder().decode([PartDefinition].self, from: data),
              !defs.isEmpty else {
            return .default
        }
        return PartCatalog(parts: defs)
    }

    static func loadMissions() -> [Mission] {
        guard let url = Bundle.module.url(forResource: "missions", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let missions = try? JSONDecoder().decode([Mission].self, from: data) else {
            return []
        }
        return missions
    }
}