import AppIntents
import SwiftData
import SwiftUI

/// „Aufgabe in Tagwerk hinzufügen“ für Siri und Kurzbefehle.
struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Aufgabe hinzufügen"
    static let description = IntentDescription("Legt eine Aufgabe mit Zeitpunkt und auf Wunsch mit Quest und Deliverable an.")

    @Parameter(title: "Aufgabe", requestValueDialog: "Wie heißt die Aufgabe?") var name: String
    /// Komponenten statt Datum, damit „morgen“ von „morgen um 10 Uhr“ unterscheidbar bleibt.
    @Parameter(title: "Zeitpunkt", requestValueDialog: "Für wann?") var when: DateComponents
    @Parameter(title: "Quest") var quest: QuestEntity?
    @Parameter(title: "Deliverable") var deliverable: DeliverableEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$name) für \(\.$when) hinzufügen") {
            \.$quest
            \.$deliverable
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let date = Calendar.current.date(from: when) else { throw $when.needsValueError() }
        let context = TagwerkApp.sharedContainer.mainContext

        var targetQuest: Quest?
        var target: Deliverable?
        if let quest {
            guard let found = QuestEntityQuery().activeQuests().first(where: { $0.name == quest.id }) else {
                throw $quest.needsValueError()
            }
            targetQuest = found
            let open = found.sortedDeliverables.filter { !$0.isComplete }
            target = found.sortedDeliverables.first { $0.name == deliverable?.id }
            if target == nil, !open.isEmpty {
                let choice = try await $deliverable.requestDisambiguation(
                    among: open.map { DeliverableEntity(id: $0.name) } + [.none], dialog: "Welches Deliverable?")
                target = open.first { $0.name == choice.id }
            }
        }

        let hasTime = (when.hour ?? 0) != 0 || (when.minute ?? 0) != 0
        let day = Day.reminderDay(for: date, hasTime: hasTime)
        let task = TaskItem(title: name, day: day, quest: targetQuest, deliverable: target)
        context.insert(task)
        // Mit Uhrzeit zusätzlich ein Plan-Block, so lang wie beim Ablegen im Kalender.
        let isPlanned = hasTime && date > .now
        if isPlanned {
            let end = min(date.addingTimeInterval(30 * 60), Day.end(of: day))
            context.insert(Timebox(start: date, end: end, quest: targetQuest, task: task))
        }
        try context.save()

        let dayText = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let timeText = isPlanned ? " um \(TWFormat.clock(date)) Uhr" : ""
        return .result(dialog: "„\(name)“ ist für \(dayText)\(timeText) eingetragen.")
    }
}

/// Deliverable zur Auswahl; die Kennung ist der Name und gilt innerhalb der gewählten Quest.
struct DeliverableEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Deliverable"
    static let defaultQuery = DeliverableEntityQuery()
    static let none = DeliverableEntity(id: "Ohne Deliverable")

    let id: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

/// Bietet die offenen Deliverables der im Kurzbefehl gewählten Quest an.
struct DeliverableEntityQuery: EntityQuery {
    @IntentParameterDependency<AddTaskIntent>(\.$quest) var intent

    func entities(for identifiers: [String]) async throws -> [DeliverableEntity] {
        identifiers.map(DeliverableEntity.init(id:))
    }

    @MainActor
    func suggestedEntities() async throws -> [DeliverableEntity] {
        let quest = QuestEntityQuery().activeQuests().first { $0.name == intent?.quest.id }
        return (quest?.sortedDeliverables ?? []).filter { !$0.isComplete }.map { DeliverableEntity(id: $0.name) }
    }
}

/// Siri-Sätze der App (pro App ist nur ein AppShortcutsProvider erlaubt).
struct TagwerkShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(), phrases: [
            "Aufgabe in \(.applicationName) hinzufügen",
            "Neue Aufgabe in \(.applicationName)",
            "Aufgabe für \(\.$quest) in \(.applicationName) hinzufügen",
            "Neue Aufgabe für \(\.$quest) in \(.applicationName)",
        ], shortTitle: "Aufgabe hinzufügen", systemImageName: "plus.circle")
    }
}

/// Meldet Siri neue, umbenannte und abgeschlossene Quests, sonst kennt es sie im gesprochenen Satz nicht.
struct SiriQuestSync: ViewModifier {
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]

    func body(content: Content) -> some View {
        content.onChange(of: quests.map(\.name), initial: true) { TagwerkShortcuts.updateAppShortcutParameters() }
    }
}
