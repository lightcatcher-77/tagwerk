import SwiftUI

/// Seitenkopf wie bei Quest: große Überschrift links, kontextuelle Aktionen rechts.
/// iPhone (kompakte Breite): Aktionen in einer Zeile unter der Überschrift, bei Platzmangel untereinander.
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if sizeClass == .compact {
                VStack(alignment: .leading, spacing: TW.Space.s) {
                    titleBlock
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: TW.Space.s) { trailing }
                        VStack(alignment: .leading, spacing: TW.Space.xs) { trailing }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: TW.Space.m) {
                    titleBlock
                    Spacer(minLength: TW.Space.s)
                    trailing
                }
            }
        }
        .padding(.top, sizeClass == .compact ? TW.Space.s : TW.Space.l)
        .padding(.bottom, TW.Space.m)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(title).font(.twLargeTitle).lineLimit(1).minimumScaleFactor(0.7)
            if let subtitle {
                Text(subtitle).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
        }
    }
}

/// Runder Glas-Knopf nur mit Symbol für Seitenköpfe auf dem iPhone (Einstellungen, Fokus, Logbuch …).
struct HeaderIconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(title)
    }
}

/// Wochennavigation wie bei Quest: ‹ Zeitraum › und „Diese Woche“.
/// `compact` (iPhone): ohne Knopf „Diese Woche“; Tippen auf den Zeitraum springt zur aktuellen Woche.
struct WeekSwitcher: View {
    @Binding var weekStart: Date
    var compact = false

    private var range: String {
        let end = Day.adding(6, to: weekStart)
        return "\(weekStart.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
    }

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            Button { weekStart = Day.adding(-7, to: weekStart) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Vorige Woche")
            if compact {
                Button { weekStart = Day.weekStart() } label: {
                    Text(range).font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                }
                .accessibilityHint("Springt zur aktuellen Woche")
            } else {
                Text(range).font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
            Button { weekStart = Day.adding(7, to: weekStart) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Nächste Woche")
            if !compact {
                Button("Diese Woche") { weekStart = Day.weekStart() }
                    .disabled(weekStart == Day.weekStart())
            }
        }
        .buttonStyle(.borderless)
    }
}
