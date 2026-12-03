import Foundation
import SwiftData

/// Legt beim ersten Start ein paar Beispiel-Daten an, damit der Prototyp nicht leer ist.
enum SampleData {
    static func insert(into context: ModelContext) {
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
            TaskItem(title: "Onboarding-Flow skizzieren", day: today, quest: tagwerk, deliverable: prototyp, estimatedMinutes: 45),
            TaskItem(title: "Lauf, 5 km", day: today, quest: fit, deliverable: laeufe, estimatedMinutes: 30),
            TaskItem(title: "Steuerunterlagen sortieren", day: today, estimatedMinutes: 20),
            TaskItem(title: "Farbtafel prüfen", day: Day.adding(1), quest: tagwerk, deliverable: design, estimatedMinutes: 25),
            TaskItem(title: "Laufschuhe kaufen", day: nil, quest: fit),
        ]
        for (index, task) in tasks.enumerated() {
            task.sortIndex = index
            context.insert(task)
        }

        let done = TaskItem(title: "Typo-Skala festlegen", day: today, quest: tagwerk, deliverable: design, estimatedMinutes: 30)
        done.isDone = true
        done.doneAt = today
        context.insert(done)
        let entry = TimeEntry(start: today.addingTimeInterval(-3 * 3600), end: today.addingTimeInterval(-3 * 3600 + 25 * 60))
        context.insert(entry)
        entry.task = done
    }
}
