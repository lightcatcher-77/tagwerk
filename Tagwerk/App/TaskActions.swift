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
        withAnimation(TW.Motion.quick) {
            task.isDone = true
            task.doneAt = .now
        }
        // Zukünftige Plan-Blöcke einer erledigten Aufgabe entfallen.
        let future = preserveFuturePlan ? [] : (task.timeboxes ?? []).filter { $0.end > .now }
        let removed = future.map { (start: $0.start, end: $0.end, quest: $0.quest) }
        let context = task.modelContext
        future.forEach { context?.delete($0) }
        // Der Timer speichert den Stopp zusammen mit dem Erledigt-Status und den Planänderungen.
        timer.finish(task, next: next)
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

    /// Hakt ein Deliverable ab oder öffnet es wieder; seine Aufgaben bleiben, wie sie sind.
    static func toggleDone(_ deliverable: Deliverable, toasts: ToastCenter) {
        if deliverable.completedAt != nil {
            deliverable.completedAt = nil
            return
        }
        withAnimation(TW.Motion.quick) { deliverable.completedAt = .now }
        toasts.show("„\(deliverable.name)“ erledigt") { deliverable.completedAt = nil }
    }

    /// Startet den Timer; eine überfällige Aufgabe rutscht dabei auf heute.
    static func startTimer(_ task: TaskItem, timer: TimerStore, toasts: ToastCenter) {
        if let day = task.day, day < Day.today { move(task, to: Day.today, toasts: toasts) }
        timer.start(task)
    }

    /// Verschiebt auf einen Tag oder nach „Kein Datum“ (nil).
    static func move(_ task: TaskItem, to day: Date?, toasts: ToastCenter) {
        let previous = task.day
        let previousIndex = task.sortIndex
        task.day = day.map { Calendar.current.startOfDay(for: $0) }
        task.sortIndex = Int(Date.now.timeIntervalSince1970)
        PastCapture.shared.request([task])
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
        PastCapture.shared.request(moved)
    }

    static func delete(_ task: TaskItem, context: ModelContext, timer: TimerStore, toasts: ToastCenter) {
        deleteAll([task], context: context, timer: timer, toasts: toasts)
    }

    /// Mehrere Aufgaben auf einen Tag oder nach „Kein Datum“ (nil), mit einem gemeinsamen Undo.
    static func moveAll(_ tasks: [TaskItem], to day: Date?, toasts: ToastCenter) {
        let previous = tasks.map { ($0, $0.day, $0.sortIndex) }
        let start = Int(Date.now.timeIntervalSince1970)
        for (offset, task) in tasks.enumerated() {
            task.day = day.map { Calendar.current.startOfDay(for: $0) }
            task.sortIndex = start + offset
        }
        PastCapture.shared.request(tasks)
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
        guard let day else { return "nach „Kein Datum“" }
        if Calendar.current.isDate(day, inSameDayAs: Day.today) { return "auf heute" }
        if Calendar.current.isDate(day, inSameDayAs: Day.adding(1)) { return "auf morgen" }
        return "auf \(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))"
    }

    private static func label(for day: Date?) -> String {
        guard let day else { return "Nach „Kein Datum“ verschoben" }
        if Calendar.current.isDate(day, inSameDayAs: Day.today) { return "Auf heute verschoben" }
        if Calendar.current.isDate(day, inSameDayAs: Day.adding(1)) { return "Auf morgen verschoben" }
        return "Auf \(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) verschoben"
    }
}


/// Aufgaben, die auf einen vergangenen Tag gelegt wurden, zählen als Erfassung: Es öffnet sich „Arbeit erfassen“,
/// vorbelegt mit dem Plan-Block des Tages, sonst mit der geschätzten Dauer (30 Minuten ohne Schätzung) ab 9 Uhr.
/// Hat die Aufgabe an dem Tag schon erfasste Zeit, passiert nichts (keine doppelten Einträge).
@MainActor @Observable
final class PastCapture {
    static let shared = PastCapture()
    private var queue: [TaskItem] = []

    /// Erste Aufgabe, die noch auf einem vergangenen Tag liegt und dort keine erfasste Zeit hat.
    var current: TaskItem? { queue.first { Self.needsEntry($0) } }

    func request(_ tasks: [TaskItem]) {
        for task in tasks where Self.needsEntry(task) && !queue.contains(task) { queue.append(task) }
    }

    func finish(_ task: TaskItem) { queue.removeAll { $0 == task } }

    static func needsEntry(_ task: TaskItem) -> Bool {
        guard !task.isDeleted, let day = task.day, day < Day.today else { return false }
        return !(task.entries ?? []).contains {
            !$0.isTimerPending && Day.contains($0.start, in: day)
        }
    }

    /// Vorschlag für Beginn und Ende: Plan-Block des Tages, sonst 9 Uhr plus geschätzte Dauer.
    static func suggestion(for task: TaskItem) -> (start: Date, end: Date) {
        let day = task.day ?? Day.today
        if let box = (task.timeboxes ?? []).filter({ Day.contains($0.start, in: day) })
            .min(by: { $0.start < $1.start }) {
            return (box.start, min(box.end, .now))
        }
        let minutes = task.estimatedMinutes > 0 ? task.estimatedMinutes : (task.habit?.durationMinutes ?? 30)
        let start = Calendar.current.date(byAdding: .hour, value: 9, to: day) ?? day
        return (start, start.addingTimeInterval(TimeInterval(minutes * 60)))
    }
}

/// Zeigt „Arbeit erfassen“ für Aufgaben, die in die Vergangenheit gelegt wurden (siehe `PastCapture`).
struct PastCaptureSheet: ViewModifier {
    private let capture = PastCapture.shared
    @State private var presented: TaskItem?

    func body(content: Content) -> some View {
        content
            .onChange(of: capture.current, initial: true) { _, new in
                if presented == nil { presented = new }
            }
            .onChange(of: presented) { old, new in
                guard new == nil, let old else { return }
                capture.finish(old)
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    if presented == nil { presented = capture.current }
                }
            }
            .sheet(item: $presented) { task in
                let plan = PastCapture.suggestion(for: task)
                ManualEntrySheet(task: task, start: plan.start, end: plan.end)
            }
    }
}
