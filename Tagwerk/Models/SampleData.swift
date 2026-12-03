import Foundation
import SwiftData

/// Legt beim ersten Start ein paar Beispiel-Daten an, damit der Prototyp nicht leer ist.
enum SampleData {
    static func insertIfEmpty(into context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Quest>())) ?? 0
        guard count == 0 else { return }

        let today = Date.now
        let tagwerk = Quest(name: "Tagwerk v1", color: .mint,
                            targetDate: Calendar.current.date(byAdding: .month, value: 2, to: today))
        let fit = Quest(name: "Fit im Winter", color: .orange)
        context.insert(tagwerk)
        context.insert(fit)

        let prototyp = Deliverable(name: "Klickbarer Prototyp", quest: tagwerk)
        let design = Deliverable(name: "Design-System", quest: tagwerk)
        let laeufe = Deliverable(name: "10 Läufe", quest: fit)
        [prototyp, design, laeufe].forEach { context.insert($0) }

        let tasks = [
            TaskItem(title: "Onboarding-Flow skizzieren", day: today, sortIndex: 0, estimatedMinutes: 45,
                     quest: tagwerk, deliverable: prototyp),
            TaskItem(title: "Lauf, 5 km", day: today, sortIndex: 1, estimatedMinutes: 30,
                     quest: fit, deliverable: laeufe),
            TaskItem(title: "Steuerunterlagen sortieren", day: today, sortIndex: 2, estimatedMinutes: 20),
            TaskItem(title: "Farbtafel prüfen", day: today, sortIndex: 3, estimatedMinutes: 25,
                     quest: tagwerk, deliverable: design),
        ]
        tasks.forEach { context.insert($0) }

        let done = TaskItem(title: "Typo-Skala festlegen", day: today, sortIndex: 4, estimatedMinutes: 30,
                            quest: tagwerk, deliverable: design)
        done.isDone = true
        done.doneAt = today
        context.insert(done)
        let entry = TimeEntry(start: today.addingTimeInterval(-3 * 3600), end: today.addingTimeInterval(-3 * 3600 + 25 * 60))
        context.insert(entry)
        entry.task = done
    }
}
