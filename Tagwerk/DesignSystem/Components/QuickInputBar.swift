import SwiftUI
import SwiftData

/// Schnelleingabe (5.15) wie bei Quest: Titel tippen, mit „#“ eine Quest wählen,
/// Enter legt die Aufgabe an und das Feld bleibt für die nächste offen.
/// `inline`: Feld mit gestricheltem Rand direkt in der Liste (Start, Plan-Spalten) und
/// Umschalter „Oben / Unten“ wie bei Quest; sonst schwebende Glas-Leiste (iPhone).
struct QuickInputBar: View {
    /// Tag für neue Aufgaben; nil = „Irgendwann“.
    var day: Date? = Day.today
    var inline = false
    var onClose: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @State private var text = ""
    @State private var quest: Quest?
    @State private var insertAtTop = true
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
    private var placeholder: String {
        if inline { return day == nil ? "Irgendwann …" : "Aufgabe hinzufügen …" }
        return day == nil ? "Irgendwann … (# für Quest)" : "Aufgabe hinzufügen … (# für Quest)"
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if questQuery != nil && !inline {
                suggestionList
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if inline { inlineField } else { floatingField }
            if questQuery != nil && inline {
                suggestionList
                    .transition(.opacity)
            }
        }
        .animation(TW.Motion.standard, value: questQuery != nil)
        .onAppear { if !inline { focused = true } }
    }

    private var textField: some View {
        TextField(placeholder, text: $text)
            .font(.twTask)
            .textFieldStyle(.plain)
            .focused($focused)
            .onSubmit(submit)
            .submitLabel(.done)
            #if os(macOS)
            .onExitCommand { focused = false }   // Esc löst den Fokus, damit Einzeltasten wieder wirken
            #endif
    }

    @ViewBuilder private var questChip: some View {
        if let quest {
            Button { self.quest = nil } label: {
                QuestChip(name: quest.name, color: quest.color)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Entfernt die Quest")
        }
    }

    private var floatingField: some View {
        HStack(spacing: TW.Space.xs) {
            questChip
            textField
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

    private var inlineField: some View {
        HStack(spacing: TW.Space.xs) {
            questChip
            textField
            HStack(spacing: 0) {
                insertButton(top: true)
                insertButton(top: false)
            }
            .background(Color.twSurface2.opacity(0.5), in: RoundedRectangle.tw(TW.Radius.xs))
        }
        .padding(.leading, TW.Space.s)
        .padding(.trailing, TW.Space.xxs)
        .frame(minHeight: TW.Size.inputHeight)
        .overlay {
            RoundedRectangle.tw(TW.Radius.s)
                .strokeBorder(focused ? Color.twAccent : Color.twHairline,
                              style: StrokeStyle(lineWidth: 1, dash: focused ? [] : TW.Size.inputDash))
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.s))
        .onTapGesture { focused = true }
    }

    /// Umschalter wie Quests „Oben / Unten“: legt fest, wo Enter die neue Aufgabe einfügt.
    private func insertButton(top: Bool) -> some View {
        let selected = insertAtTop == top
        return Button { insertAtTop = top } label: {
            Image(systemName: top ? Icon.insertTop : Icon.insertBottom)
                .font(.twCaption)
                .frame(width: TW.Size.chipSmall, height: TW.Size.chipSmall)
                .background(selected ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.xs))
                .foregroundStyle(selected ? Color.twTextPrimary : Color.twTextSecondary)
        }
        .buttonStyle(.plain)
        .help(top ? "Oben einfügen" : "Unten einfügen")
        .accessibilityLabel(top ? "Oben einfügen" : "Unten einfügen")
        .accessibilityAddTraits(selected ? .isSelected : [])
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
            if text.isEmpty && !inline { onClose() }
            return
        }
        let item = TaskItem(title: title, day: day, quest: quest)
        if inline && insertAtTop {
            var first = FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortIndex)])
            first.fetchLimit = 1
            item.sortIndex = ((try? context.fetch(first))?.first?.sortIndex ?? 0) - 1
        }
        context.insert(item)
        text = ""
        focused = true
    }
}
