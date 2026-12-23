import SwiftUI

/// Dark + lavender palette from the approved design.
enum Theme {
    static let bg = Color(hex: 0x0A0A0C)
    static let surface = Color(hex: 0x1B1B1F)
    static let sheet = Color(hex: 0x151518)
    static let line = Color(hex: 0x27272C)
    static let lane = Color(hex: 0x141417)

    static let accent = Color(hex: 0xB9A6FF)
    static let onAccent = Color(hex: 0x0A0A0C)

    static let text = Color(hex: 0xF2F2F4)
    static let textSecondary = Color(hex: 0x9A9AA2)
    static let textMuted = Color(hex: 0x6E6E76)

    /// One colour per timeline track type.
    enum Track {
        static let voiceFill = Color(hex: 0x1B3354)
        static let voiceStroke = Color(hex: 0x7DB8FF)
        static let voiceLabel = Color(hex: 0xD6E8FF)

        static let musicFill = Color(hex: 0x12301F)
        static let musicStroke = Color(hex: 0x3DDC97)
        static let musicLabel = Color(hex: 0xCFF7E3)

        static let text = Color(hex: 0xF5A524)
        static let onText = Color(hex: 0x1A1206)

        static let caption = Color(hex: 0xFF85BF)
        static let onCaption = Color(hex: 0x2A0A1A)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// "00:12" style time label.
func timecode(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    return String(format: "%02d:%02d", total / 60, total % 60)
}
