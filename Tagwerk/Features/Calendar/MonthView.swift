import SwiftUI
import SwiftData

/// Monatsansicht im Kalender: je Tag die erfasste Zeit, oben die Summe des Monats.
/// Tippen auf einen Tag öffnet ihn im Tages- bzw. Wochenraster.
struct MonthView: View {
    let entries: [TimeEntry]
    @Query(filter: #Predicate<TaskItem> { $0.day != nil }) private var plannedTasks: [TaskItem]
    let selectedDay: Date
    let onSelect: (Date) -> Void
    @State private var month: Date

    init(entries: [TimeEntry], selectedDay: Date, onSelect: @escaping (Date) -> Void) {
        self.entries = entries
        self.selectedDay = selectedDay
        self.onSelect = onSelect
        _month = State(initialValue: Self.monthStart(selectedDay))
    }

    private static func monthStart(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .month, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    private func shifted(by value: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: value, to: month) ?? month
    }

    /// Erfasste Zeit je Tagesanfang.
    private var totals: [Date: TimeInterval] {
        entries.reduce(into: [:]) { $0[Calendar.current.startOfDay(for: $1.start), default: 0] += TWFormat.span(from: $1.start, to: $1.end) }
    }

    /// Tage mit mindestens einer geplanten Aufgabe (Tagesanfang).
    private var plannedDays: Set<Date> {
        Set(plannedTasks.compactMap { $0.day.map(Calendar.current.startOfDay(for:)) })
    }

    /// Tage des Monats, vorne mit Lücken bis zum ersten Wochentag aufgefüllt.
    private var cells: [Date?] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + (0..<count).map { Day.adding($0, to: month) }
    }

    private var weekdaySymbols: [String] {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: TW.Space.xs), count: 7)

    var body: some View {
        let totals = totals
        let plannedDays = plannedDays
        let monthTotal = cells.compactMap { $0 }.reduce(0) { $0 + (totals[$1] ?? 0) }
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.m) {
                HStack(alignment: .firstTextBaseline, spacing: TW.Space.xs) {
                    VStack(alignment: .leading, spacing: TW.Space.xxs) {
                        Text(month.formatted(.dateTime.month(.wide).year())).font(.twSection)
                        Text("\(TWFormat.duration(monthTotal)) erfasst")
                            .font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                    }
                    Spacer(minLength: TW.Space.s)
                    Button { month = shifted(by: -1) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Voriger Monat")
                    Button("Heute") { month = Self.monthStart(.now) }
                        .disabled(month == Self.monthStart(.now))
                    Button { month = shifted(by: 1) } label: { Image(systemName: "chevron.right") }
                        .accessibilityLabel("Nächster Monat")
                }
                .buttonStyle(.borderless)

                LazyVGrid(columns: columns, spacing: TW.Space.xs) {
                    ForEach(weekdaySymbols.indices, id: \.self) { index in
                        Text(weekdaySymbols[index])
                            .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    }
                    ForEach(cells.indices, id: \.self) { index in
                        if let day = cells[index] {
                            dayCell(day, total: totals[day] ?? 0, planned: plannedDays.contains(day))
                        } else {
                            Color.clear.frame(height: 1)
                        }
                    }
                }
            }
            .padding(TW.Space.m)
        }
    }

    private func dayCell(_ day: Date, total: TimeInterval, planned: Bool) -> some View {
        let isToday = Calendar.current.isDateInToday(day)
        let isSelected = day == selectedDay
        return Button { onSelect(day) } label: {
            VStack(spacing: TW.Space.xxs) {
                Text(day.formatted(.dateTime.day()))
                    .font(.twMeta.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(isToday ? Color.twAccent : Color.twTextPrimary)
                Text(total > 0 ? TWFormat.duration(total) : " ")
                    .font(.twCaption).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(Color.twTextSecondary)
                Circle().fill(planned ? Color.twAccent : Color.clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TW.Space.s)
            .background(total > 0 ? Color.twAccent.opacity(TW.Size.accentTint) : Color.clear,
                        in: RoundedRectangle.tw(TW.Radius.s))
            .overlay {
                if isSelected { RoundedRectangle.tw(TW.Radius.s).stroke(Color.twAccent, lineWidth: 1.5) }
            }
            .contentShape(RoundedRectangle.tw(TW.Radius.s))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue((total > 0 ? TWFormat.duration(total) : "Keine Zeit erfasst") + (planned ? ", Aufgaben geplant" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
