import SwiftUI
import SwiftData

/// Habits im Rückblick: heute abhaken, Monatskalender zum Ausklappen, Knopf zur Habit-Übersicht.
struct HabitReviewCard: View {
    let isWide: Bool
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]
    @State private var showCalendar = false
    @State private var month = HabitStats.monthStart(Day.today)

    var body: some View {
        let log = HabitLog(doneTasks)
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                Text("Habits heute").font(.twSection).foregroundStyle(Color.twTextPrimary)
                Spacer()
                if !habits.isEmpty {
                    Text("\(habits.filter { log.isDone($0, on: Day.today) }.count) von \(habits.count)").font(.twMeta)
                }
            }
            .foregroundStyle(Color.twTextSecondary)
            if habits.isEmpty {
                Text("Noch keine Habits angelegt.").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            } else {
                let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: TW.Space.l))
                                    : AnyLayout(VStackLayout(spacing: TW.Space.xs))
                layout {
                    VStack(spacing: 0) {
                        ForEach(habits) { habit in
                            row(habit, log)
                            Divider()
                        }
                        disclosure
                    }
                    if showCalendar {
                        HabitCalendar(habits: habits, log: log, month: $month)
                            .transition(.opacity)
                    }
                }
            }
            NavigationLink(value: HabitRoute.overview) {
                Label("Alle Habits öffnen", systemImage: Icon.select).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .habitCard()
    }

    private func row(_ habit: Habit, _ log: HabitLog) -> some View {
        let streak = log.stats(habit).streak
        return HStack(spacing: 0) {
            HabitCheck(habit: habit, isDone: log.isDone(habit, on: Day.today))
            NavigationLink(value: HabitRoute.habit(habit)) {
                HStack(spacing: TW.Space.xs) {
                    Image(systemName: habit.symbol).foregroundStyle(habit.tint)
                        .frame(width: TW.Space.l)
                    Text(habit.name).font(.twTask).lineLimit(1).foregroundStyle(Color.twTextPrimary)
                    Spacer(minLength: TW.Space.xs)
                    Text("\(streak) \(streak == 1 ? "Tag" : "Tage")").monospacedDigit()
                    Image(systemName: "chevron.right")
                }
                .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                .frame(minHeight: TW.Size.tapTarget)
                .contentShape(Rectangle())
            }
            .twPlainButtonStyle()
        }
    }

    private var disclosure: some View {
        Button {
            withAnimation(TW.Motion.standard) { showCalendar.toggle() }
        } label: {
            HStack(spacing: TW.Space.xs) {
                Image(systemName: Icon.month).frame(width: TW.Size.tapTarget)
                Text("Kalender").font(.twTask)
                Spacer()
                Image(systemName: Icon.disclosure)
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .rotationEffect(.degrees(showCalendar ? 180 : 0))
            }
            .foregroundStyle(Color.twTextPrimary)
            .frame(minHeight: TW.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityValue(showCalendar ? "Ausgeklappt" : "Eingeklappt")
    }
}
