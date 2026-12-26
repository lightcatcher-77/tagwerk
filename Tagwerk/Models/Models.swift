import Foundation
import SwiftData

// Datenmodell (Design-System 1, Aufbau wie Quest): Quest → Deliverable → Aufgabe → Zeiteintrag.
// Alle Felder haben Standardwerte und alle Beziehungen sind optional,
// damit SwiftData sie über die private CloudKit-Datenbank synchronisieren kann.

@Model
final class Quest {
    var theoID: UUID?
    var name: String = ""
    var shortName: String?
    var colorRaw: String = QuestColor.mint.rawValue
    var symbol: String = "flag.fill"
    var targetDate: Date?
    var createdAt: Date = Date.now
    var sortIndex: Int = 0
    /// Abgeschlossen am; nil = aktiv.
    var completedAt: Date?
    /// Optionales Wochenpensum in Stunden; nil = keine Vorgabe.
    var weeklyHours: Int?

    @Relationship(deleteRule: .cascade, inverse: \Deliverable.quest)
    var deliverables: [Deliverable]? = []

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.quest)
    var tasks: [TaskItem]? = []

    @Relationship(deleteRule: .cascade, inverse: \Timebox.quest)
    var timeboxes: [Timebox]? = []

    @Relationship(deleteRule: .nullify, inverse: \Habit.quest)
    var habits: [Habit]? = []

    init(name: String, color: QuestColor, targetDate: Date? = nil) {
        self.name = name
        self.colorRaw = color.rawValue
        self.targetDate = targetDate
        self.sortIndex = Int(Date.now.timeIntervalSince1970)
    }

    var compactName: String {
        guard let title = shortName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return name }
        return title
    }

    var color: QuestColor { QuestColor(rawValue: colorRaw) ?? .mint }
    var isActive: Bool { completedAt == nil }

    var sortedDeliverables: [Deliverable] {
        (deliverables ?? []).sorted { $0.createdAt < $1.createdAt }
    }
    /// Auswahl beim Zuordnen: abgehakte Deliverables werden nicht mehr vorgeschlagen.
    var openDeliverables: [Deliverable] { sortedDeliverables.filter { $0.completedAt == nil } }

    /// Anteil erledigter Aufgaben über alle Aufgaben der Quest.
    var progress: Double { TaskItem.doneRatio(tasks ?? []) }

    func trackedTime(since start: Date, until end: Date = .distantFuture) -> TimeInterval {
        (tasks ?? []).reduce(0) { $0 + $1.trackedTime(since: start, until: end) }
    }

    /// Erfasste Zeit und Summe der Pensen (h) der aktiven Quests mit Wochenpensum in der Woche ab `weekStart`;
    /// nil, wenn keine aktive Quest ein Pensum hat (dann gibt es keinen Fortschrittsbalken).
    static func weekPensum(of quests: [Quest], weekStart: Date) -> (done: TimeInterval, goalHours: Int)? {
        let withPensum = quests.filter { $0.isActive && ($0.weeklyHours ?? 0) > 0 }
        guard !withPensum.isEmpty else { return nil }
        let end = Day.start(of: Day.adding(7, to: weekStart))
        return (withPensum.reduce(0) { $0 + $1.trackedTime(since: Day.start(of: weekStart), until: end) },
                withPensum.reduce(0) { $0 + ($1.weeklyHours ?? 0) })
    }
}

@Model
final class Deliverable {
    var name: String = ""
    var createdAt: Date = Date.now
    /// Frist (Tagesanfang), bis wann das Deliverable abgeschlossen sein soll; nil = keine Frist.
    var dueDate: Date?
    /// Von Hand abgehakt am; nil = offen. Aufgaben und Fortschritt bleiben davon unberührt.
    var completedAt: Date?
    var quest: Quest?

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.deliverable)
    var tasks: [TaskItem]? = []
    @Relationship(deleteRule: .nullify, inverse: \Habit.deliverable)
    var habits: [Habit]? = []

    init(name: String, quest: Quest?) {
        self.name = name
        self.quest = quest
    }

    var progress: Double { TaskItem.doneRatio(tasks ?? []) }
    var isComplete: Bool { completedAt != nil || totalCount > 0 && progress >= 1 }
    /// Frist verstrichen und noch nicht fertig.
    var isOverdue: Bool { dueDate.map { $0 < Day.today } == true && !isComplete }
    var doneCount: Int { (tasks ?? []).filter(\.isDone).count }
    var totalCount: Int { (tasks ?? []).count }
    var trackedTime: TimeInterval { (tasks ?? []).reduce(0) { $0 + $1.trackedTime(since: .distantPast) } }
}

@Model
final class TaskItem {
    /// Stabile Kennung, z. B. für Ziehen & Ablegen und den laufenden Timer.
    var uid: UUID = UUID()
    var title: String = ""
    /// Geplanter Tag (Tagesanfang); nil = „Kein Datum“ (Backlog).
    var day: Date?
    var sortIndex: Int = 0
    /// Geschätzte Dauer in Minuten, 0 = keine Angabe.
    var estimatedMinutes: Int = 0
    var isDone: Bool = false
    var doneAt: Date?
    var notes: String = ""
    /// Formatierung der Notiz (JSON, siehe NotesEditor); nil = unformatiert.
    var notesFormat: Data?
    var theoNoteCommands: Data?
    var createdAt: Date = Date.now

    var quest: Quest?
    var deliverable: Deliverable?
    /// Gesetzt, wenn die Aufgabe die Tagesinstanz eines Habits ist.
    var habit: Habit?

    @Relationship(deleteRule: .cascade, inverse: \TimeEntry.task)
    var entries: [TimeEntry]? = []

    /// Geplante Zeiträume (Plan-Blöcke) in der Zukunft; beim Löschen der Aufgabe entfallen sie mit.
    @Relationship(deleteRule: .cascade, inverse: \Timebox.task)
    var timeboxes: [Timebox]? = []

    init(title: String, day: Date?, quest: Quest? = nil, deliverable: Deliverable? = nil,
         estimatedMinutes: Int = 0) {
        self.title = title
        self.day = day.map { Calendar.current.startOfDay(for: $0) }
        // Neue Aufgaben landen unten in der Liste.
        self.sortIndex = Int(Date.now.timeIntervalSince1970)
        self.quest = quest
        self.deliverable = deliverable
        self.estimatedMinutes = estimatedMinutes
    }

    func trackedTime(since start: Date, until end: Date = .distantFuture) -> TimeInterval {
        (entries ?? []).filter { !$0.isTimerPending && $0.start >= start && $0.start < end }.reduce(0) { $0 + $1.duration }
    }

    /// Gesamtdauer der für diese Aufgabe angelegten Plan-Blöcke.
    var plannedTime: TimeInterval { (timeboxes ?? []).reduce(0) { $0 + $1.duration } }
    /// Gesamtdauer der erfassten Einträge zu dieser Aufgabe.
    var investedTime: TimeInterval { trackedTime(since: .distantPast) }

    var trackedToday: TimeInterval { trackedTime(since: Day.start(of: Day.today), until: Day.end(of: Day.today)) }

    static func doneRatio(_ tasks: [TaskItem]) -> Double {
        tasks.isEmpty ? 0 : Double(tasks.filter(\.isDone).count) / Double(tasks.count)
    }
}

/// Wiederholbare Gewohnheit einer Quest (z. B. „Laufen gehen“). Anders als eine Aufgabe ist sie nie
/// „erledigt“: Wer sie einem Tag hinzufügt, legt eine Aufgabe (`TaskItem.habit`) für genau diesen Tag an.
@Model
final class Habit {
    var name: String = ""
    /// Standarddauer für einen Kalenderblock; Tagesinstanzen bleiben ohne Schätzung.
    var durationMinutes: Int = 30
    /// SF-Symbol; Standard ist das Habit-Zeichen.
    var symbol: String = "repeat"
    var createdAt: Date = Date.now
    var sortIndex: Int = 0
    var quest: Quest?
    var deliverable: Deliverable?

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.habit)
    var instances: [TaskItem]? = []

    init(name: String, quest: Quest?, deliverable: Deliverable? = nil, durationMinutes: Int = 30) {
        self.name = name
        self.quest = quest ?? deliverable?.quest
        self.deliverable = deliverable
        self.durationMinutes = durationMinutes
        self.sortIndex = Int(Date.now.timeIntervalSince1970)
    }
}

@Model
final class TimeEntry {
    var theoID: UUID?
    var theoEditCommands: Data?
    var theoCommandID: UUID?
    var start: Date = Date.now
    var end: Date = Date.now
    /// true = per Timer erfasst, false = nachgetragen.
    var isPomodoro: Bool = true
    var isTimerPending: Bool = false
    var timerCommand: TimerCommand?
    var timerLimit: Date?
    var task: TaskItem?

    init(start: Date, end: Date, isPomodoro: Bool = true) {
        self.start = start
        self.end = end
        self.isPomodoro = isPomodoro
    }

    var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Geplanter Zeitraum (Timebox). Ohne `task` ist es Zeit für eine Quest, mit `task` ein Plan-Block für genau
/// diese Aufgabe. Anders als ein Zeiteintrag ist er keine Aufzeichnung und darf deshalb auch in der Zukunft liegen.
@Model
final class Timebox {
    var theoID: UUID?
    var theoEditCommands: Data?
    var theoCommandID: UUID?
    var start: Date = Date.now
    var end: Date = Date.now
    var quest: Quest?
    var task: TaskItem?

    init(start: Date, end: Date, quest: Quest?, task: TaskItem? = nil) {
        self.start = start
        self.end = end
        self.quest = quest ?? task?.quest
        self.task = task
    }

    var duration: TimeInterval { end.timeIntervalSince(start) }

    /// Verpasst: Plan-Block einer Aufgabe, dessen Ende vorbei ist und in dessen Zeitraum nichts erfasst wurde.
    func isMissed(now: Date) -> Bool {
        guard let task, end <= now else { return false }
        return !(task.entries ?? []).contains { !$0.isTimerPending && $0.start < end && $0.end > start }
    }
}

/// Antworten auf die drei Fragen der Wochenreflexion (Design-System 6.6).
@Model
final class WeekReflection {
    var weekStart: Date = Date.now
    var wentWell: String = ""
    var heldBack: String = ""
    var nextFocus: String = ""

    init(weekStart: Date) {
        self.weekStart = weekStart
    }
}
