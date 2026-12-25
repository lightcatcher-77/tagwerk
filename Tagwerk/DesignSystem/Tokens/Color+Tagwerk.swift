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

    // Semantische Farben (Design-System 3.1); im Obsidian-Design (Einstellungen) mit Navy/Beige-Werten.
    private static var obsidian: Bool { DesignStyle.current == .obsidian }
    private static func pick(_ classic: (UInt32, UInt32), _ obsidian: (UInt32, UInt32)) -> Color {
        let v = Self.obsidian ? obsidian : classic
        return Color(light: v.0, dark: v.1)
    }

    // Farben des Tagwerk-Sonnenaufgangs für Licht, Motiv und Fokus-Ring.
    static let twSunriseBlue = Color(hex: 0x409CFF)
    // Leuchten im Heute-Kopf und hinter der Sonne (Vorlage 12.12.): tieferes Blau, goldenes Warm.
    static let twGlowBlue = Color(light: 0x2698FF, dark: 0x167FFF)
    static let twGlowGold = Color(light: 0xFFD23C, dark: 0xFFBE16)
    static let twHourOnGold = Color(hex: 0x070C1A)
    static let twHourOnGlowEdge = Color(light: 0x070C1A, dark: 0xFFFFFF)
    static let twNavigationInk = Color(light: 0x102F59, dark: 0xE7F4FF)
    /// Grund der Heute-Ansicht: im Obsidian-Dunkel fast schwarz wie in der Vorlage, damit das Leuchten trägt.
    static var twTodayBackdrop: Color { pick((0xF2F2F7, 0x000000), (0xEEE6DD, 0x080C15)) }
    static var twNavigationGlass: Color { pick((0xE7F4FF, 0x2C2C2E), (0xE7F4FF, 0x23345A)) }
    // Verläufe der Tab-Icons (oben, unten); „Heute“ nutzt das farbige Logo.
    static let twTabPlan     = (Color(hex: 0xFF8A65), Color(hex: 0xFF4D6D))
    static let twTabCalendar = (Color(hex: 0xC08BFF), Color(hex: 0x6E7BFF))
    static let twTabQuests   = (Color(hex: 0xFFD54A), Color(hex: 0xFF8F2E))
    static let twTabReview   = (Color(hex: 0x6EF2B0), Color(hex: 0x18B8A6))
    static let twSunriseOutline = Color(hex: 0xD99A00)
    static let twSunriseGold = Color(hex: 0xFFD54A)
    /// Heller Kern der Sonne auf dem Fokus-Bogen.
    static let twSunCore = Color(light: 0xFFE07A, dark: 0xFFEBA6)
    static let twSunriseGlass = Color(light: 0x80B8E8, dark: 0xFFFFFF)
    static let twSunriseHorizon = Color(light: 0x397DB6, dark: 0xE2F3FF)

    static var twBackground: Color    { pick((0xF2F2F7, 0x000000), (0xEEE6DD, 0x0F1A33)) }
    static var twSurface1: Color      { pick((0xFFFFFF, 0x1C1C1E), (0xF8F3ED, 0x192747)) }
    static var twSurface2: Color      { pick((0xE5E5EA, 0x2C2C2E), (0xECE4DA, 0x23345A)) }
    static var twTextPrimary: Color   { pick((0x000000, 0xFFFFFF), (0x575279, 0xC6CEEF)) }
    static let twCheckedNoteText = Color(light: 0x575279, dark: 0xC6CEEF)
    static var twTextSecondary: Color { pick((0x636366, 0xAEAEB2), (0x525252, 0x8E98C2)) }
    static var twAccent: Color        { pick((0x005BBF, 0x409CFF), (0x3561CF, 0x3F6BD6)) }
    /// Kleiner Akzent-Text (aktiver Tab, Links): im Obsidian-Dunkel Cyan, weil `twAccent` dort nur 3,5 : 1 hat.
    static var twAccentText: Color    { pick((0x005BBF, 0x409CFF), (0x3561CF, 0x11B7C5)) }
    static var twOnAccent: Color      { pick((0xFFFFFF, 0x000000), (0xFFFFFF, 0xFFFFFF)) }
    static var twSuccess: Color       { pick((0x1F7A37, 0x30D158), (0x1F7A37, 0x67C48F)) }
    static var twWarning: Color       { pick((0x985600, 0xFFD60A), (0x985600, 0xC9BE3E)) }
    static var twDanger: Color        { pick((0xC90014, 0xFF6961), (0xC90014, 0xE78284)) }
    /// Tiefste Fläche (Fokus-Hintergrund): Obsidian-Dunkel `#070C1A`, sonst wie `twBackground`.
    static var twBackgroundDeep: Color { pick((0xF2F2F7, 0x000000), (0xEEE6DD, 0x070C1A)) }
    static var twHairline: Color      { pick((0xD1D1D6, 0x38383A), (0xE2D8CD, 0x192747)) }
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

    #if canImport(UIKit)
    /// Quest-Punkt für Menüs auf iPhone und iPad: Menüs färben Symbole sonst in der Akzentfarbe ein.
    var menuDotImage: UIImage? {
        UIImage(systemName: "circle.fill")?.withTintColor(UIColor(color), renderingMode: .alwaysOriginal)
    }
    #endif

    /// Eintrag für SwiftUI-Menüs: Quest-Punkt und Name. Der Mac lässt Symbole in Menüs sonst weg.
    func menuLabel(_ name: String) -> some View {
        Label {
            Text(name)
        } icon: {
            #if canImport(UIKit)
            if let menuDotImage { Image(uiImage: menuDotImage) }
            #else
            Image(nsImage: NSImage(size: NSSize(width: TW.Size.suggestionDot, height: TW.Size.suggestionDot), flipped: false) { rect in
                NSColor(color).setFill()
                NSBezierPath(ovalIn: rect).fill()
                return true
            })
            #endif
        }
        .labelStyle(.titleAndIcon)
    }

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
