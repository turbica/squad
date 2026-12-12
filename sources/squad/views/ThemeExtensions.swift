import SwiftUI
import AppKit
import SquadCore

extension Color {
    init(hex: String, opacity: Double = 1.0) {
        if let (r, g, b) = ThemeRegistry.hexComponents(hex) {
            self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
        } else {
            self.init(.sRGB, red: 0.12, green: 0.12, blue: 0.16, opacity: opacity)
        }
    }
}

extension NSColor {
    static func fromHex(_ hex: String, alpha: CGFloat = 1.0) -> NSColor {
        if let (r, g, b) = ThemeRegistry.hexComponents(hex) {
            return NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: alpha)
        }
        return NSColor(srgbRed: 0.12, green: 0.12, blue: 0.16, alpha: alpha)
    }
}

extension AppTheme {
    var bgColor: Color { Color(hex: background) }
    var fgColor: Color { Color(hex: foreground) }
    var sidebarColor: Color { Color(hex: sidebarBackground) }
    var panelColor: Color { Color(hex: panelBackground) }
    var accentColor: Color { Color(hex: accent) }
    var borderColor: Color { Color(hex: border) }
    var mutedFgColor: Color { Color(hex: foreground, opacity: 0.65) }
    var subtleFgColor: Color { Color(hex: foreground, opacity: 0.42) }
    var elevatedSurfaceColor: Color {
        isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
    }
}
