import Foundation
import SwiftData

// Datenmodell (Design-System 1): Quest → Deliverable → Aufgabe → Zeiteintrag.
// Alle Felder haben Standardwerte und alle Beziehungen sind optional,
// damit später iCloud-Sync (CloudKit) ohne Umbau eingeschaltet werden kann.

@Model
final class Quest {
    var name: String = ""
    var colorRaw: String = QuestColor.mint.rawValue
    var symbol: String = "flag.fill"
    var targetDate: Date?
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \Deliverable.quest)
    var deliverables: [Deliverable]? = []

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.quest)
    var tasks: [TaskItem]? = []

    init(name: String, color: QuestColor, targetDate: Date? = nil) {
        self.name = name
        self.colorRaw = color.rawValue
        self.targetDate = targetDate
    }

    var color: QuestColor { QuestColor(rawValue: colorRaw) ?? .mint }

    var sortedDeliverables: [Deliverable] {
        (deliverables ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// Anteil erledigter Aufgaben über alle Aufgaben der Quest.
    var progress: Double { TaskItem.doneRatio(tasks ?? []) }

    func trackedTime(since start: Date) -> TimeInterval {
        (tasks ?? []).reduce(0) { $0 + $1.trackedTime(since: start) }
    }
}

@Model
final class Deliverable {
    var name: String = ""
    var createdAt: Date = Date.now
    var quest: Quest?

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.deliverable)
    var tasks: [TaskItem]? = []

    init(name: String, quest: Quest?) {
        self.name = name
        self.quest = quest
    }

    var progress: Double { TaskItem.doneRatio(tasks ?? []) }
    var doneCount: Int { (tasks ?? []).filter(\.isDone).count }
    var totalCount: Int { (tasks ?? []).count }
    var trackedTime: TimeInterval { (tasks ?? []).reduce(0) { $0 + $1.trackedTime(since: .distantPast) } }
}

@Model
final class TaskItem {
    var title: String = ""
    /// Tag, an dem die Aufgabe geplant ist (Tagesanfang).
    var day: Date = Calendar.current.startOfDay(for: .now)
    var sortIndex: Int = 0
    /// Geschätzte Dauer in Minuten, 0 = keine Angabe.
    var estimatedMinutes: Int = 0
    var isDone: Bool = false
    var doneAt: Date?
    var notes: String = ""
    var createdAt: Date = Date.now

    var quest: Quest?
    var deliverable: Deliverable?

    @Relationship(deleteRule: .cascade, inverse: \TimeEntry.task)
    var entries: [TimeEntry]? = []

    init(title: String, day: Date, sortIndex: Int, estimatedMinutes: Int = 0,
         quest: Quest? = nil, deliverable: Deliverable? = nil) {
        self.title = title
        self.day = Calendar.current.startOfDay(for: day)
        self.sortIndex = sortIndex
        self.estimatedMinutes = estimatedMinutes
        self.quest = quest
        self.deliverable = deliverable
    }

    func trackedTime(since start: Date) -> TimeInterval {
        (entries ?? []).filter { $0.start >= start }.reduce(0) { $0 + $1.duration }
    }

    static func doneRatio(_ tasks: [TaskItem]) -> Double {
        tasks.isEmpty ? 0 : Double(tasks.filter(\.isDone).count) / Double(tasks.count)
    }
}

@Model
final class TimeEntry {
    var start: Date = Date.now
    var end: Date = Date.now
    var isPomodoro: Bool = true
    var task: TaskItem?

    init(start: Date, end: Date, isPomodoro: Bool = true) {
        self.start = start
        self.end = end
        self.isPomodoro = isPomodoro
    }

    var duration: TimeInterval { end.timeIntervalSince(start) }
}
