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
private struct TWPlainHoverStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TWPlainHoverBody(configuration: configuration)
    }
}

private struct TWPlainHoverBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle.tw(TW.Radius.s)
                    .fill(Color.twTextPrimary.opacity(isEnabled && (hovered || configuration.isPressed) ? 0.10 : 0))
                    .allowsHitTesting(false)
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : TW.Motion.quick, value: hovered)
    }
}
#endif

extension View {
    @ViewBuilder func twPlainButtonStyle() -> some View {
        #if os(macOS)
        self.buttonStyle(TWPlainHoverStyle())
        #else
        self.buttonStyle(.plain)
        #endif
    }
}
