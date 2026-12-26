import SwiftData
@testable import Tagwerk

@main struct QuestShortNameRegression {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Quest.self, configurations: config)
        let context = container.mainContext
        let quest = Quest(name: "Lesen & Lernen", color: .mint)
        context.insert(quest)
        precondition(quest.shortName == nil && quest.compactName == quest.name)
        quest.shortName = ""
        precondition(quest.compactName == quest.name)
        quest.shortName = " \n\t"
        precondition(quest.compactName == quest.name)
        quest.shortName = "  L&L\n"
        try context.save()

        let reader = ModelContext(container)
        let saved = try reader.fetch(FetchDescriptor<Quest>()).first!
        precondition(saved.compactName == "L&L" && saved.name == "Lesen & Lernen")
        saved.name = "Ein neuer Haupttitel"
        precondition(saved.compactName == "L&L")
        saved.shortName = nil
        precondition(saved.compactName == "Ein neuer Haupttitel")
        print("Quest-Kurztitel geprüft")
    }
}
