import SwiftUI

/// Umgebungslicht hinter dem Fokus-Timer (5.12). Kein Glas.
struct AmbientBackground: View {
    let primary: QuestColor
    var secondary: QuestColor = .orange
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.twBackground
            if !reduceTransparency {
                GeometryReader { geo in
                    Circle().fill(primary.color)
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55)
                        .position(x: geo.size.width * 0.25, y: geo.size.height * 0.3)
                        .opacity(scheme == .dark ? 0.55 : 0.35)
                    Circle().fill(secondary.color)
                        .frame(width: geo.size.width * 0.8, height: geo.size.height * 0.5)
                        .position(x: geo.size.width * 0.9, y: geo.size.height * 0.85)
                        .opacity(scheme == .dark ? 0.35 : 0.22)
                }
                .blur(radius: 70)
            }
        }
        .ignoresSafeArea()
    }
}
