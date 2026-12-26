import SwiftData
@testable import Tagwerk

@main
struct TaskAssignmentRegression {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self,
                                           TimeEntry.self, Timebox.self, Habit.self, configurations: config)
        let context = container.mainContext
        func save(_ text: String, quest: Quest? = nil, deliverable: Deliverable? = nil) throws -> TaskItem {
            let input = TaskInputQuery(text, hasQuest: quest != nil)
            let item = input.makeTask(day: nil, quest: quest, deliverable: deliverable,
                                      quests: try context.fetch(FetchDescriptor<Quest>()), in: context)
            context.insert(item)
            try context.save()
            return item
        }

        let first = try save("Mappe vorbereiten #Job Suche /Erster Entwurf")
        precondition(first.title == "Mappe vorbereiten" && first.quest?.name == "Job Suche")
        precondition(first.deliverable?.name == "Erster Entwurf" && first.deliverable?.quest == first.quest)
        let again = try save("Prüfen #job suche /ERSTER ENTWURF")
        precondition(again.quest == first.quest && again.deliverable == first.deliverable)

        first.quest?.shortName = "Jobs"
        let byShortName = try save("Einreichen #jobs /Erster Entwurf")
        precondition(byShortName.quest == first.quest && byShortName.deliverable == first.deliverable)

        let more = try save("Zeugnis sammeln /Anlagen", quest: first.quest)
        precondition(more.quest == first.quest && more.deliverable?.quest == first.quest)
        precondition(first.quest?.sortedDeliverables.count == 2)

        let draft = Quest(name: "Zweites Projekt", color: .mint)
        let draftTarget = Deliverable(name: "Anlagen", quest: nil)
        precondition(!context.hasChanges)
        let other = try save("Entwurf", quest: draft, deliverable: draftTarget)
        precondition(other.quest?.name == draft.name && other.deliverable?.name == draftTarget.name)
        precondition(other.deliverable?.quest == other.quest && other.deliverable != more.deliverable)
        let switched = try save("Abgeben #Job Suche", quest: other.quest, deliverable: other.deliverable)
        precondition(switched.quest == first.quest && switched.deliverable == nil)

        let plain = try save("Rechnung 12/24")
        precondition(plain.title == "Rechnung 12/24" && plain.quest == nil && plain.deliverable == nil)
        let questCount = try context.fetchCount(FetchDescriptor<Quest>())
        let targetCount = try context.fetchCount(FetchDescriptor<Deliverable>())
        precondition(questCount == 2 && targetCount == 3)

        // Abgehakte Deliverables: Aufgabe behält sie, neu zugeordnet wird nur zu offenen.
        let done = more.deliverable!
        done.completedAt = .now
        precondition(done.isComplete && more.deliverable == done && !more.isDone && done.progress == 0)
        precondition(first.quest?.openDeliverables == [first.deliverable!])
        let fresh = try save("Kopieren /Anlagen", quest: first.quest)
        precondition(fresh.deliverable?.name == "Anlagen" && fresh.deliverable != done)
        print("Aufgabenzuordnung – alle Tests bestanden")
    }
}
