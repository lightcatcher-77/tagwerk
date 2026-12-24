import SwiftUI

/// Umgebungslicht hinter dem Fokus-Timer (5.12). Kein Glas.
struct AmbientBackground: View {
    /// Licht in der Pomodoro-Pause.
    var lightOverride: Color? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if DesignStyle.current == .obsidian { obsidianBody } else { classicBody }
    }

    /// Obsidian: tiefe Grundfläche mit warmem und blauem Licht.
    private var obsidianBody: some View {
        let dark = scheme == .dark
        return ZStack {
            (dark ? Color.twBackgroundDeep : Color.twBackground)
            if !reduceTransparency {
                GeometryReader { geo in
                    light(lightOverride ?? Color.twGlowGold, opacity: dark ? 0.16 : 0.20, size: geo.size,
                          center: UnitPoint(x: 0.5, y: 0.28), width: 1.2, height: 0.6)
                    light(Color.twGlowBlue, opacity: dark ? 0.18 : 0.16, size: geo.size,
                          center: UnitPoint(x: 0.8, y: 1), width: 0.9, height: 0.5)
                }
                .animation(reduceMotion ? nil : TW.Motion.standard, value: lightOverride != nil)
            }
        }
        .ignoresSafeArea()
    }

    /// Radialer Fleck: Ausdehnung als Anteil der Fläche, nach außen auf 0.
    private func light(_ color: Color, opacity: Double, size: CGSize, center: UnitPoint, width: CGFloat, height: CGFloat) -> some View {
        let w = size.width * width, h = size.height * height
        return Ellipse()
            .fill(RadialGradient(colors: [color.opacity(opacity), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: w / 2))
            .frame(width: w, height: w)
            .scaleEffect(x: 1, y: h / w)
            .frame(width: w, height: h)
            .position(x: size.width * center.x, y: size.height * center.y)
    }

    private var classicBody: some View {
        ZStack {
            Color.twBackground
            if !reduceTransparency {
                GeometryReader { geo in
                    Circle().fill(lightOverride ?? Color.twGlowGold)
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55)
                        .position(x: geo.size.width * 0.25, y: geo.size.height * 0.3)
                        .opacity(scheme == .dark ? 0.18 : 0.20)
                    Circle().fill(Color.twGlowBlue)
                        .frame(width: geo.size.width * 0.8, height: geo.size.height * 0.5)
                        .position(x: geo.size.width * 0.9, y: geo.size.height * 0.85)
                        .opacity(scheme == .dark ? 0.18 : 0.16)
                }
                .blur(radius: 70)
            }
        }
        .ignoresSafeArea()
    }
}


/// Dezente Lichtflächen hinter den soliden Inhalten der Hauptansichten.
struct PageGlow: View {
    enum Placement { case plan, quests, review, calendar(CGFloat, CGFloat) }
    let placement: Placement
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let dark = scheme == .dark
            ZStack {
                if !reduceTransparency {
                    switch placement {
                    case .plan:
                        glow(.twGlowBlue, dark ? 0.39 : 0.44, size.width * 0.98, size.height * 0.48, size.width * 0.27, size.height * 0.5)
                        glow(.twGlowGold, dark ? 0.33 : 0.52, size.width, size.height * 0.42, size.width * 0.73, size.height * 0.52)
                    case .quests:
                        glow(.twGlowBlue, dark ? 0.32 : 0.36, size.width * 1.8, size.height * 1.2, size.width * 0.2, size.height * 0.25)
                        glow(.twGlowGold, dark ? 0.27 : 0.44, size.width * 1.8, size.height * 1.2, size.width * 0.8, size.height * 0.75)
                    case .review:
                        glow(.twGlowBlue, dark ? 0.35 : 0.40, size.width * 1.4, size.height * 0.55, size.width * 0.27, size.height * 0.77)
                        glow(.twGlowGold, dark ? 0.36 : 0.52, size.width * 1.3, size.height * 0.48, size.width * 0.73, size.height * 0.94)
                    case .calendar(let x, let y):
                        glow(.twGlowBlue, dark ? 0.20 : 0.18, 220, 220, x + 96, y - 64)
                        glow(.twGlowGold, 0.64, 190, 240, x, y)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, _ opacity: Double, _ width: CGFloat, _ height: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Ellipse()
            .fill(EllipticalGradient.glow(color, opacity: opacity))
            .frame(width: width, height: height)
            .position(x: x, y: y)
    }
}

/// Getrennte Lichtquellen halten die goldene Mitte frei von der blauen Komplementärfarbe.
struct TodayHeaderGlow: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let dark = scheme == .dark
            ForEach([0.18, 0.82] as [CGFloat], id: \.self) { x in
                Ellipse()
                    .fill(EllipticalGradient.glow(.twGlowBlue, opacity: dark ? 0.46 : 0.51))
                    .frame(width: size.width * 0.86, height: size.height * 1.85)
                    .position(x: size.width * x, y: size.height * 0.08)
            }
            Ellipse()
                .fill(EllipticalGradient.glow(.twGlowGold, opacity: dark ? 0.56 : 0.76))
                .frame(width: size.width * 0.86, height: size.height * 1.55)
                .position(x: size.width / 2, y: size.height * 0.23)
        }
    }
}
