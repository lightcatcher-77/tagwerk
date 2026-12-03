import SwiftUI

extension Font {
    static let twLargeTitle  = Font.system(.largeTitle,  design: .rounded, weight: .bold)
    static let twTitle       = Font.system(.title2,      design: .rounded, weight: .bold)
    static let twSection     = Font.system(.title3,      design: .rounded, weight: .bold)
    static let twTask        = Font.system(.body,        design: .default, weight: .medium)
    static let twBody        = Font.system(.body)
    static let twMeta        = Font.system(.footnote,    design: .rounded, weight: .medium)
    static let twCaption     = Font.system(.caption,     design: .rounded, weight: .medium)
    static let twChip        = Font.system(.caption,     design: .rounded, weight: .semibold)
    static let twTimerInline = Font.system(.subheadline, design: .rounded, weight: .semibold).monospacedDigit()
    static let twPillTitle   = Font.system(.subheadline, design: .default, weight: .semibold)
    static let twFocusTitle  = Font.system(.title2,      design: .default, weight: .semibold)
    static let twMenuBarTime = Font.system(size: 46, weight: .thin).monospacedDigit()
}

/// Dünne Fokus-Ziffern (SF Pro Display Thin), skaliert mit Dynamic Type bis 1,35×.
struct TimerHeroFont: ViewModifier {
    enum Platform { case phone, mac }
    @ScaledMetric private var size: CGFloat
    private let base: CGFloat
    private let tracking: CGFloat

    init(_ platform: Platform = .phone) {
        let base: CGFloat = platform == .phone ? 80 : 104
        self.base = base
        self.tracking = platform == .phone ? -2 : -3
        self._size = ScaledMetric(wrappedValue: base, relativeTo: .largeTitle)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: min(size, base * 1.35), weight: .thin))
            .monospacedDigit()
            .tracking(tracking)
    }
}

extension View {
    func twTimerHero(_ platform: TimerHeroFont.Platform = .phone) -> some View {
        modifier(TimerHeroFont(platform))
    }
}
