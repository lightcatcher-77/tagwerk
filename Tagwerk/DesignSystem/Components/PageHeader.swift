import SwiftUI

/// Seitenkopf wie bei Quest: große Überschrift links, kontextuelle Aktionen rechts.
/// iPhone (kompakte Breite): Aktionen in einer Zeile unter der Überschrift, bei Platzmangel untereinander.
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var sidebarSpacing: CGFloat? = TW.Space.s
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
                        .layoutPriority(-1)   // bekommt nur den Rest (siehe Quest-Name im Plan-Filter)
                    trailing
                }
            }
        }
        #if os(iOS)
        .padding(.leading, sizeClass == .regular ? sidebarSpacing.map { TW.Size.headerButton + $0 } ?? 0 : 0)
        .padding(.top, TW.Space.s)
        #else
        .padding(.top, sizeClass == .compact ? TW.Space.s : TW.Space.l)
        #endif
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
struct WeekSwitcher: View {
    @Binding var weekStart: Date
    @Environment(\.dynamicTypeSize) private var typeSize

    private var range: String {
        let end = Day.adding(6, to: weekStart)
        return "\(weekStart.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
    }

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            Button { weekStart = Day.adding(-7, to: weekStart) } label: { arrow("chevron.left") }
                .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                .accessibilityLabel("Vorige Woche")
            Text(range).font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7)
            Button { weekStart = Day.adding(7, to: weekStart) } label: { arrow("chevron.right") }
                .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                .accessibilityLabel("Nächste Woche")
            Button("Diese Woche") { weekStart = Day.weekStart() }
                .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                .disabled(weekStart == Day.weekStart())
        }
        .buttonStyle(.borderless)
    }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name)
            #if os(iOS)
            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
            .contentShape(Rectangle())
            #endif
    }
}
