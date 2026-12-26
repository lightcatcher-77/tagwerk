import SwiftUI

/// Das Sonnenmotiv aus dem Tagwerk-Logo, ohne App-Icon-Hintergrund.
struct Sunrise: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .bottom) {
            if !reduceTransparency {
                // Weiter blauer Hof, darin ein goldener Schein um die Sonne und ein Lichtreflex am Horizont.
                glow(.twGlowBlue, opacity: scheme == .dark ? 0.46 : 0.30, width: 470, height: 350, rise: 50)
                glow(.twGlowGold, opacity: scheme == .dark ? 0.82 : 0.70, width: 270, height: 164, rise: 24)
            }
            halfCircle(width: 104, opacity: 0.25)
            halfCircle(width: 72, opacity: 0.4)
            HalfSun().fill(Color.twSunriseGold.gradient).frame(width: 38, height: 19)
                .shadow(color: Color.twSunriseGold.opacity(0.8), radius: 10)
            // Horizont läuft an den Enden aus und leuchtet leicht.
            Capsule()
                .fill(LinearGradient(colors: [.clear, Color.twSunriseHorizon, Color.twSunriseHorizon, .clear],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 140, height: 2)
                .shadow(color: Color.twSunriseHorizon.opacity(0.9), radius: 6)
            if !reduceTransparency {
                glow(.twSunriseHorizon, opacity: 0.9, width: 104, height: 14, rise: 1)
            }
        }
        .scaleEffect(1.15, anchor: .bottom)   // Größe wie in der Vorlage
        .frame(width: 140, height: 76, alignment: .bottom)
        .allowsHitTesting(false)   // Der Schein reicht über das Eingabefeld darüber und fing dort das Tippen ab.
        .accessibilityHidden(true)
    }

    /// Weicher Schein, `rise` über dem Horizont; liegt außerhalb des Rahmens und verschiebt nichts.
    private func glow(_ color: Color, opacity: Double, width: CGFloat, height: CGFloat, rise: CGFloat) -> some View {
        Ellipse()
            .fill(EllipticalGradient.glow(color, opacity: opacity))
            .frame(width: width, height: height)
            .offset(y: height / 2 - rise)
    }

    private func halfCircle(width: CGFloat, opacity: Double) -> some View {
        HalfSun()
            .fill(LinearGradient(colors: [Color.twSunriseGlass.opacity(opacity), Color.twSunriseBlue.opacity(opacity * 0.5)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(HalfSun().stroke(Color.twSunriseGlass.opacity(0.55), lineWidth: 0.8))
            .frame(width: width, height: width / 2)
    }
}

extension EllipticalGradient {
    /// Verlauf, der wie ein Lichtschein ausläuft (ungefähr eine Glockenkurve).
    static func glow(_ color: Color, opacity: Double) -> EllipticalGradient {
        EllipticalGradient(stops: [(1.0, 0.0), (0.96, 0.1), (0.83, 0.2), (0.66, 0.3), (0.48, 0.4),
                                    (0.32, 0.5), (0.19, 0.6), (0.07, 0.75), (0.015, 0.9), (0, 1)]
            .map { Gradient.Stop(color: color.opacity(opacity * $0.0), location: $0.1) })
    }
}

private struct HalfSun: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                      control1: CGPoint(x: rect.minX, y: rect.minY - rect.height / 3),
                      control2: CGPoint(x: rect.maxX, y: rect.minY - rect.height / 3))
        path.closeSubpath()
        return path
    }
}
