import SwiftUI
import SwiftData

/// Aktionen auf einer Aufgabe, gemeinsam für Wischen, Kontextmenü, Tastenkürzel und Fokus.
/// Wie bei Quest: sofort ausführen, Rückgängig per Toast statt Rückfrage.
@MainActor
enum TaskActions {
    static func toggleDone(_ task: TaskItem, timer: TimerStore, toasts: ToastCenter, next: TaskItem? = nil,
                           preserveFuturePlan: Bool = false) {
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
        // Zukünftige Plan-Blöcke einer erledigten Aufgabe entfallen.
        let future = preserveFuturePlan ? [] : (task.timeboxes ?? []).filter { $0.end > .now }
        let removed = future.map { (start: $0.start, end: $0.end, quest: $0.quest) }
        let context = task.modelContext
        future.forEach { context?.delete($0) }
        let note = removed.isEmpty ? "" : " · \(removed.count) geplanter Block entfernt"
        toasts.show("„\(task.title)“ erledigt\(note)") {
            task.isDone = false
            task.doneAt = nil
            for r in removed {
                let plan = Timebox(start: r.start, end: r.end, quest: r.quest)
                context?.insert(plan)
                plan.task = task
            }
        }
    }

    /// Startet den Timer; eine überfällige Aufgabe rutscht dabei auf heute.
    static func startTimer(_ task: TaskItem, timer: TimerStore, toasts: ToastCenter) {
        if let day = task.day, day < Day.today { move(task, to: Day.today, toasts: toasts) }
        timer.start(task)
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

    /// Legt Aufgaben an Position `index` eines Tages ab (Ziehen im Plan) und nummeriert den Tag neu.
    /// `dayTasks` ist die Liste des Tages, wie sie angezeigt wird. Start und Plan sortieren beide
    /// nach `sortIndex`, die Reihenfolge stimmt deshalb in beiden Ansichten überein.
    static func place(_ moved: [TaskItem], on day: Date?, in dayTasks: [TaskItem], at index: Int) {
        var items = dayTasks.filter { !moved.contains($0) }
        let shift = dayTasks.prefix(index).filter { moved.contains($0) }.count
        items.insert(contentsOf: moved, at: min(max(index - shift, 0), items.count))
        for task in moved { task.day = day.map { Calendar.current.startOfDay(for: $0) } }
        for (position, task) in items.enumerated() { task.sortIndex = position }
    }

    static func delete(_ task: TaskItem, context: ModelContext, timer: TimerStore, toasts: ToastCenter) {
        deleteAll([task], context: context, timer: timer, toasts: toasts)
    }

    /// Mehrere Aufgaben auf einen Tag oder nach „Irgendwann“ (nil), mit einem gemeinsamen Undo.
    static func moveAll(_ tasks: [TaskItem], to day: Date?, toasts: ToastCenter) {
        let previous = tasks.map { ($0, $0.day, $0.sortIndex) }
        let start = Int(Date.now.timeIntervalSince1970)
        for (offset, task) in tasks.enumerated() {
            task.day = day.map { Calendar.current.startOfDay(for: $0) }
            task.sortIndex = start + offset
        }
        toasts.show("\(tasks.count) Aufgaben \(destination(for: day)) verschoben") {
            for (task, day, index) in previous where !task.isDeleted {
                task.day = day
                task.sortIndex = index
            }
        }
    }

    /// Löscht mehrere Aufgaben; „Widerrufen“ legt sie samt Zeiteinträgen wieder an.
    static func deleteAll(_ tasks: [TaskItem], context: ModelContext, timer: TimerStore, toasts: ToastCenter) {
        struct Snapshot {
            let uid: UUID, title: String, day: Date?, sortIndex: Int, estimatedMinutes: Int
            let isDone: Bool, doneAt: Date?, notes: String, notesFormat: Data?, createdAt: Date
            let quest: Quest?, deliverable: Deliverable?, habit: Habit?
            let entries: [(start: Date, end: Date, isPomodoro: Bool)]
            let plans: [(start: Date, end: Date, quest: Quest?)]
        }
        if tasks.contains(where: { timer.isCurrent($0) }) { timer.clear() }
        let snapshots = tasks.map { t in
            Snapshot(uid: t.uid, title: t.title, day: t.day, sortIndex: t.sortIndex,
                     estimatedMinutes: t.estimatedMinutes, isDone: t.isDone, doneAt: t.doneAt,
                     notes: t.notes, notesFormat: t.notesFormat, createdAt: t.createdAt,
                     quest: t.quest, deliverable: t.deliverable, habit: t.habit,
                     entries: (t.entries ?? []).filter { !$0.isTimerPending }.map { ($0.start, $0.end, $0.isPomodoro) },
                     plans: (t.timeboxes ?? []).map { ($0.start, $0.end, $0.quest) })
        }
        for task in tasks {
            context.delete(task)
        }
        let message = snapshots.count == 1 ? "„\(snapshots[0].title)“ gelöscht" : "\(snapshots.count) Aufgaben gelöscht"
        toasts.show(message) {
            for s in snapshots {
                let task = TaskItem(title: s.title, day: s.day, estimatedMinutes: s.estimatedMinutes)
                context.insert(task)
                task.uid = s.uid
                task.sortIndex = s.sortIndex
                task.isDone = s.isDone
                task.doneAt = s.doneAt
                task.notes = s.notes
                task.notesFormat = s.notesFormat
                task.createdAt = s.createdAt
                task.quest = s.quest
                task.deliverable = s.deliverable
                task.habit = s.habit
                for e in s.entries {
                    let entry = TimeEntry(start: e.start, end: e.end, isPomodoro: e.isPomodoro)
                    context.insert(entry)
                    entry.task = task
                }
                for plan in s.plans {
                    context.insert(Timebox(start: plan.start, end: plan.end, quest: plan.quest, task: task))
                }
            }
        }
    }

    static func deleteEntry(_ entry: TimeEntry, context: ModelContext, toasts: ToastCenter) {
        let (start, end, isPomodoro, task) = (entry.start, entry.end, entry.isPomodoro, entry.task)
        context.delete(entry)
        toasts.show("Zeiteintrag entfernt") {
            let restored = TimeEntry(start: start, end: end, isPomodoro: isPomodoro)
            context.insert(restored)
            restored.task = task
        }
    }

    static func deleteTimebox(_ box: Timebox, context: ModelContext, toasts: ToastCenter) {
        let (start, end, quest, task) = (box.start, box.end, box.quest, box.task)
        context.delete(box)
        toasts.show("Timebox entfernt") {
            context.insert(Timebox(start: start, end: end, quest: quest, task: task))
        }
    }

    private static func destination(for day: Date?) -> String {
        guard let day else { return "nach „Irgendwann“" }
        if Calendar.current.isDateInToday(day) { return "auf heute" }
        if Calendar.current.isDateInTomorrow(day) { return "auf morgen" }
        return "auf \(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))"
    }

    private static func label(for day: Date?) -> String {
        guard let day else { return "Nach „Irgendwann“ verschoben" }
        if Calendar.current.isDateInToday(day) { return "Auf heute verschoben" }
        if Calendar.current.isDateInTomorrow(day) { return "Auf morgen verschoben" }
        return "Auf \(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) verschoben"
    }
}
