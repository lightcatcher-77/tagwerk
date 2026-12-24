import SwiftUI

/// Fortschrittsbalken (5.4).
struct ProgressBarTW: View {
    let value: Double            // 0…1
    let color: Color
    var height: CGFloat = TW.Size.progressBar
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.twSurface2)
                Capsule().fill(color).frame(width: geo.size.width * value.clamped(to: 0...1))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) Prozent")
    }
}

/// Fortschrittsring (5.4).
struct ProgressRingTW: View {
    let value: Double
    let color: Color
    var size: CGFloat = TW.Size.ringMedium
    /// Feste Strichstärke statt Anteil an der Größe (Obsidian-Fokus).
    var lineWidth: CGFloat? = nil
    var sunrise = false
    var body: some View {
        let line = lineWidth ?? max(TW.Size.ringMinStroke, size * TW.Size.ringStrokeRatio)
        ZStack {
            Circle().stroke(Color.twTextPrimary.opacity(0.12), lineWidth: line)
            Circle().trim(from: 0, to: value.clamped(to: 0...1))
                .stroke(sunrise ? AnyShapeStyle(AngularGradient(colors: [.twSunriseBlue, .twSunriseBlue, .twSunriseGold], center: .center)) : AnyShapeStyle(color),
                        style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) Prozent")
    }
}

#Preview("Fortschritt") {
    VStack(spacing: TW.Space.l) {
        ProgressBarTW(value: 0.62, color: QuestColor.mint.color)
        HStack { ProgressRingTW(value: 0.62, color: QuestColor.orange.color, size: TW.Size.ringLarge) }
    }
    .padding()
    .background(Color.twBackground)
}
