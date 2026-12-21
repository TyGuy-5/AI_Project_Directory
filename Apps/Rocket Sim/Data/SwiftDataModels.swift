{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
import SwiftData\
import RocketCore\
\
@Model\
final class SavedDesignRecord \{\
    @Attribute(.unique) var id: UUID\
    var name: String\
    var updatedAt: Date\
    var designPayload: Data\
\
    init(design: RocketDesign) \{\
        self.id = design.id\
        self.name = design.name\
        self.updatedAt = Date()\
        self.designPayload = (try? JSONEncoder().encode(design)) ?? Data()\
    \}\
\
    var design: RocketDesign? \{\
        try? JSONDecoder().decode(RocketDesign.self, from: designPayload)\
    \}\
\
    func update(with design: RocketDesign) \{\
        self.name = design.name\
        self.updatedAt = Date()\
        self.designPayload = (try? JSONEncoder().encode(design)) ?? Data()\
    \}\
\}\
\
@Model\
final class FlightHistoryRecord \{\
    @Attribute(.unique) var id: UUID\
    var timestamp: Date\
    var rocketName: String\
    var bodyRaw: String\
    var maxAltitude: Double\
    var outcomeRaw: String\
    var missionId: String?\
    var recordPayload: Data\
\
    init(record: FlightRecord) \{\
        self.id = record.id\
        self.timestamp = record.timestamp\
        self.rocketName = record.designSnapshot.name\
        self.bodyRaw = record.environment.body.rawValue\
        self.maxAltitude = record.maxAltitude\
        self.outcomeRaw = record.outcome.rawValue\
        self.missionId = record.missionId\
        self.recordPayload = (try? JSONEncoder().encode(record)) ?? Data()\
    \}\
\
    var flightRecord: FlightRecord? \{\
        try? JSONDecoder().decode(FlightRecord.self, from: recordPayload)\
    \}\
\}\
\
@Model\
final class MissionProgressRecord \{\
    @Attribute(.unique) var missionId: String\
    var completedAt: Date\
    var bestAltitude: Double\
\
    init(missionId: String, completedAt: Date = Date(), bestAltitude: Double) \{\
        self.missionId = missionId\
        self.completedAt = completedAt\
        self.bestAltitude = bestAltitude\
    \}\
\}}