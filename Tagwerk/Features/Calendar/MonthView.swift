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
        entries.reduce(into: [:]) { $0[Day.label(for: $1.start), default: 0] += TWFormat.span(from: $1.start, to: $1.end) }
    }

    /// Tage mit mindestens einer geplanten Aufgabe (Tagesanfang).
    private var plannedDays: Set<Date> {
        Set(plannedTasks.filter { SystemFocusFilter.shared.shows($0.quest) }.compactMap { $0.day.map(Calendar.current.startOfDay(for:)) })
    }

    /// Tage des Monats, vorne mit Lücken bis zum ersten Wochentag aufgefüllt.
    private var cells: [Date?] {
        let calendar = Calendar.current
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + (0..<count).map { Day.adding($0, to: month) }
    }

    private var weeks: [[Date?]] {
        var days = cells
        while days.count % 7 != 0 { days.append(nil) }
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<($0 + 7)]) }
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
                        Text("\(Self.spoken(monthTotal)) erfasst")
                            .font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                    }
                    Spacer(minLength: TW.Space.s)
                    // Navigation in einer Glas-Kapsel.
                    HStack(spacing: TW.Space.s) {
                        Button { month = shifted(by: -1) } label: { Image(systemName: "chevron.left") }
                            .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                            .accessibilityLabel("Voriger Monat")
                        Button("Heute") { month = Self.monthStart(.now) }
                            .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                            .disabled(month == Self.monthStart(.now))
                        Button { month = shifted(by: 1) } label: { Image(systemName: "chevron.right") }
                            .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                            .accessibilityLabel("Nächster Monat")
                    }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, TW.Space.m).padding(.vertical, TW.Space.xs)
                    .twGlass()
                }

                HStack(spacing: TW.Space.xs) {
                    Text("KW").frame(width: 24)
                        .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    LazyVGrid(columns: columns, spacing: TW.Space.xs) {
                        ForEach(weekdaySymbols.indices, id: \.self) { index in
                            Text(weekdaySymbols[index]).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                        }
                    }
                }
                VStack(spacing: TW.Space.xs) {
                    ForEach(weeks.indices, id: \.self) { index in
                        let week = weeks[index]
                        HStack(alignment: .top, spacing: TW.Space.xs) {
                            Text(week.compactMap { $0 }.first.map { String(Calendar.current.component(.weekOfYear, from: $0)) } ?? "")
                                .font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                                .frame(width: 24, height: 56)
                            LazyVGrid(columns: columns, spacing: TW.Space.xs) {
                                ForEach(week.indices, id: \.self) { dayIndex in
                                    if let day = week[dayIndex] {
                                        dayCell(day, total: totals[day] ?? 0, planned: plannedDays.contains(day))
                                    } else {
                                        Color.clear.frame(height: 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(TW.Space.m)
        }
    }

    /// „2 h 36 min“
    private static func spoken(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    private func dayCell(_ day: Date, total: TimeInterval, planned: Bool) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: Day.today)
        let isSelected = day == selectedDay
        return Button { onSelect(day) } label: {
            VStack(spacing: TW.Space.xxs) {
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(isToday ? Color.twAccentText : Color.twTextPrimary)
                Text(total > 0 ? TWFormat.duration(total) : " ")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(Color.twTextSecondary)
                Circle().fill(planned ? Color.twAccent : Color.clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(total > 0 ? Color.twAccent.opacity(0.14) : Color.clear,
                        in: RoundedRectangle.tw(TW.Radius.s))
            .overlay {
                if isSelected { RoundedRectangle.tw(TW.Radius.s).stroke(Color.twAccent, lineWidth: 2) }
            }
            .contentShape(RoundedRectangle.tw(TW.Radius.s))
        }
        .twPlainButtonStyle()
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue((total > 0 ? TWFormat.duration(total) : "Keine Zeit erfasst") + (planned ? ", Aufgaben geplant" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
