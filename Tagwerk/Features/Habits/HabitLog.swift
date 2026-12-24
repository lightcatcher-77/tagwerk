import SwiftUI
import SwiftData

/// Unterseiten des Rückblicks.
enum HabitRoute: Hashable {
    case overview
    case habit(Habit)
    case month(Date)
}

/// Quest-Filter der Habit-Ansichten.
enum HabitFilter: Hashable {
    case all, noQuest, quest(PersistentIdentifier)

    func shows(_ habit: Habit) -> Bool {
        switch self {
        case .all: true
        case .noQuest: habit.quest == nil
        case .quest(let id): habit.quest?.persistentModelID == id
        }
    }
}

extension Habit {
    var tint: Color { quest?.color.color ?? .twTextSecondary }
    var onTint: Color { quest?.color.onColor ?? .twBackground }
}

extension TaskItem {
    /// Tag, für den eine erledigte Tagesinstanz zählt: der geplante Tag, bei vorgezogenen der Tag des Erledigens.
    var habitDay: Date? {
        guard let doneAt else { return day }
        let doneDay = Day.label(for: doneAt)
        return day.map { min(Calendar.current.startOfDay(for: $0), doneDay) } ?? doneDay
    }
}

/// Erledigte Tage je Habit, einmal je Ansicht aus den erledigten Aufgaben gelesen.
struct HabitLog {
    private var days: [PersistentIdentifier: Set<Date>] = [:]

    init(_ doneTasks: [TaskItem]) {
        for task in doneTasks {
            guard let habit = task.habit, let day = task.habitDay else { continue }
            days[habit.persistentModelID, default: []].insert(day)
        }
    }

    func isDone(_ habit: Habit, on day: Date) -> Bool { days[habit.persistentModelID]?.contains(day) == true }

    func stats(_ habit: Habit) -> HabitStats {
        HabitStats(days: days[habit.persistentModelID] ?? [], created: Day.label(for: habit.createdAt))
    }
}

@MainActor
enum HabitActions {
    /// Häkchen für einen Tag setzen oder entfernen. Es steckt in der Tagesaufgabe des Habits: Eine vorhandene wird
    /// abgehakt, sonst entsteht eine erledigte. Nachgetragene Tage zählen auch im Rückblick an ihrem Tag.
    static func toggle(_ habit: Habit, on day: Date, context: ModelContext, timer: TimerStore, toasts: ToastCenter) {
        let instances = habit.instances ?? []
        let done = instances.filter { $0.isDone && $0.habitDay == day }
        if !done.isEmpty {
            for task in done {
                if isTrackerOnly(task) {
                    context.delete(task)
                } else {
                    task.isDone = false
                    task.doneAt = nil
                }
            }
            return
        }
        let stamp = day == Day.today ? Date.now : Day.start(of: day).addingTimeInterval(12 * 3600)
        if let open = instances.first(where: { task in
            !task.isDone && task.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
        }) {
            TaskActions.toggleDone(open, timer: timer, toasts: toasts)
            open.doneAt = stamp
        } else {
            let task = TaskItem(title: habit.name, day: day, quest: habit.quest, deliverable: habit.deliverable)
            context.insert(task)
            task.habit = habit
            task.isDone = true
            task.doneAt = stamp
            task.createdAt = stamp
        }
    }

    /// Nur durch ein Häkchen entstanden (angelegt und erledigt im selben Moment) und seitdem unverändert.
    /// Solche Aufgaben verschwinden mit dem Häkchen, sonst stünden sie als offen bzw. überfällig in „Heute“.
    private static func isTrackerOnly(_ task: TaskItem) -> Bool {
        guard let doneAt = task.doneAt, abs(task.createdAt.timeIntervalSince(doneAt)) < 1 else { return false }
        return (task.entries ?? []).isEmpty && (task.timeboxes ?? []).isEmpty && task.notes.isEmpty
    }
}
