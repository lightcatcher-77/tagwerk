import SwiftUI
import SwiftData

/// Schnelleingabe (5.15) wie bei Quest: Titel tippen, mit „#“ eine Quest wählen,
/// Enter legt die Aufgabe an und das Feld bleibt für die nächste offen.
struct QuickInputBar: View {
    /// Tag für neue Aufgaben; nil = „Irgendwann“.
    var day: Date? = Day.today
    var onClose: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @State private var text = ""
    @State private var quest: Quest?
    @FocusState private var focused: Bool

    /// Text nach dem letzten „#“, solange eine Quest gesucht wird.
    private var questQuery: String? {
        guard let range = text.range(of: "#", options: .backwards) else { return nil }
        return String(text[range.upperBound...])
    }
    private var suggestions: [Quest] {
        guard let query = questQuery?.trimmingCharacters(in: .whitespaces) else { return [] }
        return query.isEmpty ? quests : quests.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }
    private var title: String {
        let base = questQuery != nil ? String(text[..<(text.range(of: "#", options: .backwards)?.lowerBound ?? text.endIndex)]) : text
        return base.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if questQuery != nil {
                suggestionList
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: TW.Space.xs) {
                if let quest {
                    Button { self.quest = nil } label: {
                        QuestChip(name: quest.name, color: quest.color)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Entfernt die Quest")
                }
                TextField(day == nil ? "Irgendwann … (# für Quest)" : "Aufgabe hinzufügen … (# für Quest)", text: $text)
                    .font(.twTask)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit(submit)
                    .submitLabel(.done)
                Button(action: submit) {
                    Image(systemName: Icon.send)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: TW.Size.sendButton, height: TW.Size.sendButton)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), tint: .twAccent, interactive: true)
                .disabled(title.isEmpty)
                .accessibilityLabel("Anlegen")
                Button(action: onClose) {
                    Image(systemName: Icon.close)
                        .font(.footnote.weight(.semibold))
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.twTextSecondary)
                .accessibilityLabel("Schließen")
            }
            .padding(.leading, TW.Space.m)
            .frame(minHeight: TW.Size.quickInputHeight)
            .twGlass()
        }
        .animation(TW.Motion.standard, value: questQuery != nil)
        .onAppear { focused = true }
    }

    private var suggestionList: some View {
        VStack(spacing: 0) {
            ForEach(suggestions) { q in
                Button { choose(q) } label: {
                    HStack(spacing: TW.Space.s) {
                        Circle().fill(q.color.color).frame(width: TW.Size.suggestionDot, height: TW.Size.suggestionDot)
                        Text(q.name).font(.twTask)
                        Spacer()
                        Text("Quest").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                    .padding(.horizontal, TW.Space.s)
                    .frame(minHeight: TW.Size.tapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let query = questQuery?.trimmingCharacters(in: .whitespaces), !query.isEmpty,
               !quests.contains(where: { $0.name.localizedCaseInsensitiveCompare(query) == .orderedSame }) {
                Button { createQuest(named: query) } label: {
                    HStack(spacing: TW.Space.s) {
                        Image(systemName: Icon.add).foregroundStyle(Color.twAccent)
                        Text("Neue Quest „\(query)“ anlegen").font(.twTask)
                        Spacer()
                    }
                    .padding(.horizontal, TW.Space.s)
                    .frame(minHeight: TW.Size.tapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(TW.Space.dot)
        .twGlass(in: RoundedRectangle.tw(TW.Radius.panel))
    }

    private func choose(_ q: Quest) {
        quest = q
        text = title.isEmpty ? "" : title + " "
        focused = true
    }

    private func createQuest(named name: String) {
        let all = (try? context.fetch(FetchDescriptor<Quest>())) ?? []
        let q = Quest(name: name, color: QuestColor.suggestion(used: all.map(\.color)))
        context.insert(q)
        choose(q)
    }

    private func submit() {
        guard !title.isEmpty else {
            if text.isEmpty { onClose() }
            return
        }
        context.insert(TaskItem(title: title, day: day, quest: quest))
        text = ""
        focused = true
    }
}
