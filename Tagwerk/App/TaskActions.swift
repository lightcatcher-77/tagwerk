import SwiftUI
import SwiftData

/// Aktionen auf einer Aufgabe, gemeinsam für Wischen, Kontextmenü, Tastenkürzel und Fokus.
/// Wie bei Quest: sofort ausführen, Rückgängig per Toast statt Rückfrage.
@MainActor
enum TaskActions {
    static func toggleDone(_ task: TaskItem, timer: TimerStore, toasts: ToastCenter, next: TaskItem? = nil) {
        if task.isDone {
            task.isDone = false
            task.doneAt = nil
            return
        }
        timer.finish(task, next: next)
        withAnimation(TW.Motion.quick) {
            task.isDone = true
            task.doneAt = .now
        }
        toasts.show("„\(task.title)“ erledigt") {
            task.isDone = false
            task.doneAt = nil
        }
    }

    /// Verschiebt auf einen Tag oder nach „Irgendwann“ (nil).
    static func move(_ task: TaskItem, to day: Date?, toasts: ToastCenter) {
        let previous = task.day
        let previousIndex = task.sortIndex
        task.day = day.map { Calendar.current.startOfDay(for: $0) }
        task.sortIndex = Int(Date.now.timeIntervalSince1970)
        toasts.show(label(for: day)) {
            task.day = previous
            task.sortIndex = previousIndex
        }
    }

    static func delete(_ task: TaskItem, context: ModelContext, timer: TimerStore, toasts: ToastCenter) {
        if timer.isCurrent(task) { timer.clear() }
        let title = task.title
        context.delete(task)
        toasts.show("„\(title)“ gelöscht")
    }

    private static func label(for day: Date?) -> String {
        guard let day else { return "Nach „Irgendwann“ verschoben" }
        if Calendar.current.isDateInToday(day) { return "Auf heute verschoben" }
        if Calendar.current.isDateInTomorrow(day) { return "Auf morgen verschoben" }
        return "Auf \(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) verschoben"
    }
}
