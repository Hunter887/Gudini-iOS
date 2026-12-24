import SwiftUI

enum GudiniTheme {
    static let background = Color(hex: 0x0D0C16)
    static let cardTop = Color(hex: 0x231A40)
    static let cardMid = Color(hex: 0x1C1630)
    static let cardBottom = Color(hex: 0x151322)
    static let surface = Color(hex: 0x1B192A)
    static let surfaceElevated = Color(hex: 0x252137)
    static let border = Color(hex: 0x403359)
    static let borderSoft = Color(hex: 0x312D44)

    static let accent = Color(hex: 0xAB81FF)
    static let accentLight = Color(hex: 0xD6C5FF)
    static let accentDeep = Color(hex: 0x553A96)

    static let textPrimary = Color(hex: 0xF6F4FF)
    static let textSecondary = Color(hex: 0xC4B7E2)
    static let textMuted = Color(hex: 0xA49DBB)

    static let danger = Color(hex: 0xFF6B8B)
    static let success = Color(hex: 0x6BE6B0)

    static let accentGradient = LinearGradient(
        colors: [accentLight, Color(hex: 0xAA85FF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGradient = LinearGradient(
        colors: [cardTop, cardMid, cardBottom],
        startPoint: .top,
        endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
