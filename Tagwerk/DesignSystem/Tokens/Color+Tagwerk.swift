import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red:   Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8)  & 0xFF) / 255,
                  blue:  Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// Dynamische Farbe für Hell/Dunkel auf iOS und macOS.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: Color.channel(hex, 16), green: Color.channel(hex, 8),
                           blue: Color.channel(hex, 0), alpha: 1)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: Color.channel(hex, 16), green: Color.channel(hex, 8),
                           blue: Color.channel(hex, 0), alpha: 1)
        })
        #endif
    }

    private static func channel(_ hex: UInt32, _ shift: UInt32) -> CGFloat {
        CGFloat((hex >> shift) & 0xFF) / 255
    }

    // Semantische Farben (Design-System 3.1)
    static let twBackground    = Color(light: 0xF2F2F7, dark: 0x000000)
    static let twSurface1      = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let twSurface2      = Color(light: 0xE5E5EA, dark: 0x2C2C2E)
    static let twTextPrimary   = Color(light: 0x000000, dark: 0xFFFFFF)
    static let twTextSecondary = Color(light: 0x636366, dark: 0xAEAEB2)
    static let twAccent        = Color(light: 0x005BBF, dark: 0x409CFF)
    static let twOnAccent      = Color(light: 0xFFFFFF, dark: 0x000000)
    static let twSuccess       = Color(light: 0x1F7A37, dark: 0x30D158)
    static let twWarning       = Color(light: 0x985600, dark: 0xFFD60A)
    static let twDanger        = Color(light: 0xC90014, dark: 0xFF6961)
    static let twHairline      = Color(light: 0xD1D1D6, dark: 0x38383A)
}

/// Die zehn Quest-Farben (3.1). Persistiert als rawValue.
enum QuestColor: String, CaseIterable, Codable, Identifiable {
    case red, orange, mint, green, yellow, cyan, indigo, violet, pink, brown
    var id: String { rawValue }

    private var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .red:    (0xC4261E, 0xFF7A72)
        case .orange: (0xA65300, 0xFFA54F)
        case .mint:   (0x0A7268, 0x5AE0CF)
        case .green:  (0x1C7A3B, 0x4CD97B)
        case .yellow: (0x7F6400, 0xFFD54A)
        case .cyan:   (0x086A85, 0x5FD3F5)
        case .indigo: (0x4B47C9, 0x8E8BFF)
        case .violet: (0x7A35B8, 0xC78BFF)
        case .pink:   (0xB0215F, 0xFF7AB8)
        case .brown:  (0x7A5636, 0xC9A27E)
        }
    }
    /// Dynamisch für Hell/Dunkel.
    var color: Color { Color(light: hex.light, dark: hex.dark) }
    /// Text und Symbole auf voll gefüllter Quest-Farbe: Schwarz oder Weiß, je nachdem, was mehr Kontrast hat (4,5:1).
    var onColor: Color {
        Color(light: Self.contrastHex(on: hex.light), dark: Self.contrastHex(on: hex.dark))
    }

    private static func contrastHex(on hex: UInt32) -> UInt32 {
        func lin(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * lin(16) + 0.7152 * lin(8) + 0.0722 * lin(0)
        // Weiß (L = 1) gegen Schwarz (L = 0): Weiß gewinnt erst bei dunklen Farben.
        return 1.05 / (luminance + 0.05) >= (luminance + 0.05) / 0.05 ? 0xFFFFFF : 0x000000
    }

    /// Immer die Dunkel-Variante (Menüleiste, Live Activity auf Schwarz).
    var onBlack: Color { Color(hex: hex.dark) }
    /// Dunkel-Variante als Hex-Text (z. B. für Vorssaints Insel).
    var onBlackHex: String { String(format: "%06X", hex.dark) }

    var displayName: String {
        switch self {
        case .red:    "Rot"
        case .orange: "Orange"
        case .mint:   "Mint"
        case .green:  "Grün"
        case .yellow: "Gelb"
        case .cyan:   "Cyan"
        case .indigo: "Indigo"
        case .violet: "Violett"
        case .pink:   "Pink"
        case .brown:  "Braun"
        }
    }

    /// Reihenfolge für neue Quests: beginnend mit Mint, dann der Reihe nach.
    static let suggestionOrder: [QuestColor] = [.mint, .green, .yellow, .orange, .red, .pink, .violet, .indigo, .cyan, .brown]

    /// Die am wenigsten genutzte Farbe, bei Gleichstand in `suggestionOrder`.
    static func suggestion(used: [QuestColor]) -> QuestColor {
        suggestionOrder.min { a, b in
            used.filter { $0 == a }.count < used.filter { $0 == b }.count
        } ?? .mint
    }
}
