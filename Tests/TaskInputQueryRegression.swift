import Foundation

@main
struct TaskInputQueryRegression {
    static func main() {
        let quests = ["Nebenjob", "Journal", "Job", "Jobwechsel"]
        let search = TaskInputQuery("  Bewerben #jO", hasQuest: false)
        precondition(search.title == "Bewerben")
        precondition(search.matches(quests, by: \.self) == ["Journal", "Job", "Jobwechsel", "Nebenjob"])
        precondition(TaskInputQuery("#job", hasQuest: true).matches(quests, by: \.self).first == "Job")

        struct Goal { let title: String; let short: String }
        let goals = [Goal(title: "Berufliche Ziele", short: "Job"), Goal(title: "Job", short: "Arbeit")]
        let byName = TaskInputQuery("#job", hasQuest: false).matches(goals, by: \.title, alias: \.short)
        precondition(byName.map(\.title) == ["Job", "Berufliche Ziele"])
        precondition(TaskInputQuery("#arbe", hasQuest: false).matches(goals, by: \.title, alias: \.short).first?.title == "Job")

        let first = TaskInputQuery("#jo", hasQuest: false)
        precondition(first.kind == .quest && first.title.isEmpty)
        let tab = TaskInputQuery("Titel /des\t", hasQuest: true)
        precondition(tab.title == "Titel" && tab.query == "des")
        precondition(tab.matches(["Prototyp", "Design-System"], by: \.self).first == "Design-System")
        let all = TaskInputQuery("/", hasQuest: true)
        precondition(all.kind == .deliverable && all.title.isEmpty && all.matches(quests, by: \.self) == quests)
        let deliverable = TaskInputQuery("📄 Text überarbeiten /  erster ent", hasQuest: true)
        precondition(deliverable.title == "📄 Text überarbeiten")
        precondition(deliverable.matches(["Text", "Erster Entwurf"], by: \.self) == ["Erster Entwurf"])
        precondition(deliverable.matches(["Text"], by: \.self).isEmpty)
        let midWord = TaskInputQuery("Bewerb#jo", hasQuest: false)
        precondition(midWord.kind == .quest && midWord.title == "Bewerb" && midWord.query == "jo")
        let slashMidWord = TaskInputQuery("Mappe#Job/ent", hasQuest: false)
        precondition(slashMidWord.questName == "Job" && slashMidWord.kind == .deliverable && slashMidWord.query == "ent")
        precondition(TaskInputQuery("Mappe#", hasQuest: false).kind == .quest)
        for text in ["A/B", "12/24", "Datei /tmp/test", "C# lernen"] {
            let input = TaskInputQuery(text, hasQuest: true)
            precondition(input.kind == nil && input.title == text)
        }
        precondition(TaskInputQuery("Titel /abc", hasQuest: false).title == "Titel /abc")
        let combined = TaskInputQuery("  Mappe vorbereiten #Job Suche /Erster Entwurf  ", hasQuest: false)
        precondition(combined.title == "Mappe vorbereiten" && combined.questName == "Job Suche")
        precondition(combined.kind == .deliverable && combined.query == "Erster Entwurf")
        let switching = TaskInputQuery("Titel #Neue Quest /", hasQuest: true)
        precondition(switching.title == "Titel" && switching.kind == .deliverable && switching.query.isEmpty)
        print("Aufgabeneingabe – alle Tests bestanden")
    }
}
