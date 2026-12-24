import Foundation
import SwiftData
@testable import Tagwerk

@main
struct TimerCompletionRegression {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                           Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self,
                                           configurations: config)
        let context = container.mainContext
        context.autosaveEnabled = false
        let item = TaskItem(title: "Timer-Test", day: .now)
        context.insert(item)
        let start = TimerCommand(at: .now.addingTimeInterval(-60), task: item)
        start.running = true
        context.insert(start)
        start.reserveEntries(for: item, in: context)
        try context.save()

        let toasts = ToastCenter()
        let timer = TimerStore(toasts: toasts)
        timer.restore(from: context)
        assert(timer.isRunning)
        // Wie RootView: jedes Speichern lädt den Timer sofort neu, noch bevor commit() fertig ist.
        let observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { _ in
            MainActor.assumeIsolated { timer.refresh() }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        TaskActions.toggleDone(item, timer: timer, toasts: toasts)

        // Nur den bereits gespeicherten Stand prüfen, ohne auf Autosave zu warten.
        let reader = ModelContext(container)
        let commands = try reader.fetch(FetchDescriptor<TimerCommand>(sortBy: [SortDescriptor(\.issuedAt)]))
        let saved = try reader.fetch(FetchDescriptor<TaskItem>()).first!
        let entries = try reader.fetch(FetchDescriptor<TimeEntry>())
        guard commands.count == 2, commands.last?.taskUID == nil, !timer.isActive,
              entries.count == 1, !entries[0].isTimerPending, entries[0].end == commands.last?.issuedAt,
              saved.isDone, saved.doneAt != nil else {
            print("Befehle: \(commands.count), erledigt: \(saved.isDone), ungespeichert: \(context.hasChanges)")
            exit(1)
        }
        let receiver = TimerStore(toasts: toasts)
        receiver.restore(from: reader)
        assert(!receiver.isActive)
        guard !timer.wasStopped, !receiver.wasStopped else {
            print("Abschließen darf nicht als Stopp gelten.")
            exit(1)
        }

        // Stopp auf einem anderen Gerät: kommt hier nur als Befehl ohne Aufgabe an.
        let open = TaskItem(title: "Stopp-Test", day: .now)
        context.insert(open)
        timer.start(open)
        guard timer.isRunning, !timer.wasStopped else { print("Neuer Fokus läuft nicht."); exit(1) }
        context.insert(TimerCommand(at: .now.addingTimeInterval(1), task: nil))
        try context.save()
        timer.refresh()
        guard !timer.isActive, timer.wasStopped else { print("Stopp nicht erkannt."); exit(1) }
        print("Timer beendet, Zeit gebucht und Aufgabe erledigt.")
    }
}
