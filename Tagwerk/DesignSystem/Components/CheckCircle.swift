import SwiftUI

/// Abhak-Kreis (5.2): 24 pt sichtbar, 44 pt Trefferfläche.
struct CheckCircle: View {
    let isDone: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(color, lineWidth: TW.Size.checkStroke)
                if isDone {
                    Circle().fill(color)
                    Image(systemName: Icon.done)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color.twBackground)
                }
            }
            .frame(width: TW.Size.check, height: TW.Size.check)
            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .animation(TW.Motion.quick, value: isDone)
        .sensoryFeedback(.success, trigger: isDone) { _, new in new }
        .accessibilityLabel(isDone ? "Erledigt" : "Nicht erledigt")
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}
