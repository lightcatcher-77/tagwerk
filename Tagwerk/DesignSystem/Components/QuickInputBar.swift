import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#endif

/// Schnelleingabe (5.15) wie bei Quest: Titel tippen, die aktiven Quests werden gleich vorgeschlagen
/// (mit „#“ lässt sich danach suchen). Ohne Auswahl landet die Aufgabe in „Sonstiges“.
/// Nach der Quest kann optional ein Deliverable gewählt werden.
/// Enter legt die Aufgabe an und das Feld bleibt für die nächste offen.
/// `inline`: Feld mit gestricheltem Rand direkt in der Liste (Start, Plan-Spalten) und
/// Umschalter „Oben / Unten“ wie bei Quest; sonst schwebende Glas-Leiste (iPhone).
struct QuickInputBar: View {
    /// Tag für neue Aufgaben; nil = „Kein Datum“.
    var day: Date? = Day.today
    var inline = false
    var expandsInColumn = false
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
    @State private var highlighted = 0
    @AppStorage("insertAtTop") private var insertAtTop = true
    /// Per Kalender-Knopf gewählter Tag (nur schwebende Leiste); nil = `day`.
    @State private var pickedDay: Date?
    @State private var pickedSomeday = false
    @State private var showHabits = false
    @State private var showDayPicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var needsFullWidth = false
    @FocusState private var focused: Bool
    @State private var focusID = UUID()

    private var suggestionList: TaskSuggestions {
        TaskSuggestions(text: $text, quest: $quest, deliverable: $deliverable,
                        highlighted: $highlighted, focus: $focused, quests: quests, quickInput: true)
    }
    private var showsSuggestions: Bool { suggestionList.isVisible }
    private var title: String { suggestionList.titleForSubmission }
    private var expanded: Bool { expandsInColumn && (needsFullWidth || quest != nil) }
    private var targetDay: Date? { inline ? day : (pickedSomeday ? nil : (pickedDay ?? day)) }
    private var placeholder: String {
        if let placeholderText { return placeholderText }
        if expandsInColumn && !expanded { return "Aufgabe …" }
        if inline { return day == nil ? "Kein Datum …" : "Aufgabe hinzufügen …" }
        return day == nil ? "Kein Datum … (# für Vision)" : "Aufgabe hinzufügen … (# für Vision)"
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if showsSuggestions && !inline && !dockedAboveKeyboard {
                suggestionList
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if inline {
                inlineField
                    .fixedSize(horizontal: false, vertical: expandsInColumn)
            } else {
                floatingField
                    .overlay(alignment: .bottom) {
                        if dockedAboveKeyboard && showsSuggestions {
                            suggestionList
                                .fixedSize(horizontal: false, vertical: true)
                                .offset(y: -(TW.Size.quickInputHeight + TW.Space.xs))
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
            }
            if showsSuggestions && inline {
                suggestionList
                    .transition(.opacity)
            }
        }
        .animation(TW.Motion.resolve(TW.Motion.standard, reduceMotion: reduceMotion), value: showsSuggestions)
        .animation(TW.Motion.resolve(TW.Motion.standard, reduceMotion: reduceMotion), value: expanded)
        .animation(TW.Motion.quick, value: expanded ? text : "")
        #if os(iOS)
        .toolbar {
            if inline && focused {
                KeyboardDoneToolbar { focused = false }
            }
        }
        #endif
        .onAppear {
            if quest == nil { quest = presetQuest }
            if !inline { focused = true }
        }
        .onChange(of: presetQuest?.persistentModelID) { _, _ in
            quest = presetQuest
            deliverable = nil
        }
        .onChange(of: focused) { _, isFocused in
            if isFocused { app.focusedTaskInput = focusID }
            else {
                if app.focusedTaskInput == focusID { app.focusedTaskInput = nil }
                // Die schwebende Eingabe gehört zum Tastaturmodus. Sobald der
                // Fokus verloren geht, wird sie geschlossen und die Dock-Buttons
                // werden wieder eingeblendet.
                if !inline && !showDayPicker && !showHabits { onClose() }
            }
        }
        .onChange(of: showHabits) { _, isOpen in
            if !isOpen && app.showQuickInput { focused = true }
        }
        .onChange(of: showDayPicker) { _, isOpen in
            if !isOpen { focused = true }
        }
        .onDisappear {
            if app.focusedTaskInput == focusID { app.focusedTaskInput = nil }
        }
    }

    private var textField: some View {
        TextField(placeholder, text: $text, axis: expandsInColumn ? .vertical : .horizontal)
            .font(.twTask)
            .lineLimit(1...(expanded ? 5 : 1))
            .fixedSize(horizontal: false, vertical: expandsInColumn)
            .textFieldStyle(.plain)
            .focused($focused)
            .taskSuggestionTab(suggestionList)
            .onSubmit(submit)
            .onChange(of: text) { _, value in
                guard expandsInColumn, value.contains("\n") else { return }
                text = value.replacingOccurrences(of: "\n", with: " ")
                if value.hasSuffix("\n") { submit() }
            }
            .submitLabel(.done)
            #if os(macOS)
            .onChange(of: focused) { _, isFocused in
                guard isFocused else { return }
                DispatchQueue.main.async {
                    guard focused, let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { return }
                    editor.drawsBackground = false
                }
            }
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
                QuestChip(name: deliverable.map { "\(quest.compactName) · \($0.name)" } ?? quest.compactName, color: quest.color)
            }
            .twPlainButtonStyle()
            .accessibilityHint("Entfernt die Vision")
        }
    }

    private var habitSwitch: some View {
        Button {
            showHabits = true
            focused = false
        } label: {
            Image(systemName: Icon.habit)
                .font(.twMeta.weight(.semibold))
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .foregroundStyle(Color.twAccentText)
        .accessibilityLabel("Zu Habit wechseln")
        .popover(isPresented: $showHabits) {
            VStack(spacing: 0) {
                ZStack {
                    Text("Habits").font(.twTitle)
                    HStack {
                        Button { showHabits = false } label: {
                            Label("Aufgabe", systemImage: "chevron.left")
                                .font(.twMeta.weight(.semibold))
                                .frame(minHeight: TW.Size.tapTarget)
                        }
                        .twPlainButtonStyle()
                        .foregroundStyle(Color.twAccentText)
                        Spacer()
                    }
                }
                .padding(.horizontal, TW.Space.m)
                .padding(.top, TW.Space.s)
                HabitPanel(mode: app.section == .plan ? .week : .today) {
                    showHabits = false
                    onClose()
                }
            }
            #if os(iOS)
            .presentationDetents([.fraction(0.76), .large])
            .presentationDragIndicator(.visible)
            #endif
        }
    }

    private var floatingField: some View {
        HStack(spacing: TW.Space.xs) {
            if !dockedAboveKeyboard && text.isEmpty { habitSwitch }
            questChip
            textField
            if !dockedAboveKeyboard { dayButton }
            Button(action: submit) {
                Image(systemName: Icon.send)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.twOnAccent)
                    .frame(width: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.sendButton,
                           height: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.sendButton)
                    .background(Color.twAccent, in: Circle())   // solide, kein Glas auf der Glas-Leiste
            }
            .twPlainButtonStyle(in: Circle())
            .disabled(title.isEmpty)
            .accessibilityLabel("Anlegen")
            Button(action: cancel) {
                Image(systemName: Icon.close)
                    .font(dockedAboveKeyboard ? .twMeta.weight(.semibold) : .footnote.weight(.semibold))
                    .frame(width: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.tapTarget,
                           height: dockedAboveKeyboard ? TW.Size.tapTarget + TW.Space.s : TW.Size.tapTarget)
                    .background(dockedAboveKeyboard ? Color.twSurface2 : Color.clear, in: Circle())
            }
            .twPlainButtonStyle(in: Circle())
            .foregroundStyle(Color.twTextSecondary)
            .accessibilityLabel("Schließen")
        }
        .padding(.leading, TW.Space.m)
        .frame(minHeight: TW.Size.quickInputHeight)
        .twGlass()
    }

    /// Tag wählen, an dem die Aufgabe angelegt wird (Standard: `day`, auf Start heute).
    private var dayButton: some View {
        let chosen = Binding(get: { targetDay ?? Day.today }, set: { pickedDay = $0; pickedSomeday = false })
        return Button { showDayPicker = true } label: {
            Image(systemName: Icon.week)
                .font(.body.weight(.semibold))
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
        }
        .twPlainButtonStyle()
        .foregroundStyle(pickedDay == nil && !pickedSomeday ? Color.twTextSecondary : Color.twAccentText)
        .accessibilityLabel("Tag wählen")
        .accessibilityValue(targetDay.map { $0.formatted(.dateTime.weekday().day().month()) } ?? "Kein Datum")
        .popover(isPresented: $showDayPicker) {
            TWDatePopover(selection: chosen, onSomeday: {
                pickedDay = nil
                pickedSomeday = true
                showDayPicker = false
            }, isSomeday: targetDay == nil) { showDayPicker = false }
                .presentationCompactAdaptation(.popover)
        }
    }

    private var inlineField: some View {
        let layout = expanded
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: TW.Space.xs))
        return layout {
            if !expandsInColumn || deliverable != nil {
                questChip.padding(.top, expanded ? TW.Space.xs : 0)
            }
            textField
                .padding(.top, expanded ? TW.Space.xs : 0)
                .padding(.trailing, expanded ? TW.Space.xs : 0)
            HStack(spacing: TW.Space.xs) {
                if expanded {
                    if quest != nil && deliverable == nil {
                        questChip.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                inlineActions
            }
        }
        .background {
            if expandsInColumn {
                // Die schmale Ausgangsbreite bleibt auch im ausgeklappten Zustand der Maßstab.
                GeometryReader { bounds in
                    let controls = TW.Size.tapTarget * 2 + TW.Size.chipSmall + TW.Space.xs * 2
                    Text(text).font(.twTask).fixedSize().hidden()
                        .onGeometryChange(for: Bool.self) { size in
                            size.size.width + TW.Space.xs >= bounds.size.width - controls
                        } action: { needsFullWidth = $0 }
                }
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

    @ViewBuilder private var inlineActions: some View {
        HStack(spacing: 0) {
            insertButton(top: true)
            insertButton(top: false)
        }
        .background(Color.twSurface2.opacity(0.5), in: RoundedRectangle.tw(TW.Radius.xs))
        Button(action: submit) {   // wie Enter, wichtig fürs iPhone
            Image(systemName: Icon.add)
                .font(.twCaption.weight(.semibold))
                .foregroundStyle(Color.twOnAccent)
                .frame(width: TW.Size.chipSmall, height: TW.Size.chipSmall)
                .background(Color.twAccent, in: Circle())
        }
        .twPlainButtonStyle(in: Circle())
        .disabled(title.isEmpty)
        .help("Anlegen")
        .accessibilityLabel("Anlegen")
    }

    /// Umschalter wie Quests „Oben / Unten“: legt fest, wo Enter die neue Aufgabe einfügt.
    private func insertButton(top: Bool) -> some View {
        let selected = insertAtTop == top
        return Button { insertAtTop = top } label: {
            Image(systemName: top ? Icon.insertTop : Icon.insertBottom)
                .font(.twCaption)
                .frame(width: TW.Size.chipSmall, height: TW.Size.chipSmall)
                .background(selected ? (DesignStyle.current == .obsidian ? Color.twAccent : Color.twSurface2) : Color.clear, in: RoundedRectangle.tw(TW.Radius.xs))
                .foregroundStyle(selected ? (DesignStyle.current == .obsidian ? Color.twOnAccent : Color.twTextPrimary) : Color.twTextSecondary)
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .help(top ? "Oben einfügen" : "Unten einfügen")
        .accessibilityLabel(top ? "Oben einfügen" : "Unten einfügen")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func submit() {
        if suggestionList.confirmHighlighted() { return }
        guard !title.isEmpty else {
            if text.isEmpty && !inline { onClose() }
            return
        }
        let item = suggestionList.makeTask(day: targetDay, in: context)
        if inline {
            var edge = FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortIndex, order: insertAtTop ? .forward : .reverse)])
            edge.fetchLimit = 1
            let index = (try? context.fetch(edge))?.first?.sortIndex ?? 0
            item.sortIndex = index + (insertAtTop ? -1 : 1)
        }
        context.insert(item)
        quest = item.quest
        deliverable = item.deliverable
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

#if os(iOS)
struct KeyboardDoneToolbar: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Fertig", action: action)
                .buttonStyle(.glass)
                .padding(.bottom, TW.Space.xs)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
#endif
