import SwiftUI

/// Auswertung eines Monats unter dem Habit-Kalender: Fortschritt (nur bei mehreren Habits),
/// Vergleich zum Vormonat und Wochentage.
struct HabitStatsCards: View {
    let habits: [Habit]
    let log: HabitLog
    let month: Date
    var single = false

    private struct Row: Identifiable {
        let habit: Habit
        let done: Int
        let possible: Int
        let previous: Int
        var id: ObjectIdentifier { ObjectIdentifier(habit) }
    }

    var body: some View {
        let days = HabitStats.elapsedDays(of: month)
        let before = HabitStats.comparisonDays(of: month)
        let rows = habits.map { habit in
            let stats = log.stats(habit)
            let count = stats.count(in: days)
            return Row(habit: habit, done: count.done, possible: count.possible, previous: stats.count(in: before).done)
        }
        VStack(alignment: .leading, spacing: TW.Space.s) {
            if !single {
                SectionHeader(title: "Fortschritt")
                progress(rows)
            }
            SectionHeader(title: "Vergleich zum Vormonat").padding(.top, single ? 0 : TW.Space.s)
            comparison(rows, before: before)
            SectionHeader(title: "Wochentage").padding(.top, TW.Space.s)
            weekdays(days)
        }
    }

    private func progress(_ rows: [Row]) -> some View {
        HStack(spacing: TW.Space.m) {
            HabitRings(values: rows.map { ($0.habit.tint, $0.possible > 0 ? Double($0.done) / Double($0.possible) : 0) })
            VStack(spacing: TW.Space.xs) {
                ForEach(rows) { row in
                    line(row.habit) {
                        Text("\(row.done)/\(row.possible)").foregroundStyle(Color.twTextSecondary)
                    }
                }
            }
        }
        .habitCard()
    }

    private func comparison(_ rows: [Row], before: [Date]) -> some View {
        let done = rows.reduce(0) { $0 + $1.done }
        let previous = rows.reduce(0) { $0 + $1.previous }
        let name = HabitStats.month(-1, from: month).formatted(.dateTime.month(.abbreviated))
        return VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xs) {
                Text("\(done) Häkchen").font(.twSection)
                difference(done - previous)
                Text("gegenüber 1.–\(before.count). \(name)").foregroundStyle(Color.twTextSecondary)
            }
            ForEach(rows) { row in
                line(row.habit) {
                    Text("\(row.done)").font(.twPillTitle)
                    difference(row.done - row.previous).frame(width: TW.Size.tapTarget, alignment: .trailing)
                }
            }
        }
        .font(.twMeta).monospacedDigit()
        .habitCard()
    }

    private func difference(_ value: Int) -> some View {
        Text(value == 0 ? "=" : "\(value > 0 ? "▲" : "▼") \(abs(value))")
            .foregroundStyle(value > 0 ? Color.twSuccess : Color.twTextSecondary)
            .accessibilityLabel(value == 0 ? "gleich viele" : "\(abs(value)) \(value > 0 ? "mehr" : "weniger")")
    }

    private func line<Trailing: View>(_ habit: Habit, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: TW.Space.xs) {
            Circle().fill(habit.tint).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
            Text(habit.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .font(.twMeta).monospacedDigit()
    }

    /// Quote je Wochentag über alle gezeigten Habits.
    private func weekdays(_ days: [Date]) -> some View {
        let stats = habits.map(log.stats)
        let week = Day.days(ofWeek: Day.weekStart())
        let shares = week.map { reference in
            let same = days.filter {
                Calendar.current.component(.weekday, from: $0) == Calendar.current.component(.weekday, from: reference)
            }
            let counts = stats.map { $0.count(in: same) }
            let possible = counts.reduce(0) { $0 + $1.possible }
            return possible > 0 ? Double(counts.reduce(0) { $0 + $1.done }) / Double(possible) : 0
        }
        let best = shares.max() ?? 0
        let least = shares.min() ?? 0
        let color = single ? habits.first?.tint ?? .twAccentText : .twAccentText
        func name(_ share: Double) -> String {
            shares.firstIndex(of: share).map { week[$0].formatted(.dateTime.weekday(.wide)) } ?? ""
        }
        return VStack(spacing: TW.Space.s) {
            HStack(spacing: TW.Space.xs) {
                ForEach(week.indices, id: \.self) { index in
                    let share = shares[index]
                    VStack(spacing: TW.Space.xxs) {
                        Text(TWFormat.percent(share)).foregroundStyle(Color.twTextSecondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Color.twSurface2
                            .overlay(alignment: .bottom) {
                                RoundedRectangle.tw(TW.Radius.xs)
                                    .fill(share == best ? color : Color.twTextSecondary.opacity(TW.Size.pastDayOpacity))
                                    .frame(height: TW.Size.habitBarHeight * share)
                            }
                            .frame(width: TW.Size.chipSmall, height: TW.Size.habitBarHeight)
                            .clipShape(RoundedRectangle.tw(TW.Radius.xs))
                        Text(week[index].formatted(.dateTime.weekday(.narrow)))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(week[index].formatted(.dateTime.weekday(.wide)))
                    .accessibilityValue(TWFormat.percent(share))
                }
            }
            if best > least {
                Text("Am stärksten: \(name(best)) · Am ruhigsten: \(name(least))")
                    .foregroundStyle(Color.twTextSecondary)
            }
        }
        .font(.twCaption).monospacedDigit()
        .habitCard()
    }
}

/// Konzentrische Fortschrittsringe, ein Ring je Habit.
private struct HabitRings: View {
    let values: [(color: Color, share: Double)]

    var body: some View {
        let step = min(TW.Space.s, TW.Size.habitRings / 2 / CGFloat(max(values.count, 1) + 1))
        ZStack {
            ForEach(values.indices, id: \.self) { index in
                let style = StrokeStyle(lineWidth: step * 0.7, lineCap: .round)
                ZStack {
                    Circle().stroke(values[index].color.opacity(TW.Size.questTintReduced), style: style)
                    Circle().trim(from: 0, to: values[index].share)
                        .stroke(values[index].color, style: style)
                        .rotationEffect(.degrees(-90))
                }
                .padding(step * (CGFloat(index) + 0.35))
            }
        }
        .frame(width: TW.Size.habitRings, height: TW.Size.habitRings)
        .accessibilityHidden(true)
    }
}

extension View {
    func habitCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(TW.Space.m)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
            .twCardLift(TW.Radius.m)
    }
}
