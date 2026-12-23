import SwiftUI
import CoreText

extension Font {
    /// Meldet die mitgelieferten Obsidian-Schriften beim System an (einmal beim Start).
    static func registerTagwerkFonts() {
        for name in ["NunitoSans-Regular", "NunitoSans-Bold", "Fraunces-Soft-800"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Kopfzeile des Fokus im Obsidian-Look: Nunito Sans Bold 11,5.
    static var twFocusKicker: Font { nunito(11.5, .caption2, bold: true) }

    // Aktuelles Design: SF Rounded. Obsidian-Design: Fraunces (Titel) und Nunito Sans (Text).
    private static var obsidian: Bool { DesignStyle.current == .obsidian }
    private static func fraunces(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("TagwerkFrauncesSoft-ExtraBold", size: size, relativeTo: style)
    }
    /// Feste Schnitte (400/700) statt der variablen Datei: iOS findet benannte Instanzen nicht und fiele auf Helvetica zurück.
    private static func nunito(_ size: CGFloat, _ style: Font.TextStyle, bold: Bool = false) -> Font {
        .custom(bold ? "TagwerkNunitoSans-Bold" : "TagwerkNunitoSans-Regular", size: size, relativeTo: style)
    }

    static var twLargeTitle: Font { obsidian ? fraunces(34, .largeTitle) : .system(.largeTitle, design: .rounded, weight: .bold) }
    static var twTitle: Font      { obsidian ? fraunces(22, .title2) : .system(.title2, design: .rounded, weight: .bold) }
    static var twSection: Font    { obsidian ? fraunces(20, .title3) : .system(.title3, design: .rounded, weight: .bold) }
    static var twTask: Font       { obsidian ? nunito(17, .body) : .system(.body, design: .default, weight: .medium) }
    static var twBody: Font       { obsidian ? nunito(17, .body) : .system(.body) }
    static var twMeta: Font       { obsidian ? nunito(13, .footnote) : .system(.footnote, design: .rounded, weight: .medium) }
    static var twCaption: Font    { obsidian ? nunito(12, .caption) : .system(.caption, design: .rounded, weight: .medium) }
    static var twChip: Font       { obsidian ? nunito(12, .caption, bold: true) : .system(.caption, design: .rounded, weight: .semibold) }
    static var twSubheadline: Font { obsidian ? nunito(15, .subheadline) : .subheadline }
    static let twFormatIcon = Font.system(size: 19)
    static let twTimerInline = Font.system(.subheadline, design: .rounded, weight: .semibold).monospacedDigit()
    static var twPillTitle: Font  { obsidian ? nunito(15, .subheadline, bold: true) : .system(.subheadline, design: .default, weight: .semibold) }
    static var twFocusTitle: Font { obsidian ? fraunces(30, .title) : .system(.title2, design: .default, weight: .semibold) }
}

/// Dünne Fokus-Ziffern (SF Pro Display Thin), skaliert mit Dynamic Type bis 1,35×.
/// `scale` verkleinert die Ziffern mit dem Fokus-Ring, wenn das Fenster klein ist.
struct TimerHeroFont: ViewModifier {
    enum Platform { case phone, mac }
    @ScaledMetric private var size: CGFloat
    private let base: CGFloat
    private let tracking: CGFloat
    private let scale: CGFloat

    init(_ platform: Platform = .phone, scale: CGFloat = 1) {
        let base: CGFloat = platform == .phone ? (DesignStyle.current == .obsidian ? 76 : 80) : 104
        self.base = base
        self.tracking = platform == .phone ? -2 : -3
        self.scale = scale
        self._size = ScaledMetric(wrappedValue: base, relativeTo: .largeTitle)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: min(size, base * 1.35) * scale, weight: .thin))
            .monospacedDigit()
            .tracking(tracking * scale)
    }
}

extension View {
    func twTimerHero(_ platform: TimerHeroFont.Platform = .phone, scale: CGFloat = 1) -> some View {
        modifier(TimerHeroFont(platform, scale: scale))
    }
}
