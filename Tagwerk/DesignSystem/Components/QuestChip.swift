import SwiftUI

/// Zeigt die Quest-Zugehörigkeit (5.1).
struct QuestChip: View {
    let name: String
    let color: QuestColor
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: TW.Space.dot) {
            Circle().fill(color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
            Text(name).font(.twChip).lineLimit(1)
                .foregroundStyle(Color.twTextPrimary)
        }
        .foregroundStyle(color.color)
        .padding(.leading, TW.Space.xs)
        .padding(.trailing, TW.Space.s)
        .frame(minHeight: TW.Size.chipSmall)
        .background {
            Capsule().fill(color.color.opacity(reduceTransparency ? TW.Size.questTintReduced : TW.Size.questTint))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vision: \(name)")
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
