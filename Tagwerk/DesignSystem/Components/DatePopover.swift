import SwiftUI

/// Datumsauswahl im Tagwerk-Stil (Vorbild: Quest): Datumsfeld, Monatsraster Mo–So,
/// gewählter Tag als abgerundetes Rechteck, Nachbarmonat grau, „Heute“ unten rechts.
/// Der einzige Ort für Datumsauswahl in der App; Aufrufer nutzen `TWDateField` oder
/// zeigen `TWDatePopover` selbst in einem `.popover`.
struct TWDatePopover: View {
    @Binding var selection: Date
    var range: ClosedRange<Date>? = nil
    var onPick: () -> Void = {}
    var onSomeday: (() -> Void)? = nil
    var isSomeday = false
    @State private var month: Date
    private let cal = Calendar.current

    init(selection: Binding<Date>, range: ClosedRange<Date>? = nil, onSomeday: (() -> Void)? = nil, isSomeday: Bool = false, onPick: @escaping () -> Void = {}) {
        _selection = selection
        self.range = range
        self.onPick = onPick
        self.onSomeday = onSomeday
        self.isSomeday = isSomeday
        let start = Calendar.current.dateInterval(of: .month, for: selection.wrappedValue)?.start
        _month = State(initialValue: start ?? selection.wrappedValue)
    }

    var body: some View {
        VStack(spacing: TW.Space.s) {
            HStack {
                Text(isSomeday ? "Kein Datum" : selection.formatted(.dateTime.day().month(.abbreviated).year()))
                    .font(.twBody)
                    .foregroundStyle(Color.twTextPrimary)
                Spacer()
                Image(systemName: Icon.week)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .padding(.horizontal, TW.Space.s)
            .frame(height: TW.Size.inputHeight)
            .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
            .accessibilityElement(children: .combine)

            HStack {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.twSection)
                Spacer()
                Button("Voriger Monat", systemImage: Icon.back) { shiftMonth(-1) }
                Button("Nächster Monat", systemImage: "chevron.right") { shiftMonth(1) }
            }
            .labelStyle(.iconOnly)
            .twPlainButtonStyle(outset: TW.Space.xxs)
            .foregroundStyle(Color.twTextSecondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(weekdays, id: \.self) { symbol in
                    Text(symbol)
                        .font(.twCaption)
                        .foregroundStyle(Color.twTextSecondary)
                }
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }

            HStack {
                if let onSomeday {
                    Button("Kein Datum", action: onSomeday)
                        .font(.twMeta)
                        .twPlainButtonStyle(outset: TW.Space.xxs)
                        .foregroundStyle(Color.twAccentText)
                }
                Spacer()
                Button("Heute") { pick(Day.today) }
                    .font(.twMeta)
                    .twPlainButtonStyle(outset: TW.Space.xxs)
                    .foregroundStyle(Color.twAccentText)
                    .disabled(!isAllowed(Day.today))
            }
        }
        .padding(TW.Space.m)
        #if os(macOS)
        .frame(width: 300)
        #else
        // Am iPhone bekommt das Fenster neben der Kapsel weniger Platz: mitschrumpfen statt abschneiden.
        .frame(idealWidth: 300, maxWidth: 300)
        #endif
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = !isSomeday && cal.isDate(day, inSameDayAs: selection)
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let isToday = cal.isDateInToday(day)
        return Button { pick(day) } label: {
            Text(day.formatted(.dateTime.day()))
                .font(.twBody)
                .fontWeight(isToday || isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Color.twBackground
                                 : isToday ? Color.twAccentText
                                 : inMonth ? Color.twTextPrimary : Color.twTextSecondary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background { if isSelected { RoundedRectangle.tw(TW.Radius.s).fill(Color.twTextPrimary) } }
                .contentShape(.rect)
        }
        .twPlainButtonStyle()
        .disabled(!isAllowed(day))
        .opacity(isAllowed(day) ? 1 : 0.7)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var weekdays: [String] {
        let symbols = cal.shortWeekdaySymbols.map { String($0.prefix(2)) }
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Alle Tage der angezeigten Wochen, damit Nachbarmonate das Raster füllen.
    private var days: [Date] {
        guard let interval = cal.dateInterval(of: .month, for: month),
              let first = cal.dateInterval(of: .weekOfYear, for: interval.start)?.start,
              let end = cal.dateInterval(of: .weekOfYear, for: interval.end.addingTimeInterval(-1))?.end
        else { return [] }
        let count = cal.dateComponents([.day], from: first, to: end).day ?? 35
        return (0..<count).map { Day.adding($0, to: first) }
    }

    private func isAllowed(_ day: Date) -> Bool {
        guard let range else { return true }
        return day >= cal.startOfDay(for: range.lowerBound) && day <= range.upperBound
    }

    private func shiftMonth(_ delta: Int) {
        month = cal.date(byAdding: .month, value: delta, to: month) ?? month
    }

    private func pick(_ day: Date) {
        selection = day
        onPick()
    }
}

/// Zeile für Formulare: Beschriftung links, Datum als Knopf rechts, Tippen öffnet `TWDatePopover`.
struct TWDateField: View {
    let title: String
    @Binding var date: Date
    var range: ClosedRange<Date>? = nil
    @State private var open = false

    var body: some View {
        LabeledContent(title) {
            Button { open = true } label: {
                Label(date.formatted(.dateTime.day().month(.abbreviated).year()), systemImage: Icon.week)
            }
            .font(.twMeta)
            .buttonStyle(.glass)
            .popover(isPresented: $open) {
                TWDatePopover(selection: $date, range: range, onPick: { open = false })
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}
