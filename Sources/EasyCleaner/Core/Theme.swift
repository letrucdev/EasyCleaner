import AppKit
import SwiftUI

/// Colors of the EasyCleaner design. Light values are the design's; dark values keep the same roles.
enum Palette {
    /// The macOS selection blue (#0064E1 with the default accent); follows the user's accent color.
    static let accent = Color(nsColor: .selectedContentBackgroundColor)
    static let background = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    /// Fill of cards and grouped rows.
    static let card = Color(light: 0xF5F5F7, dark: 0x2A2A2C)
    /// Box borders and full-width dividers.
    static let separator = Color(light: 0xE5E5EA, dark: 0x3A3A3C)
    /// Hairlines between the rows of a box.
    static let rowSeparator = Color(light: 0xF0F0F3, dark: 0x313133)
    static let listHeader = Color(light: 0xFAFAFC, dark: 0x252527)
    static let secondaryText = Color(light: 0x636366, dark: 0x98989D)
    /// Focused row, and unselected bubbles in Space Lens.
    static let highlight = Color(light: 0xDCE8FA, dark: 0x1D3557)
    static let highlightBorder = Color(light: 0xA9C7F0, dark: 0x2F5A8F)
    static let highlightTrack = Color(light: 0xC6D8F3, dark: 0x2A4A75)
    /// Secondary text on a highlighted row.
    static let highlightSecondaryText = Color(light: 0x4A4A4F, dark: 0xB4B4BA)
    /// Empty part of capacity bars.
    static let track = Color(light: 0xDCDCE1, dark: 0x3A3A3C)
    /// Legend marker for free space, a step darker than the track it stands for.
    static let free = Color(light: 0xC7C7CC, dark: 0x5A5A5E)
    static let dashedBorder = Color(light: 0xAEAEB2, dark: 0x636366)

    // Category fills, drawn under white glyphs and in charts.
    static let purple = Color(hex: 0x8944AB)
    static let teal = Color(hex: 0x0E7C86)
    static let green = Color(hex: 0x248A3D)
    static let orange = Color(hex: 0xC93400)
    static let red = Color(hex: 0xD70015)
    static let graphite = Color(light: 0x3A3A3C, dark: 0x636366)
    static let gray = Color(light: 0x636366, dark: 0x8E8E93)

    static let warningFill = Color(light: 0xFFF1DE, dark: 0x4A3214)
    static let warningText = Color(light: 0x8A4B00, dark: 0xFFC069)
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
