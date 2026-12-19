import SwiftUI

/// Scientific Light Theme Design Tokens (No Gradients, No Emojis).
enum LabTheme {
    static let canvas = Color(red: 0.949, green: 0.957, blue: 0.973)
    static let cardSurface = Color.white
    static let wellSurface = Color(red: 0.941, green: 0.949, blue: 0.965)
    static let hairline = Color(red: 0.855, green: 0.878, blue: 0.914)
    static let primaryText = Color(red: 0.075, green: 0.106, blue: 0.165)
    static let secondaryText = Color(red: 0.376, green: 0.431, blue: 0.514)

    // Scientific Instrumentation Accents
    static let cobalt = Color(red: 0.08, green: 0.35, blue: 0.78)
    static let teal = Color(red: 0.04, green: 0.49, blue: 0.52)
    static let emerald = Color(red: 0.06, green: 0.52, blue: 0.28)
    static let amber = Color(red: 0.74, green: 0.38, blue: 0.04)
    static let crimson = Color(red: 0.75, green: 0.13, blue: 0.15)
    static let slate = Color(red: 0.22, green: 0.28, blue: 0.37)
    static let navy = Color(red: 0.12, green: 0.23, blue: 0.52)
    static let copper = Color(red: 0.72, green: 0.27, blue: 0.09)

    // Hex constants for pure-Foundation InstrumentDescriptor metadata
    static let cobaltHex: UInt32 = 0x1459C7
    static let tealHex: UInt32 = 0x0A7D85
    static let emeraldHex: UInt32 = 0x0F8547
    static let amberHex: UInt32 = 0xBD610A
    static let crimsonHex: UInt32 = 0xBF2126
    static let slateHex: UInt32 = 0x38475E
    static let navyHex: UInt32 = 0x1F3B85
    static let copperHex: UInt32 = 0xB84517

    static let minTap: CGFloat = 44.0

    static func color(hex: UInt32) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
