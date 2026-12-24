import Foundation
import SwiftData
@testable import Tagwerk

@main
struct DeckFocusRegression {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
            Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self, configurations: config)
        let context = container.mainContext
        let timer = TimerStore(toasts: ToastCenter())
        timer.restore(from: context)
        let toggle = URL(string: "tagwerk://focus/toggle")!
        timer.handle(toggle)
        precondition(!timer.isActive)
        let tomorrow = TaskItem(title: "Später", day: .now.addingTimeInterval(86400))
        let first = TaskItem(title: "Test Fokus", day: Day.today)
        let second = TaskItem(title: "Zweite", day: Day.today)
        second.sortIndex = 5
        first.sortIndex = 1
        context.insert(tomorrow)
        context.insert(second)
        context.insert(first)
        try context.save()
        timer.handle(toggle)
        precondition(timer.isRunning && timer.isCurrent(first))
        timer.handle(toggle)
        precondition(timer.isPaused && timer.isCurrent(first))
        timer.handle(toggle)
        precondition(timer.isRunning && timer.isCurrent(first))
        timer.handle(URL(string: "tagwerk://focus/stop")!)
        precondition(!timer.isActive && !first.isDone)
        print("DeckFocusRegression OK")
    }
}
