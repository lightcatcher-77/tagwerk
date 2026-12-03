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
