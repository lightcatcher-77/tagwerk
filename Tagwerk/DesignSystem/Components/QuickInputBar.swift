import SwiftUI
import SwiftData

/// Schnelleingabe (5.15) wie bei Quest: Titel tippen, die aktiven Quests werden gleich vorgeschlagen
/// (mit „#“ lässt sich danach suchen). Ohne Auswahl landet die Aufgabe in „Sonstiges“.
/// Nach der Quest kann optional ein Deliverable gewählt werden.
/// Enter legt die Aufgabe an und das Feld bleibt für die nächste offen.
/// `inline`: Feld mit gestricheltem Rand direkt in der Liste (Start, Plan-Spalten) und
/// Umschalter „Oben / Unten“ wie bei Quest; sonst schwebende Glas-Leiste (iPhone).
struct QuickInputBar: View {
    /// Tag für neue Aufgaben; nil = „Irgendwann“.
    var day: Date? = Day.today
    var inline = false
    /// Überschreibt den Platzhalter für kontextuelle Eingaben, etwa in einem Plan-Tag.
    var placeholderText: String?
    /// Vorgewählte Quest (geöffnete Quest-Detailseite); per Chip abwählbar.
    var presetQuest: Quest?
    /// Tagesbezogene Eingabe im Plan nach dem Anlegen wieder schließen.
    var closeOnSubmit = false
    /// iPhone-Plan: Eingabe und Aktionen bilden eine feste Leiste unmittelbar über der Tastatur.
    var dockedAboveKeyboard = false
    var onClose: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @State private var text = ""
    @State private var quest: Quest?
    @State private var deliverable: Deliverable?
    @State private var insertAtTop = true
    /// Per Kalender-Knopf gewählter Tag (nur schwebende Leiste); nil = `day`.
    @State private var pickedDay: Date?
    @State private var showDayPicker = false
    @FocusState private var focused: Bool
    @State private var focusID = UUID()

    /// Text nach dem letzten „#“, solange eine Quest gesucht wird.
    private var questQuery: String? {
        guard let range = text.range(of: "#", options: .backwards) else { return nil }
        return String(text[range.upperBound...])
    }
    private var suggestions: [Quest] {
        let query = questQuery?.trimmingCharacters(in: .whitespaces) ?? ""
        return query.isEmpty ? quests : quests.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }
    /// Quests vorschlagen: nach „#“ oder sobald ein Titel ohne Quest getippt wird.
    private var showsQuestList: Bool {
        questQuery != nil || (quest == nil && !title.isEmpty && !quests.isEmpty)
    }
    /// Deliverables der gewählten Quest, solange noch keines gewählt ist.
    private var deliverableOptions: [Deliverable] {
        guard let quest, deliverable == nil, questQuery == nil, !title.isEmpty else { return [] }
        return quest.sortedDeliverables
    }
    private var targetDay: Date? { inline ? day : (pickedDay ?? day) }
    private var showsFieldActions: Bool {
        #if os(iOS)
        dockedAboveKeyboard || !focused
        #else
        true
        #endif
    }
    private var showsSuggestions: Bool { showsQuestList || !deliverableOptions.isEmpty }
    private var title: String {
        let base = questQuery != nil ? String(text[..<(text.range(of: "#", options: .backwards)?.lowerBound ?? text.endIndex)]) : text
        return base.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var placeholder: String {
        if let placeholderText { return placeholderText }
        if inline { return day == nil ? "Irgendwann …" : "Aufgabe hinzufügen …" }
        return day == nil ? "Irgendwann … (# für Quest)" : "Aufgabe hinzufügen … (# für Quest)"
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if showsSuggestions && !inline {
                suggestionList
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if inline { inlineField } else { floatingField }
            if showsSuggestions && inline {
                suggestionList
                    .transition(.opacity)
            }
        }
        .animation(TW.Motion.standard, value: showsSuggestions)
        .onAppear {
            if quest == nil { quest = presetQuest }
            if !inline { focused = true }
        }
        .onChange(of: focused) { _, isFocused in
            if isFocused { app.focusedTaskInput = focusID }
            else {
                if app.focusedTaskInput == focusID { app.focusedTaskInput = nil }
                // Die schwebende Eingabe gehört zum Tastaturmodus. Sobald der
                // Fokus verloren geht, wird sie geschlossen und die Dock-Buttons
                // werden wieder eingeblendet.
                if !inline { onClose() }
            }
        }
        .onDisappear {
            if app.focusedTaskInput == focusID { app.focusedTaskInput = nil }
        }
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .keyboard) {
                if focused && !dockedAboveKeyboard {
                    HStack(spacing: TW.Space.xs) {
                        Spacer(minLength: 0)
                        Button(action: cancel) {
                            Image(systemName: Icon.close)
                                .font(.twMeta.weight(.semibold))
                                .foregroundStyle(Color.twTextPrimary)
                                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                                .background(Color.twSurface2, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Eingabe verwerfen")
                        Button(action: submit) {
                            Image(systemName: inline ? Icon.done : Icon.send)
                                .font(.twMeta.weight(.semibold))
                                .foregroundStyle(Color.twOnAccent)
                                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                                .background(Color.twAccent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(title.isEmpty)
                        .opacity(title.isEmpty ? 0.45 : 1)
                        .accessibilityLabel("Aufgabe speichern")
                    }
                    .padding(.bottom, TW.Space.s)
                }
            }
        }
        #endif
    }

    private var textField: some View {
        TextField(placeholder, text: $text)
            .font(.twTask)
            .lineLimit(1)
            .textFieldStyle(.plain)
            .focused($focused)
            .onSubmit(submit)
            .submitLabel(.done)
            #if os(macOS)
            .onExitCommand {   // Esc löst den Fokus, damit Einzeltasten wieder wirken; die schwebende Leiste schließt
                focused = false
                if !inline { onClose() }
            }
            #endif
    }

    @ViewBuilder private var questChip: some View {
        if let quest {
            Button {
                self.quest = nil
                deliverable = nil
            } label: {
                QuestChip(name: deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name, color: quest.color)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Entfernt die Quest")
        }
    }

    private var floatingField: some View {
        HStack(spacing: TW.Space.xs) {
            questChip
            textField
            if !dockedAboveKeyboard { dayButton }
            if showsFieldActions {
                Button(action: submit) {
                    Image(systemName: Icon.send)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.sendButton,
                               height: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.sendButton)
                        .background(Color.twAccent, in: Circle())   // solide, kein Glas auf der Glas-Leiste
                }
                .buttonStyle(.plain)
                .disabled(title.isEmpty)
                .accessibilityLabel("Anlegen")
                Button(action: cancel) {
                    Image(systemName: Icon.close)
                        .font(dockedAboveKeyboard ? .twMeta.weight(.semibold) : .footnote.weight(.semibold))
                        .frame(width: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.tapTarget,
                               height: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.tapTarget)
                        .background(dockedAboveKeyboard ? Color.twSurface2 : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.twTextSecondary)
                .accessibilityLabel("Schließen")
            }
        }
        .padding(.leading, TW.Space.m)
        .frame(minHeight: TW.Size.quickInputHeight)
        .twGlass()
    }

    /// Tag wählen, an dem die Aufgabe angelegt wird (Standard: `day`, auf Start heute).
    private var dayButton: some View {
        let chosen = Binding(get: { targetDay ?? Day.today }, set: { pickedDay = $0 })
        return Button { showDayPicker = true } label: {
            Image(systemName: Icon.week)
                .font(.body.weight(.semibold))
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
        }
        .buttonStyle(.plain)
        .foregroundStyle(pickedDay == nil ? Color.twTextSecondary : Color.twAccent)
        .accessibilityLabel("Tag wählen")
        .accessibilityValue(targetDay.map { $0.formatted(.dateTime.weekday().day().month()) } ?? "Irgendwann")
        .popover(isPresented: $showDayPicker) {
            TWDatePopover(selection: chosen) { showDayPicker = false }
                .presentationCompactAdaptation(.popover)
        }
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
            if showsFieldActions {
                Button(action: submit) {   // wie Enter, wichtig fürs iPhone
                    Image(systemName: Icon.add)
                        .font(.twCaption.weight(.semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: TW.Size.chipSmall, height: TW.Size.chipSmall)
                        .background(Color.twAccent, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(title.isEmpty)
                .help("Anlegen")
                .accessibilityLabel("Anlegen")
            }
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
            if !deliverableOptions.isEmpty {
                ForEach(deliverableOptions) { d in
                    Button { deliverable = d; focused = true } label: {
                        HStack(spacing: TW.Space.s) {
                            Circle().strokeBorder(d.quest?.color.color ?? Color.twTextSecondary, lineWidth: TW.Size.checkStroke)
                                .frame(width: TW.Size.suggestionDot, height: TW.Size.suggestionDot)
                            Text(d.name).font(.twTask)
                            Spacer()
                            Text("Deliverable").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                        }
                        .padding(.horizontal, TW.Space.s)
                        .frame(minHeight: TW.Size.tapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                hint(dockedAboveKeyboard ? "Ohne Auswahl: ohne Deliverable" : "Enter oder + ohne Auswahl: ohne Deliverable")
            } else {
                questSuggestions
                if questQuery == nil {
                    hint(dockedAboveKeyboard ? "Ohne Quest-Auswahl: Sonstiges" : "Enter oder + ohne Auswahl: Sonstiges")
                }
            }
        }
        .padding(TW.Space.dot)
        .twGlass(in: RoundedRectangle.tw(TW.Radius.panel))
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.twCaption)
            .foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TW.Space.s)
            .padding(.vertical, TW.Space.xxs)
    }

    @ViewBuilder private var questSuggestions: some View {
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

    private func choose(_ q: Quest) {
        quest = q
        deliverable = nil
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
        let item = TaskItem(title: title, day: targetDay, quest: quest, deliverable: deliverable)
        if inline && insertAtTop {
            var first = FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortIndex)])
            first.fetchLimit = 1
            item.sortIndex = ((try? context.fetch(first))?.first?.sortIndex ?? 0) - 1
        }
        context.insert(item)
        text = ""
        if closeOnSubmit {
            focused = false
            onClose()
        } else {
            focused = true
        }
    }

    private func cancel() {
        text = ""
        quest = nil
        deliverable = nil
        pickedDay = nil
        focused = false
        if !inline { onClose() }
    }
}
