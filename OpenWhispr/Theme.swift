import SwiftUI
import AppKit

// Warm paper in light mode, warm graphite in dark mode.
// Every color resolves at draw time, so views follow the system appearance automatically.
enum Theme {
    // Surfaces
    static let bg = adaptive(light: 0xFAFAF8, dark: 0x1C1B19)
    static let sidebarBg = adaptive(light: 0xF5F4F0, dark: 0x191816)
    static let sidebarSel = adaptive(light: 0xEDE9DE, dark: 0x2E2C28)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x242320)
    static let fieldBg = adaptive(light: 0xF2F1EC, dark: 0x151412)  // inset: darker than its surroundings

    // Text — four levels
    static let text = adaptive(light: 0x1A1A1A, dark: 0xEDEBE6)
    static let textSecondary = adaptive(light: 0x75736E, dark: 0x9C9991)
    static let textTertiary = adaptive(light: 0xA3A19B, dark: 0x6E6B65)

    // Lines
    static let divider = adaptive(light: 0xE8E6E0, dark: 0x302E2A)

    // The notch island is always black, in both appearances
    static let island = Color.black

    // Mode colors — shared with the notch HUD; used only to carry meaning
    static let recording = Color.red
    static let locked = Color.orange
    static let summarize = Color.purple
    static let question = Color.blue
    static let success = Color.green

    // 4pt grid
    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let sm: CGFloat = 6    // inputs, chips, buttons
        static let md: CGFloat = 10   // cards
        static let lg: CGFloat = 14   // sheets, large panels
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return nsColor(hex: isDark ? dark : light)
        })
    }

    private static func nsColor(hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// The "fn" key-cap used wherever the app teaches the hotkey
struct KeyCap: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 20)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(0.12), radius: 0, x: 0, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Theme.divider, lineWidth: 1)
            )
    }
}
