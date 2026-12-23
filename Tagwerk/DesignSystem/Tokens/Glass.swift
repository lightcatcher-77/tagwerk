import SwiftUI

/// Liquid Glass mit Fallback für „Transparenz reduzieren“ (3.5).
struct TWGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    var tint: Color? = nil
    var interactive = false
    var clear = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(tint ?? .twSurface2, in: shape)
                .overlay(shape.stroke(Color.twHairline, lineWidth: 1))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }

    private var glass: Glass {
        var g: Glass = clear ? .clear : .regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}

extension View {
    /// Kapsel-Glas (Standard für Steuer-Elemente).
    func twGlass(tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        modifier(TWGlass(shape: Capsule(), tint: tint, interactive: interactive, clear: clear))
    }
    /// Glas in beliebiger Form (Panels, Kreise).
    func twGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        modifier(TWGlass(shape: shape, tint: tint, interactive: interactive, clear: clear))
    }
}


/// Zurückhaltende Rückmeldung für eigene, rahmenlose Mac-Buttons.
/// System-Buttons behalten ihre nativen Hover-Zustände.
#if os(macOS)
private struct TWPlainHoverStyle<S: Shape>: ButtonStyle {
    let shape: S
    let outset: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        TWPlainHoverBody(shape: shape, outset: outset, configuration: configuration)
    }
}

private struct TWPlainHoverBody<S: Shape>: View {
    let shape: S
    let outset: CGFloat
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    var body: some View {
        configuration.label
            .overlay {
                shape
                    .fill(Color.twTextPrimary.opacity(isEnabled && (hovered || configuration.isPressed) ? 0.10 : 0))
                    .padding(-outset)
                    .allowsHitTesting(false)
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : TW.Motion.quick, value: hovered)
    }
}
#endif

extension View {
    /// `shape`: Form der Hover-Fläche, bei runden Knöpfen `Circle()` oder `Capsule()`. `outset` wie bei twHoverHighlight.
    @ViewBuilder func twPlainButtonStyle<S: Shape>(in shape: S = RoundedRectangle.tw(TW.Radius.s), outset: CGFloat = 0) -> some View {
        #if os(macOS)
        self.buttonStyle(TWPlainHoverStyle(shape: shape, outset: outset))
        #else
        self.buttonStyle(.plain)
        #endif
    }
}


/// Dieselbe Hover-Fläche wie twPlainButtonStyle, für randlose System-Buttons und Tipp-Flächen.
/// `outset` lässt die Fläche über kleine Symbole hinausragen, ohne das Layout zu ändern.
/// iPad: unverändert, dort heben die Knöpfe sich unter dem Zeiger selbst hervor.
#if os(macOS)
private struct TWHoverHighlight<S: Shape>: ViewModifier {
    let shape: S
    let outset: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .overlay {
                shape.fill(Color.twTextPrimary.opacity(isEnabled && hovered ? 0.10 : 0))
                    .padding(-outset)
                    .allowsHitTesting(false)
            }
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : TW.Motion.quick, value: hovered)
    }
}
#endif

extension View {
    @ViewBuilder func twHoverHighlight<S: Shape>(in shape: S, outset: CGFloat = 0) -> some View {
        #if os(macOS)
        modifier(TWHoverHighlight(shape: shape, outset: outset))
        #else
        self
        #endif
    }
}


/// Obsidian, Hellmodus: Karten liegen mit Rand und weichem Schatten auf dem Beige. Sonst unverändert.
private struct TWCardLift: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let radius: CGFloat

    @ViewBuilder func body(content: Content) -> some View {
        if DesignStyle.current == .obsidian && scheme == .light {
            let ink = Color(hex: 0x575279)
            content
                .overlay(RoundedRectangle.tw(radius).strokeBorder(Color.twHairline, lineWidth: 1).allowsHitTesting(false))
                .shadow(color: ink.opacity(0.06), radius: 2, y: 1)
                .shadow(color: ink.opacity(0.05), radius: 18, y: 6)
        } else {
            content
        }
    }
}

extension View {
    func twCardLift(_ radius: CGFloat) -> some View { modifier(TWCardLift(radius: radius)) }
}
