{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public enum ChuteState: String, Codable, Sendable \{\
    case stowed\
    case deployed\
    case torn\
    case jammed\
\}\
\
public enum FlightOutcome: String, Codable, Sendable \{\
    case inProgress\
    case landedSafely\
    case crashed\
    case failedToLiftOff\
    case tumbled\
    case staticFireComplete\
\}\
\
public enum FlightEventKind: String, Codable, Sendable \{\
    case ignition\
    case liftoff\
    case maxQ\
    case tumbleDetected\
    case flameout\
    case manualEngineCutoff\
    case fuelDepleted\
    case stageSeparated\
    case decouplerJam\
    case apogee\
    case chuteDeployed\
    case chuteTorn\
    case chuteJam\
    case touchdown\
    case crash\
\}\
\
public struct FlightEvent: Codable, Identifiable, Hashable, Sendable \{\
    public let id: UUID\
    public let time: Double\
    public let altitude: Double\
    public let kind: FlightEventKind\
    public let message: String\
    public let isAnomaly: Bool\
\
    public init(\
        id: UUID = UUID(),\
        time: Double,\
        altitude: Double,\
        kind: FlightEventKind,\
        message: String,\
        isAnomaly: Bool = false\
    ) \{\
        self.id = id\
        self.time = time\
        self.altitude = altitude\
        self.kind = kind\
        self.message = message\
        self.isAnomaly = isAnomaly\
    \}\
\}\
\
public struct TelemetryFrame: Codable, Hashable, Sendable \{\
    public let time: Double\
    public let x: Double               // horizontal downrange (m)\
    public let y: Double               // altitude (m)\
    public let vx: Double              // m/s\
    public let vy: Double              // m/s\
    public let speed: Double           // m/s\
    public let accelerationG: Double   // felt G-load\
    public let angle: Double           // radians from vertical (+ clockwise/right)\
    public let angularVelocity: Double // rad/s\
    public let thrust: Double          // Newtons\
    public let mass: Double            // kg\
    public let fuelRemaining: Double   // kg in active stage\
    public let activeStageIndex: Int   // 0-based active stage\
    public let dynamicPressure: Double // Pascals\
    public let chuteState: ChuteState\
    public let engineBurning: Bool\
    public let stabilityMarginCalibers: Double\
\}\
\
public struct StaticFireSample: Codable, Hashable, Sendable \{\
    public let time: Double\
    public let thrust: Double\
    public let fuelRemaining: Double\
\}\
\
public struct FlightRecord: Codable, Identifiable, Hashable, Sendable \{\
    public let id: UUID\
    public let timestamp: Date\
    public let designSnapshot: RocketDesign\
    public let environment: SimulationEnvironment\
    public let seed: UInt64\
    public let missionId: String?\
    public let outcome: FlightOutcome\
    public let duration: Double\
    public let maxAltitude: Double\
    public let maxSpeed: Double\
    public let maxAccelerationG: Double\
    public let landingSpeed: Double\
    public let downrangeDistance: Double\
    public let telemetry: [TelemetryFrame]\
    public let events: [FlightEvent]\
    public let diagnosis: Diagnosis\
    public let missionEvaluation: MissionEvaluation?\
\
    public var firstAnomalyEvent: FlightEvent? \{\
        events.first(where: \\.isAnomaly)\
    \}\
\}}