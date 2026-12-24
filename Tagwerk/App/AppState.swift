import SwiftUI
import SwiftData

/// Gemeinsamer UI-Zustand: welcher Bereich offen ist, Schnelleingabe, Fokus und Filter.
@MainActor @Observable
final class AppState {
    /// Bereiche wie die Tabs in Quest: Start · Plan · Kalender · Fokus · Quests · Rückblick.
    enum Section: Hashable {
        case today, plan, calendar, focus, quests, review
    }

    var section: Section = .today { didSet { endSelection() } }
    /// Geöffnete Quest-Detailseite; leer = Quests-Übersicht. Erneutes Wählen des Tabs „Quests“ leert ihn.
    var questPath: [Quest] = []
    /// Geöffnete Habit-Unterseiten im Rückblick; leer = Rückblick.
    var habitPath: [HabitRoute] = []
    /// Quest-Filter der Habit-Ansichten, gilt für Karten, Kalender und Auswertung.
    var habitFilter: HabitFilter = .all
    var showQuickInput = false
    /// Aufgabeneingabe mit aktiver Tastatur (iPhone: schwebende Knöpfe ausblenden).
    var focusedTaskInput: UUID?
    /// Die Tages-Eingabe im iPhone-Plan ersetzt die schwebenden Knöpfe schon beim Öffnen.
    var planInputActive = false
    /// Geplant-Ablage des Kalenders (Chip und Ablage liegen in `ControlLayer`).
    let tray = PlannedTrayModel()
    /// Eingeklappte Quest-Gruppen in Ablage und „Irgendwann“-Spalte (je Bereich getrennt, nur für diese Sitzung).
    var collapsedGroups: Set<String> = []
    var showFocus = false
    var showSettings = false
    /// Aufgabe unter dem Mauszeiger (Mac-Tastenkürzel wie bei Quest).
    var hoveredTask: TaskItem?

    /// Quest-Filter für Start und Plan (Trichter), von Hand gewählt; nil = keine feste Wahl.
    var questFilter: PersistentIdentifier?
    /// Aktive Quest (laufender Timer, sonst laufende Timebox); ActiveQuestSync hält sie aktuell.
    var activeQuest: PersistentIdentifier?
    /// Der Standardfilter auf die aktive Quest wurde abgeschaltet („Alle Quests“, Klick auf den Chip).
    var autoFilterOff = false
    /// Aufgaben ohne Quest („Sonstiges“) ausblenden (Auge, Taste V).
    var hideOther = false

    func isCollapsed(_ group: QuestGroup, scope: String) -> Bool { collapsedGroups.contains("\(scope)-\(group.id)") }

    func toggleCollapsed(_ group: QuestGroup, scope: String) {
        let key = "\(scope)-\(group.id)"
        if !collapsedGroups.insert(key).inserted { collapsedGroups.remove(key) }
    }

    /// Gewählte Quest, sonst standardmäßig die aktive (solange der Standardfilter an ist).
    var effectiveQuestFilter: PersistentIdentifier? {
        questFilter ?? (autoFilterOff ? nil : activeQuest)
    }

    /// Mehrfachauswahl: Aufgaben (über `uid`), auf die „Datum“ und „Löschen“ der Auswahlleiste wirken.
    var selecting = false
    var selected: Dictionary<UUID, TaskItem>.Keys { tray.selection.keys }

    func beginSelection(with task: TaskItem) {
        selecting = true
        tray.selection[task.uid] = task
    }

    func toggleSelection(_ task: TaskItem) {
        tray.selection[task.uid] = selected.contains(task.uid) ? nil : task
    }

    func endSelection() {
        selecting = false
        tray.selection.removeAll()
    }

    var isFiltering: Bool { effectiveQuestFilter != nil }

    func shows(_ task: TaskItem) -> Bool {
        if !SystemFocusFilter.shared.shows(task.quest) { return false }
        if hideOther && task.quest == nil { return false }
        if let filter = effectiveQuestFilter { return task.quest?.persistentModelID == filter }
        return true
    }
}
