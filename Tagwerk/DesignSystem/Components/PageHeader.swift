import SwiftUI

/// Seitenkopf wie bei Quest: große Überschrift links, kontextuelle Aktionen rechts.
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: TW.Space.m) {
            VStack(alignment: .leading, spacing: TW.Space.xxs) {
                Text(title).font(.twLargeTitle).lineLimit(1).minimumScaleFactor(0.7)
                if let subtitle {
                    Text(subtitle).font(.twMeta).foregroundStyle(Color.twTextSecondary)
                }
            }
            Spacer(minLength: TW.Space.s)
            trailing
        }
        .padding(.top, TW.Space.l)
        .padding(.bottom, TW.Space.m)
    }
}

/// Wochennavigation wie bei Quest: ‹ Zeitraum › und „Diese Woche“.
struct WeekSwitcher: View {
    @Binding var weekStart: Date

    private var range: String {
        let end = Day.adding(6, to: weekStart)
        return "\(weekStart.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
    }

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            Button { weekStart = Day.adding(-7, to: weekStart) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Vorige Woche")
            Text(range).font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            Button { weekStart = Day.adding(7, to: weekStart) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Nächste Woche")
            Button("Diese Woche") { weekStart = Day.weekStart() }
                .disabled(weekStart == Day.weekStart())
        }
        .buttonStyle(.borderless)
    }
}
