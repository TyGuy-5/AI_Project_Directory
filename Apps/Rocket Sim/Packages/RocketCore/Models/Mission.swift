{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public struct Mission: Codable, Identifiable, Hashable, Sendable \{\
    public enum Difficulty: String, Codable, Sendable \{\
        case easy, medium, hard, expert\
    \}\
\
    public let id: String\
    public let title: String\
    public let difficulty: Difficulty\
    public let summary: String\
    public let body: CelestialBody\
    public let windSpeed: Double\
    public let minApogee: Double\
    public let maxApogee: Double?\
    public let requireSafeLanding: Bool\
    public let maxLandingSpeed: Double?\
    public let requireStaging: Bool\
    public let requireManualCutoff: Bool\
    public let maxBudget: Int?\
    public let maxWetMass: Double?\
\
    public var environment: SimulationEnvironment \{\
        SimulationEnvironment(\
            body: body,\
            windSpeed: windSpeed,\
            airDensityMultiplier: 1.0,\
            randomFailuresEnabled: false\
        )\
    \}\
\
    public func evaluate(record: FlightRecord, stats: RocketStats) -> MissionEvaluation \{\
        var checks: [MissionCheck] = []\
\
        if let maxBudget \{\
            checks.append(MissionCheck(\
                label: "Budget \uc0\u8804  $\\(maxBudget)",\
                passed: stats.totalCost <= maxBudget,\
                actual: "$\\(stats.totalCost)"\
            ))\
        \}\
\
        if let maxWetMass \{\
            checks.append(MissionCheck(\
                label: "Launch Mass \uc0\u8804  \\(Int(maxWetMass)) kg",\
                passed: stats.wetMass <= maxWetMass,\
                actual: "\\(Int(stats.wetMass)) kg"\
            ))\
        \}\
\
        if let maxApogee \{\
            let inWindow = record.maxAltitude >= minApogee && record.maxAltitude <= maxApogee\
            checks.append(MissionCheck(\
                label: "Apogee \\(Int(minApogee))\'96\\(Int(maxApogee)) m",\
                passed: inWindow,\
                actual: "\\(Int(record.maxAltitude)) m"\
            ))\
        \} else \{\
            checks.append(MissionCheck(\
                label: "Apogee \uc0\u8805  \\(Int(minApogee)) m",\
                passed: record.maxAltitude >= minApogee,\
                actual: "\\(Int(record.maxAltitude)) m"\
            ))\
        \}\
\
        if requireStaging \{\
            let staged = record.events.contains \{ $0.kind == .stageSeparated \}\
            checks.append(MissionCheck(\
                label: "Separate a stage in flight",\
                passed: staged,\
                actual: staged ? "Staged" : "No separation"\
            ))\
        \}\
\
        if requireManualCutoff \{\
            let cut = record.events.contains \{ $0.kind == .manualEngineCutoff \}\
            checks.append(MissionCheck(\
                label: "Manual engine cutoff (MECO)",\
                passed: cut,\
                actual: cut ? "MECO executed" : "Burned to depletion"\
            ))\
        \}\
\
        if requireSafeLanding \{\
            let limit = maxLandingSpeed ?? 12.0\
            let landedSafely = record.outcome == .landedSafely && record.landingSpeed <= limit\
            checks.append(MissionCheck(\
                label: "Touchdown \uc0\u8804  \\(Int(limit)) m/s",\
                passed: landedSafely,\
                actual: String(format: "%.1f m/s", record.landingSpeed)\
            ))\
        \}\
\
        return MissionEvaluation(missionId: id, passed: checks.allSatisfy(\\.passed), checks: checks)\
    \}\
\}\
\
public struct MissionCheck: Codable, Identifiable, Hashable, Sendable \{\
    public var id: String \{ label \}\
    public let label: String\
    public let passed: Bool\
    public let actual: String\
\}\
\
public struct MissionEvaluation: Codable, Hashable, Sendable \{\
    public let missionId: String\
    public let passed: Bool\
    public let checks: [MissionCheck]\
\}}