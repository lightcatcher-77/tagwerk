import SwiftUI

/// Gemeinsamer UI-Zustand: welcher Bereich offen ist, Schnelleingabe und Fokus.
@MainActor @Observable
final class AppState {
    enum Section: Hashable {
        case today, plan, logbook, review, quests
        case quest(Quest)
    }

    var section: Section = .today
    var showQuickInput = false
    var showFocus = false
    var showSettings = false
    /// Aufgabe unter dem Mauszeiger (Mac-Tastenkürzel wie bei Quest).
    var hoveredTask: TaskItem?
}
