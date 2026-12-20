import SwiftUI

enum Theme {
    static let background = Color(hex: 0x0A0918)
    static let backgroundLift = Color(hex: 0x14122A)
    static let accent = Color(hex: 0x9B6CFF)
    static let accent2 = Color(hex: 0xFF6FB5)
    static let accent3 = Color(hex: 0x4FD8FF)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}
