import SwiftUI
import SwiftData

/// Dieselbe Auswahl für Schnelleingabe, Aufgabenformular und Kalender.
struct TaskSuggestions: View {
    @Binding var text: String
    @Binding var quest: Quest?
    @Binding var deliverable: Deliverable?
    /// Per Tab markierte Zeile der mit # oder / begonnenen Suche; Enter übernimmt sie.
    @Binding var highlighted: Int
    let focus: FocusState<Bool>.Binding
    let quests: [Quest]
    var quickInput = false

    @State private var height = TW.Size.tapTarget

    private var input: TaskInputQuery { TaskInputQuery(text, hasQuest: quest != nil) }
    var titleForSubmission: String { input.title }

    func makeTask(day: Date?, in context: ModelContext) -> TaskItem {
        input.makeTask(day: day, quest: quest, deliverable: deliverable, quests: quests, in: context)
    }

    private var showsQuests: Bool {
        if let kind = input.kind { return kind == .quest }
        return quickInput && quest == nil && !input.title.isEmpty
    }
    private var questOptions: [Quest] { input.matches(quests, by: \.name, alias: \.compactName) }
    private var deliverableOptions: [Deliverable] {
        guard deliverable == nil || input.kind == .deliverable else { return [] }
        var selected = quest
        if let name = input.questName {
            selected = Quest.named(name, in: quests)
        }
        return input.matches(selected?.sortedDeliverables ?? [], by: \.name)
    }

    var isVisible: Bool {
        guard focus.wrappedValue else { return false }
        if showsQuests { return input.kind == .quest || !quests.isEmpty }
        return input.kind == .deliverable || !deliverableOptions.isEmpty
    }

    private var optionNames: [String] { showsQuests ? questOptions.map(\.name) : deliverableOptions.map(\.name) }
    private var showsCreateRow: Bool {
        guard !input.query.isEmpty else { return false }
        if showsQuests { return Quest.named(input.query, in: quests) == nil }
        return optionNames.first?.localizedCaseInsensitiveCompare(input.query) != .orderedSame
    }
    /// Nur die mit # oder / begonnene Suche ist per Tastatur bedienbar, nie die Folgeliste.
    private var rowCount: Int {
        guard isVisible, input.kind != nil else { return 0 }
        return optionNames.count + (showsCreateRow ? 1 : 0)
    }
    private var highlightedRow: Int? { rowCount > 0 ? min(highlighted, rowCount - 1) : nil }

    /// Tab wechselt zur nächsten Zeile und springt am Ende wieder nach oben.
    fileprivate func highlightNext() -> KeyPress.Result {
        guard let row = highlightedRow else { return .ignored }
        highlighted = (row + 1) % rowCount
        return .handled
    }

    /// Enter übernimmt die markierte Zeile. false: keine Suche offen, Enter speichert wie gewohnt.
    func confirmHighlighted() -> Bool {
        guard let row = highlightedRow else { return false }
        if showsQuests, row < questOptions.count { choose(questOptions[row]) }
        else if !showsQuests, row < deliverableOptions.count { choose(deliverableOptions[row]) }
        else { chooseNew() }
        return true
    }

    private func choose(_ item: Quest) {
        finishSelection()
        quest = item
        deliverable = nil
    }

    private func choose(_ item: Deliverable) {
        if let name = input.questName { quest = Quest.namedOrNew(name, in: quests) }
        deliverable = item
        finishSelection()
    }

    private func chooseNew() {
        if input.kind == .quest {
            choose(Quest.namedOrNew(input.query, in: quests))
        } else {
            // Die Beziehung erst beim Speichern setzen, damit SwiftData den Entwurf
            // nicht schon über die bestehende Quest in den Kontext übernimmt.
            choose(Deliverable(name: input.query, quest: nil))
        }
    }

    private func finishSelection() {
        let title = input.title
        text = title.isEmpty ? "" : title + " "
        highlighted = 0
        focus.wrappedValue = true
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if showsQuests {
                        questRows
                    } else {
                        deliverableRows
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .id(input.kind)
            .id(input.query)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(height, TW.Size.tapTarget * 4))
            .onChange(of: highlightedRow) { _, row in
                if let row { proxy.scrollTo(row) }
            }
        }
        .padding(TW.Space.dot)
        .twGlass(in: RoundedRectangle.tw(TW.Radius.panel))
        .onChange(of: input.query) { highlighted = 0 }
        .onChange(of: input.kind) { highlighted = 0 }
    }

    @ViewBuilder private var questRows: some View {
        let options = questOptions
        ForEach(Array(options.enumerated()), id: \.element.id) { index, q in
            Button { choose(q) } label: {
                row(q.compactName, type: "Quest", index: index) {
                    Circle().fill(q.color.color)
                }
            }
            .twPlainButtonStyle()
        }
        if showsCreateRow {
            createRow("Neue Quest „\(input.query)“ anlegen", index: options.count)
        } else if options.isEmpty {
            hint("Keine passende Quest")
        } else if input.kind == nil {
            hint("Ohne Auswahl landet die Aufgabe in Sonstiges.")
        }
    }

    @ViewBuilder private var deliverableRows: some View {
        let options = deliverableOptions
        ForEach(Array(options.enumerated()), id: \.element.id) { index, d in
            Button { choose(d) } label: {
                row(d.name, type: "Deliverable", index: index) {
                    Circle().strokeBorder(d.quest?.color.color ?? Color.twTextSecondary, lineWidth: TW.Size.checkStroke)
                }
            }
            .twPlainButtonStyle()
        }
        if showsCreateRow {
            createRow("Neues Deliverable „\(input.query)“ anlegen", index: options.count)
        } else if options.isEmpty {
            hint("Nach / den Namen des neuen Deliverables eingeben.")
        } else if input.kind == nil {
            hint("Mit / filtern oder ohne Deliverable fortfahren.")
        }
    }

    private func createRow(_ label: String, index: Int) -> some View {
        Button(action: chooseNew) {
            row(label, type: "", index: index) {
                Image(systemName: Icon.add).foregroundStyle(Color.twAccentText)
            }
        }
        .twPlainButtonStyle()
    }

    private func row(_ name: String, type: String, index: Int, @ViewBuilder icon: () -> some View) -> some View {
        let isHighlighted = index == highlightedRow
        return HStack(spacing: TW.Space.s) {
            icon().frame(width: TW.Size.suggestionDot, height: TW.Size.suggestionDot)
            Text(name).font(.twTask).layoutPriority(1)
            Spacer(minLength: 0)
            Text(type).font(.twMeta).lineLimit(1).foregroundStyle(Color.twTextSecondary)
        }
        .padding(.horizontal, TW.Space.s)
        .frame(minHeight: TW.Size.tapTarget)
        .background(isHighlighted ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.s))
        .contentShape(Rectangle())
        .id(index)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.twCaption)
            .foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TW.Space.s)
            .padding(.vertical, TW.Space.xxs)
    }
}

private extension Quest {
    static func named(_ name: String, in quests: [Quest]) -> Quest? {
        quests.first { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
            ?? quests.first { $0.compactName.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }

    static func namedOrNew(_ name: String, in quests: [Quest]) -> Quest {
        named(name, in: quests)
            ?? Quest(name: name, color: QuestColor.suggestion(used: quests.map(\.color)))
    }
}

extension TaskInputQuery {
    /// Enter und Sichern übernehmen auch Namen, die noch nicht per Tab bestätigt wurden.
    func makeTask(day: Date?, quest: Quest?, deliverable: Deliverable?, quests: [Quest],
                  in context: ModelContext) -> TaskItem {
        var selected = quest
        if let questName {
            selected = Quest.namedOrNew(questName, in: quests)
        } else if let quest, quest.modelContext == nil {
            selected = quests.first { $0.name.localizedCaseInsensitiveCompare(quest.name) == .orderedSame } ?? quest
        }
        if let selected, selected.modelContext == nil { context.insert(selected) }

        var target = questName == nil ? deliverable : nil
        let draftName = target?.modelContext == nil ? target?.name : nil
        let name = kind == .deliverable && !query.isEmpty ? query : draftName
        if let selected, let name {
            target = selected.sortedDeliverables.first { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
                ?? Deliverable(name: name, quest: selected)
            if let target, target.modelContext == nil { context.insert(target) }
        }
        return TaskItem(title: title, day: day, quest: selected, deliverable: target)
    }
}

extension View {
    func taskSuggestionTab(_ suggestions: TaskSuggestions?) -> some View {
        onKeyPress(.tab, phases: .down) { press in
            guard press.modifiers.isEmpty, let suggestions else { return .ignored }
            return suggestions.highlightNext()
        }
        #if os(iOS)
        // Die iPad-Bildschirmtastatur fügt einen Tab direkt als Text ein.
        .onChange(of: suggestions?.text) { previous, current in
            guard let previous, current == previous + "\t", let suggestions,
                  suggestions.highlightNext() == .handled else { return }
            suggestions.text = previous
        }
        #endif
    }
}
