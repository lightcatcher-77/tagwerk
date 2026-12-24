import SwiftUI

/// Zeigt die Quest-Zugehörigkeit (5.1).
struct QuestChip: View {
    enum Size { case small, large }
    let name: String
    let color: QuestColor
    var size: Size = .small
    var onGlass = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: TW.Space.dot) {
            Circle().fill(color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
            Text(name).font(size == .small ? .twChip : .twFocusMeta).lineLimit(1)
                .foregroundStyle(Color.twTextPrimary)
        }
        .foregroundStyle(color.color)
        .padding(.leading, size == .small ? TW.Space.xs : TW.Space.s)
        .padding(.trailing, size == .small ? TW.Space.s : TW.Space.m)
        .frame(minHeight: size == .small ? TW.Size.chipSmall : TW.Size.chipLarge)
        .background {
            if !onGlass {
                Capsule().fill(color.color.opacity(reduceTransparency ? TW.Size.questTintReduced : TW.Size.questTint))
            }
        }
        .modifier(OptionalGlass(enabled: onGlass))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quest: \(name)")
    }
}

private struct OptionalGlass: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.twGlass() } else { content }
    }
}

#Preview("Chips") {
    VStack(spacing: TW.Space.s) {
        ForEach(QuestColor.allCases) { c in
            QuestChip(name: c.displayName, color: c)
        }
    }
    .padding()
    .background(Color.twBackground)
}
