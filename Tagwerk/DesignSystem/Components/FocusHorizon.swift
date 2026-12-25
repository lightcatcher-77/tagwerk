import SwiftUI

/// Halbkreis über dem Horizont, auf dem die Sonne den Fortschritt anzeigt (5.12). Immer doppelt so breit wie hoch.
struct FocusHorizonArc: View {
    let progress: Double
    let width: CGFloat
    /// Pomodoro-Pause: Bogen und Sonne in dieser Farbe statt Blau und Gold.
    var restColor: Color? = nil

    private var radius: CGFloat { width / 2 }
    private var sunSize: CGFloat { max(36, width * 0.075) }

    var body: some View {
        let sun = FocusHorizon.sun(progress: progress, in: CGRect(x: 0, y: 0, width: width, height: radius))
        let blue = restColor ?? .twSunriseBlue
        let done = LinearGradient(stops: [.init(color: blue.opacity(0.45), location: 0),
                                          .init(color: blue, location: 0.5),
                                          .init(color: restColor ?? .twSunriseGold, location: 1)],
                                  startPoint: .leading, endPoint: UnitPoint(x: max(0.02, sun.x / width), y: 0.5))
        ZStack {
            HorizonArcShape()
                .fill(LinearGradient(colors: [.twSunriseGlass.opacity(0.10), .twSunriseGlass.opacity(0.26)],
                                     startPoint: .top, endPoint: .bottom))
                .blur(radius: max(5, radius * 0.035))
            HorizonArcShape()
                .stroke(Color.twTextPrimary.opacity(0.14), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .blur(radius: 0.8)
            HorizonArcShape().trim(from: 0, to: progress)
                .stroke(done, style: StrokeStyle(lineWidth: max(6, radius * 0.036), lineCap: .round))
                .opacity(0.55)
                .blur(radius: max(3, radius * 0.018))
            HorizonArcShape().trim(from: 0, to: progress)
                .stroke(done, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .opacity(0.8)
                .blur(radius: 0.8)
            Circle()
                .fill(RadialGradient(stops: [.init(color: restColor ?? .twSunCore, location: 0),
                                             .init(color: restColor ?? .twSunriseGold, location: 0.58),
                                             .init(color: (restColor ?? .twSunriseGold).opacity(0.5), location: 0.72),
                                             .init(color: (restColor ?? .twSunriseGold).opacity(0), location: 1)],
                                     center: .center, startRadius: 0, endRadius: sunSize * 0.75))
                .frame(width: sunSize * 1.5, height: sunSize * 1.5)
                .position(sun)
        }
        .frame(width: width, height: radius)
        .accessibilityHidden(true)
    }
}

/// Himmel und Boden hinter dem Bogen: Schein um die Sonne, weiche Horizontlinie über die ganze Breite. Kein Glas.
struct FocusHorizonBackground: View {
    /// Rahmen des Bogens im Koordinatenraum `FocusHorizon.space`.
    let arc: CGRect
    let progress: Double
    var restColor: Color? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let dark = scheme == .dark
        let glow = restColor ?? .twGlowGold
        GeometryReader { geo in
            let origin = geo.frame(in: .named(FocusHorizon.space)).origin
            let frame = arc.offsetBy(dx: -origin.x, dy: -origin.y)
            let sun = FocusHorizon.sun(progress: progress, in: frame)
            let ground = max(0, geo.size.height - frame.maxY + 30)
            ZStack {
                Color.twBackgroundDeep
                if !reduceTransparency {
                    LinearGradient(stops: [.init(color: .twSunriseBlue.opacity(0), location: 0),
                                           .init(color: .twSunriseBlue.opacity(dark ? 0.20 : 0.16), location: 0.16),
                                           .init(color: .twSunriseBlue.opacity(0.04), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: geo.size.width, height: ground)
                        .position(x: geo.size.width / 2, y: frame.maxY - 30 + ground / 2)
                    light(glow, opacity: 0.42, width: frame.width * 1.15, height: frame.width * 1.15)
                        .position(sun)
                    light(glow, opacity: 0.42, width: frame.width * 0.55, height: frame.width * 0.13)
                        .position(x: sun.x, y: frame.maxY + TW.Space.xs)
                }
                Rectangle()
                    .fill(LinearGradient(colors: [.twSunriseHorizon.opacity(0), .twSunriseHorizon.opacity(0.5), .twSunriseHorizon.opacity(0)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(frame.width * 1.3, geo.size.width), height: 5)
                    .blur(radius: 1.8)
                    .position(x: frame.midX, y: frame.maxY)
            }
        }
        .ignoresSafeArea()
    }

    private func light(_ color: Color, opacity: Double, width: CGFloat, height: CGFloat) -> some View {
        Ellipse()
            .fill(EllipticalGradient.glow(color, opacity: opacity))
            .frame(width: width, height: height)
    }
}

enum FocusHorizon {
    static let space = "focusHorizon"

    /// Ohne geplante Dauer und ohne Pomodoro geht der Bogen eine Stunde; danach beginnt er für die nächste neu.
    static func progress(elapsed: TimeInterval, target: TimeInterval) -> Double {
        target > 0 ? (elapsed / target).clamped(to: 0...1)
                   : max(0, elapsed).truncatingRemainder(dividingBy: 3600) / 3600
    }

    /// Mittelpunkt der Sonne: von links unten über den Scheitel nach rechts unten.
    static func sun(progress: Double, in arc: CGRect) -> CGPoint {
        let angle = Double.pi * (1 - progress)
        return CGPoint(x: arc.midX + arc.width / 2 * cos(angle), y: arc.maxY - arc.width / 2 * sin(angle))
    }
}

private struct HorizonArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY), radius: rect.width / 2,
                        startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        }
    }
}
