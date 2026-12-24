import SwiftUI
import SwiftData

/// Monatskalender der Habits. Mit einem Habit hakt ein Tipp den Tag direkt ab, mit mehreren öffnet er
/// die Habits des Tages. Blättern über die Pfeile oder seitliches Wischen.
struct HabitCalendar: View {
    let habits: [Habit]
    let log: HabitLog
    /// Gesetzt in der Detailansicht: Der Kalender gilt nur für diesen Habit.
    var single: Habit? = nil
    @Binding var month: Date
    @Environment(\.modelContext) private var context
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @State private var openDay: Date?

    private var isCurrentMonth: Bool { month >= HabitStats.monthStart(Day.today) }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            HStack {
                pageButton("Voriger Monat", systemImage: Icon.back, by: -1)
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.twSection).foregroundStyle(Color.twTextPrimary)
                    .frame(maxWidth: .infinity)
                pageButton("Nächster Monat", systemImage: "chevron.right", by: 1)
                    .disabled(isCurrentMonth)
                    .opacity(isCurrentMonth ? 0.3 : 1)
            }
            let days = HabitStats.grid(of: month)
            Grid(horizontalSpacing: TW.Space.dot, verticalSpacing: TW.Space.dot) {
                GridRow {
                    ForEach(days.prefix(7), id: \.self) { day in
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(0..<6, id: \.self) { week in
                    GridRow {
                        ForEach(days[week * 7..<week * 7 + 7], id: \.self) { day in cell(day) }
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: TW.Space.l).onEnded { value in
            guard abs(value.translation.width) > 50,
                  abs(value.translation.width) > 2 * abs(value.translation.height) else { return }
            turn(by: value.translation.width > 0 ? -1 : 1)
        })
    }

    private func turn(by value: Int) {
        guard value < 0 || !isCurrentMonth else { return }
        withAnimation(TW.Motion.quick) { month = HabitStats.month(value, from: month) }
    }

    private func pageButton(_ title: String, systemImage: String, by value: Int) -> some View {
        Button { turn(by: value) } label: {
            Image(systemName: systemImage)
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .contentShape(Circle())
        }
        .twPlainButtonStyle(in: Circle())
        .accessibilityLabel(title)
    }

    private func cell(_ day: Date) -> some View {
        let done = habits.filter { log.isDone($0, on: day) }
        let isFuture = day > Day.today
        let isToday = day == Day.today
        let inMonth = Calendar.current.isDate(day, equalTo: month, toGranularity: .month)
        let shape = RoundedRectangle.tw(TW.Radius.tile)
        return Button {
            if let single {
                HabitActions.toggle(single, on: day, context: context, timer: timer, toasts: toasts)
            } else {
                openDay = day
            }
        } label: {
            Text(day.formatted(.dateTime.day()))
                .font(.twPillTitle).monospacedDigit()
                .foregroundStyle(done.first?.onTint ?? (isFuture || !inMonth ? Color.twTextSecondary : Color.twTextPrimary))
                .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget)
                .background {
                    if !done.isEmpty {
                        HabitBands(colors: done.map(\.tint))
                    } else if !isFuture {
                        single?.tint.opacity(TW.Size.tileTint) ?? Color.twSurface2
                    }
                }
                .clipShape(shape)
                .overlay {
                    if isToday { shape.strokeBorder(single?.tint ?? .twAccentText, lineWidth: TW.Size.checkStroke) }
                }
                .contentShape(shape)
        }
        .twPlainButtonStyle(in: shape)
        .disabled(isFuture)
        .opacity(isFuture || !inMonth ? TW.Size.pastDayOpacity : 1)
        .sensoryFeedback(.selection, trigger: done.count)
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue(done.isEmpty ? "Nichts erledigt" : done.map(\.name).joined(separator: ", "))
        .popover(isPresented: Binding(get: { openDay == day }, set: { if !$0 { openDay = nil } })) {
            HabitDayList(habits: habits, day: day)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// Ein Farbstreifen je erledigtem Habit.
private struct HabitBands: View {
    let colors: [Color]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(colors.indices, id: \.self) { colors[$0] }
        }
    }
}

/// Habits eines Tages zum Nachtragen.
private struct HabitDayList: View {
    let habits: [Habit]
    let day: Date
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]

    var body: some View {
        let log = HabitLog(doneTasks)
        VStack(alignment: .leading, spacing: 0) {
            Text(TWFormat.dayTitle(day)).font(.twMeta).foregroundStyle(Color.twTextSecondary)
                .padding(.leading, TW.Space.s)
            ForEach(habits) { habit in
                HStack(spacing: TW.Space.xxs) {
                    HabitCheck(habit: habit, day: day, isDone: log.isDone(habit, on: day))
                    Text(habit.name).font(.twTask).lineLimit(1)
                }
            }
        }
        .padding(TW.Space.s)
        .padding(.trailing, TW.Space.s)
    }
}

/// Abhak-Kreis für einen Habit an einem Tag.
struct HabitCheck: View {
    let habit: Habit
    var day = Day.today
    let isDone: Bool
    @Environment(\.modelContext) private var context
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        CheckCircle(isDone: isDone, color: habit.tint) {
            HabitActions.toggle(habit, on: day, context: context, timer: timer, toasts: toasts)
        }
        .accessibilityLabel("\(habit.name), \(isDone ? "erledigt" : "nicht erledigt")")
    }
}

/// Kleiner Monat der Jahresübersicht; gezeichnet statt aus Views, weil ein Jahr 365 Kacheln hat.
struct HabitMiniMonth: View {
    let month: Date
    let habits: [Habit]
    let log: HabitLog

    var body: some View {
        let grid = HabitStats.grid(of: month)
        let marks = grid.map { day in habits.filter { log.isDone($0, on: day) }.map(\.tint) }
        Canvas { context, size in
            let gap = TW.Space.xxs / 2
            let side = (size.width - 6 * gap) / 7
            for (index, day) in grid.enumerated()
            where Calendar.current.isDate(day, equalTo: month, toGranularity: .month) {
                let rect = CGRect(x: CGFloat(index % 7) * (side + gap), y: CGFloat(index / 7) * (side + gap),
                                  width: side, height: side)
                let tile = RoundedRectangle.tw(side / 4).path(in: rect)
                context.fill(tile, with: .color(.twSurface2))
                context.drawLayer { layer in
                    layer.clip(to: tile)
                    let width = side / CGFloat(max(marks[index].count, 1))
                    for (band, color) in marks[index].enumerated() {
                        layer.fill(Path(CGRect(x: rect.minX + CGFloat(band) * width, y: rect.minY,
                                               width: width, height: side)), with: .color(color))
                    }
                }
                if day == Day.today { context.stroke(tile, with: .color(.twAccentText), lineWidth: 1.5) }
            }
        }
        .aspectRatio(7 / 6, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
