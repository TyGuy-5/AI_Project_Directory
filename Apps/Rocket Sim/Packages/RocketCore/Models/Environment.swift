{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public enum CelestialBody: String, Codable, CaseIterable, Identifiable, Sendable \{\
    case earth\
    case mars\
    case moon\
\
    public var id: String \{ rawValue \}\
\
    public var displayName: String \{\
        switch self \{\
        case .earth: return "Earth"\
        case .mars: return "Mars"\
        case .moon: return "Moon"\
        \}\
    \}\
\
    /// Surface gravity (m/s^2)\
    public var gravity: Double \{\
        switch self \{\
        case .earth: return 9.80665\
        case .mars: return 3.721\
        case .moon: return 1.62\
        \}\
    \}\
\
    /// Sea-level atmospheric density (kg/m^3)\
    public var baseAirDensity: Double \{\
        switch self \{\
        case .earth: return 1.225\
        case .mars: return 0.020\
        case .moon: return 0.0\
        \}\
    \}\
\
    /// Atmospheric scale height (meters)\
    public var scaleHeight: Double \{\
        switch self \{\
        case .earth: return 8500.0\
        case .mars: return 11100.0\
        case .moon: return 1.0\
        \}\
    \}\
\}\
\
public struct SimulationEnvironment: Codable, Hashable, Sendable \{\
    public var body: CelestialBody\
    /// Horizontal wind speed in m/s (+ blows right, - blows left).\
    public var windSpeed: Double\
    /// Multiplier applied to body's base air density (0.0 ... 2.0).\
    public var airDensityMultiplier: Double\
    /// Enables deterministic seeded part failures (flameout, chute jam, decoupler hang).\
    public var randomFailuresEnabled: Bool\
\
    public init(\
        body: CelestialBody = .earth,\
        windSpeed: Double = 3.0,\
        airDensityMultiplier: Double = 1.0,\
        randomFailuresEnabled: Bool = false\
    ) \{\
        self.body = body\
        self.windSpeed = windSpeed\
        self.airDensityMultiplier = airDensityMultiplier\
        self.randomFailuresEnabled = randomFailuresEnabled\
    \}\
\
    public func airDensity(atAltitude altitude: Double) -> Double \{\
        guard body.baseAirDensity > 0, airDensityMultiplier > 0 else \{ return 0 \}\
        let clampedAlt = max(0, altitude)\
        return body.baseAirDensity * airDensityMultiplier * exp(-clampedAlt / body.scaleHeight)\
    \}\
\
    public static let earthDefault = SimulationEnvironment(body: .earth, windSpeed: 2.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)\
    public static let earthCalm = SimulationEnvironment(body: .earth, windSpeed: 0.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)\
    public static let marsDefault = SimulationEnvironment(body: .mars, windSpeed: 4.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)\
    public static let moonDefault = SimulationEnvironment(body: .moon, windSpeed: 0.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)\
\}}