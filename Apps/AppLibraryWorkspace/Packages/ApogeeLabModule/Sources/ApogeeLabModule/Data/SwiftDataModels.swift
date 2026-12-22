import Foundation
import SwiftData
import RocketCore

@Model
final class SavedDesignRecord {
    @Attribute(.unique) var id: UUID
    var name: String
    var updatedAt: Date
    var designPayload: Data

    init(design: RocketDesign) {
        self.id = design.id
        self.name = design.name
        self.updatedAt = Date()
        self.designPayload = (try? JSONEncoder().encode(design)) ?? Data()
    }

    var design: RocketDesign? {
        try? JSONDecoder().decode(RocketDesign.self, from: designPayload)
    }

    func update(with design: RocketDesign) {
        self.name = design.name
        self.updatedAt = Date()
        self.designPayload = (try? JSONEncoder().encode(design)) ?? Data()
    }
}

@Model
final class FlightHistoryRecord {
    @Attribute(.unique) var id: UUID
    var timestamp: Date
    var rocketName: String
    var bodyRaw: String
    var maxAltitude: Double
    var outcomeRaw: String
    var missionId: String?
    var recordPayload: Data

    init(record: FlightRecord) {
        self.id = record.id
        self.timestamp = record.timestamp
        self.rocketName = record.designSnapshot.name
        self.bodyRaw = record.environment.body.rawValue
        self.maxAltitude = record.maxAltitude
        self.outcomeRaw = record.outcome.rawValue
        self.missionId = record.missionId
        self.recordPayload = (try? JSONEncoder().encode(record)) ?? Data()
    }

    var flightRecord: FlightRecord? {
        try? JSONDecoder().decode(FlightRecord.self, from: recordPayload)
    }
}

@Model
final class MissionProgressRecord {
    @Attribute(.unique) var missionId: String
    var completedAt: Date
    var bestAltitude: Double

    init(missionId: String, completedAt: Date = Date(), bestAltitude: Double) {
        self.missionId = missionId
        self.completedAt = completedAt
        self.bestAltitude = bestAltitude
    }
}