import SwiftUI
import SwiftData

/// Gemeinsamer UI-Zustand: welcher Bereich offen ist, Schnelleingabe, Fokus und Filter.
@MainActor @Observable
final class AppState {
    /// Bereiche wie die Tabs in Quest: Start · Plan · Kalender · Fokus · Quests · Rückblick.
    enum Section: Hashable {
        case today, plan, calendar, focus, quests, review
    }

    var section: Section = .today
    var showQuickInput = false
    var showFocus = false
    var showSettings = false
    /// Aufgabe unter dem Mauszeiger (Mac-Tastenkürzel wie bei Quest).
    var hoveredTask: TaskItem?

    /// Quest-Filter für Start und Plan (Trichter): nil = alle Quests.
    var questFilter: PersistentIdentifier?
    /// Aufgaben ohne Quest („Sonstiges“) ausblenden (Auge, Taste V).
    var hideOther = false

    var isFiltering: Bool { questFilter != nil }

    func shows(_ task: TaskItem) -> Bool {
        if hideOther && task.quest == nil { return false }
        if let questFilter { return task.quest?.persistentModelID == questFilter }
        return true
    }
}
