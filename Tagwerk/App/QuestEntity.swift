import AppIntents
import SwiftData

/// Quest als App-Entity für Fokusfilter und Siri. Kennung ist der Name,
/// weil er auf allen Geräten gleich ist (die SwiftData-Kennung ist es nicht).
struct QuestEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Vision"
    static let defaultQuery = QuestEntityQuery()

    let id: String

    init(id: String) { self.id = id }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

/// Bietet die aktiven Quests zur Auswahl an.
struct QuestEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [QuestEntity] {
        let names = Set(activeQuests().map(\.name))
        return identifiers.filter(names.contains).map(QuestEntity.init(id:))
    }

    @MainActor
    func suggestedEntities() async throws -> [QuestEntity] {
        activeQuests().map { QuestEntity(id: $0.name) }
    }

    @MainActor
    func activeQuests() -> [Quest] {
        let descriptor = FetchDescriptor<Quest>(predicate: #Predicate { $0.completedAt == nil },
                                                sortBy: [SortDescriptor(\.sortIndex)])
        return (try? TagwerkApp.sharedContainer.mainContext.fetch(descriptor)) ?? []
    }
}
