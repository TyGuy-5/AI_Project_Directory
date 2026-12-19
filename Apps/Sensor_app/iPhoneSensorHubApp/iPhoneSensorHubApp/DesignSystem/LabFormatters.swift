import Foundation
import SwiftUI
import Darwin

/// Shared cached formatters and unit helpers to avoid per-frame DateFormatter allocations.
enum LabFormatters {
    static let localClock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SS"
        return f
    }()

    static let utcClock: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.S 'Z'"
        return f
    }()

    static let shortTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func kelvinDescriptor(_ k: Double) -> String {
        if k < 3000 { return "Warm Candle" }
        if k < 4200 { return "Warm White" }
        if k < 5800 { return "Neutral Day" }
        if k < 7200 { return "Cool Shade" }
        return "Blue Sky"
    }

    static func kelvinSwatchColor(_ kelvin: Double) -> Color {
        let k = Swift.max(1800.0, Swift.min(kelvin, 10000.0)) / 100.0
        let r: Double = k <= 66 ? 255.0 : Swift.min(Swift.max(329.698727 * Darwin.pow(k - 60.0, -0.1332047592), 0), 255)
        let g: Double = k <= 66
            ? Swift.min(Swift.max(99.4708025861 * Darwin.log(k) - 161.1195681661, 0), 255)
            : Swift.min(Swift.max(288.1221695283 * Darwin.pow(k - 60.0, -0.0755148492), 0), 255)
        let b: Double = k >= 66 ? 255.0 : (k <= 19 ? 0.0 : Swift.min(Swift.max(138.5177312231 * Darwin.log(k - 10.0) - 305.0447927307, 0), 255))
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    static func formatLux(_ lux: Double) -> String {
        if lux >= 10000 { return String(format: "%.1fk lx", lux / 1000.0) }
        if lux >= 100 { return String(format: "%.0f lx", lux) }
        return String(format: "%.1f lx", lux)
    }

    static func formatThroughput(_ kbps: Double) -> String {
        if kbps >= 1024.0 { return String(format: "%.1f MB/s", kbps / 1024.0) }
        return String(format: "%.0f KB/s", kbps)
    }
}
