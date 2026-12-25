import SwiftUI
import SwiftData

/// Logbuch (6.5): alle Zeiteinträge, nach Tag gruppiert.
struct LogbookView: View {
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }, sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @Environment(\.modelContext) private var context
    @State private var showManual = false
    @State private var editing: TimeEntry?
    @Environment(ToastCenter.self) private var toasts

    private struct DayGroup: Identifiable {
        let day: Date
        let entries: [TimeEntry]
        var id: Date { day }
    }

    private var days: [DayGroup] {
        let groups = Dictionary(grouping: entries) { Day.label(for: $0.start) }
        return groups.keys.sorted(by: >).map { DayGroup(day: $0, entries: groups[$0] ?? []) }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                EmptyStateView(symbol: Icon.logbook, title: "Noch keine Zeit erfasst",
                               message: "Starte einen Timer an einer Aufgabe.")
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            ForEach(days) { group in
                Section {
                    ForEach(group.entries) { entry in
                        Button { editing = entry } label: { LogRow(entry: entry) }
                            .twPlainButtonStyle()
                            .accessibilityHint("Zeiteintrag bearbeiten")
                            .swipeActions {
                                Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                                    TaskActions.deleteEntry(entry, context: context, toasts: toasts)
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                                      bottom: TW.Space.rowGap, trailing: TW.Space.m))
                    }
                } header: {
                    SectionHeader(title: TWFormat.dayTitle(group.day),
                                  trailing: TWFormat.duration(group.entries.reduce(0) { $0 + $1.duration }))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.twBackground)
        .navigationTitle("Logbuch")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Arbeit erfassen", systemImage: Icon.add) { showManual = true }
            }
        }
        .sheet(isPresented: $showManual) { ManualEntrySheet() }
        .sheet(item: $editing) { ManualEntrySheet(entry: $0) }
    }
}

/// Logbuch-Zeile: Farbbalken · Uhrzeit · Aufgabe · Dauer.
struct LogRow: View {
    let entry: TimeEntry

    var body: some View {
        HStack(spacing: TW.Space.s) {
            Capsule()
                .fill(entry.task?.quest?.color.color ?? Color.twTextSecondary)
                .frame(width: TW.Size.logColorBar, height: TW.Size.logColorBarHeight)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(TWFormat.clock(entry.start))–\(TWFormat.clock(entry.end))")
                    .font(.twMeta).monospacedDigit()
                    .foregroundStyle(Color.twTextSecondary)
                Text(entry.task?.title ?? "Gelöschte Aufgabe").font(.twTask).lineLimit(1)
            }
            Spacer()
            if entry.isPomodoro {
                Image(systemName: Icon.focus).font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
            Text(TWFormat.duration(entry.duration)).font(.twMeta).monospacedDigit()
        }
        .padding(.horizontal, TW.Space.m)
        .padding(.vertical, TW.Space.xs)
        .frame(minHeight: TW.Size.logRowMinHeight)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .twCardLift(TW.Radius.m)
        .accessibilityElement(children: .combine)
    }
}

/// Arbeit nachträglich erfassen (wie Quests „Arbeit erfassen“) oder eine Timebox für eine Quest planen.
/// Aufbau wie das Aufgabenfenster: Kopfzeile, großer Titel, Kapseln, Zeitkarte, Leiste unten.
/// Oben der Schalter Aufgabe | Quest wie „Ereignis | Erinnerung“ in Apples Kalender; er gilt auch beim
/// Bearbeiten und wandelt einen Eintrag nachträglich in eine Timebox um und umgekehrt.
/// Vergangene Aufgaben-Zeit wird erfasst; zukünftige Aufgaben-Zeit wird als Plan-Block gespeichert.
struct ManualEntrySheet: View {
    enum Kind: Hashable { case task, quest }
    /// Aufgeklappte Auswahl: unter dem Titel (Aufgabe bzw. Quest) oder unter den Kapseln.
    private enum Choice { case title, quest, deliverable }
    private enum TimeField { case start, end }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    private let entry: TimeEntry?
    private let timebox: Timebox?
    private var limitsTasksToStartDay = false
    /// Wird nach dem Sichern eines neuen oder geänderten Blocks mit dessen Kennung aufgerufen
    /// (der Kalender lässt ihn dann ausgewählt, damit die Griffe sichtbar bleiben).
    private var savedHandler: ((PersistentIdentifier) -> Void)?

    func onSaved(_ action: @escaping (PersistentIdentifier) -> Void) -> Self {
        var copy = self
        copy.savedHandler = action
        return copy
    }
    @State private var kind: Kind
    @State private var task: TaskItem?
    @State private var newTitle = ""
    @State private var deliverable: Deliverable?
    @State private var highlighted = 0
    @FocusState private var titleFocused: Bool
    @State private var creatingQuest = false
    @State private var showingTask = false
    @State private var choosing: Choice?
    @State private var editingTime: TimeField?
    @State private var showsDate = false
    @State private var detent = PresentationDetent.fraction(0.7)
    @State private var quest: Quest?
    @State private var start: Date
    @State private var end: Date

    /// Neuer Eintrag. Ohne Angabe die letzten 15 Minuten; der Kalender übergibt die lange gedrückte Uhrzeit.
    init(start: Date = .now.addingTimeInterval(-15 * 60), end: Date = .now, kind: Kind = .task,
         limitsTasksToStartDay: Bool = false) {
        entry = nil
        timebox = nil
        self.limitsTasksToStartDay = limitsTasksToStartDay
        _kind = State(initialValue: kind)
        _start = State(initialValue: start)
        // Aufzeichnungen enden spätestens jetzt.
        _end = State(initialValue: kind == .task && start < .now ? min(end, .now) : end)
    }

    /// Zeit für eine bestimmte Aufgabe erfassen (Aufgabe auf einen vergangenen Tag gelegt).
    init(task: TaskItem, start: Date, end: Date) {
        entry = nil
        timebox = nil
        _kind = State(initialValue: .task)
        _task = State(initialValue: task)
        _quest = State(initialValue: task.quest)
        _start = State(initialValue: start)
        _end = State(initialValue: end)
    }

    init(entry: TimeEntry) {
        self.entry = entry
        timebox = nil
        _kind = State(initialValue: .task)
        _task = State(initialValue: entry.task)
        _quest = State(initialValue: entry.task?.quest)
        _start = State(initialValue: entry.start)
        _end = State(initialValue: entry.end)
    }

    init(timebox: Timebox) {
        entry = nil
        self.timebox = timebox
        // Plan-Block einer Aufgabe: bleibt eine Aufgabe, nur die Zeit lässt sich ändern.
        _kind = State(initialValue: timebox.task != nil ? .task : .quest)
        _task = State(initialValue: timebox.task)
        _quest = State(initialValue: timebox.quest)
        _start = State(initialValue: timebox.start)
        _end = State(initialValue: timebox.end)
    }

    private var isEditing: Bool { entry != nil || timebox != nil }
    private var plansTask: Bool { kind == .task && (timebox?.task != nil || (entry == nil && end > .now)) }

    private var suggestions: TaskSuggestions {
        TaskSuggestions(text: $newTitle, quest: $quest, deliverable: $deliverable,
                        highlighted: $highlighted, focus: $titleFocused, quests: quests)
    }

    private var canSave: Bool {
        guard end > start else { return false }
        switch kind {
        case .task:
            let validTime = plansTask || end <= .now || end == entry?.end
            return validTime && (task != nil || !suggestions.titleForSubmission.isEmpty)
        case .quest:
            return quest != nil
        }
    }

    /// Auswahl der Aufgaben; die des bearbeiteten Eintrags ist immer dabei.
    private var pickableTasks: [TaskItem] {
        let candidates = limitsTasksToStartDay ? tasks.filter {
            $0.day.map { Calendar.current.isDate($0, inSameDayAs: Day.label(for: start)) } == true
        } : Array(tasks.filter { $0.habit == nil }.prefix(40))   // Habit-Erledigungen verdrängten sonst die Aufgaben
        if let task, !candidates.contains(task) { return candidates + [task] }
        return candidates
    }

    /// Quest des Eintrags; bei einer bestehenden Aufgabe deren Quest.
    private var shownQuest: Quest? { kind == .task && task != nil ? task?.quest : quest }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: TW.Space.focusStack) {
                    titleArea
                    chips
                    timeCard
                    if isEditing, kind == .task, task != nil {
                        Button("Aufgabe öffnen", systemImage: Icon.edit) { showingTask = true }
                            .twPlainButtonStyle(outset: TW.Space.xxs)
                            .font(.twBody).foregroundStyle(Color.twAccentText)
                            .frame(minHeight: TW.Size.tapTarget)
                    }
                }
                .padding(TW.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            bottomBar
        }
        .background(Color.twBackground)
        .sheet(isPresented: $showingTask) {
            if let task { TaskEditSheet(task: task) }
        }
        .sheet(isPresented: $creatingQuest) {
            NewQuestSheet(onCreate: { quest = $0 })
        }
        .onAppear(perform: preselectQuest)
        .onChange(of: kind) {
            if let quest, quest.modelContext == nil { self.quest = nil }
            deliverable = nil
            choosing = nil
            preselectQuest()
        }
        .onChange(of: start) {
            if limitsTasksToStartDay, let task,
               task.day.map({ Calendar.current.isDate($0, inSameDayAs: Day.label(for: start)) }) != true {
                self.task = nil
            }
        }
        .presentationDetents([.fraction(0.7), .large], selection: $detent)
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }

    private var header: some View {
        HStack(spacing: TW.Space.l) {
            kindTab("Aufgabe", .task)
            kindTab("Quest", .quest)
            Spacer()
            Button("Schließen", systemImage: Icon.close) { dismiss() }
                .labelStyle(.iconOnly).twPlainButtonStyle(outset: TW.Space.xxs)
                .foregroundStyle(Color.twTextSecondary)
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, TW.Space.l)
        .padding(.vertical, TW.Space.xs)
        .background(Color.twSurface1)
    }

    private func kindTab(_ title: String, _ value: Kind) -> some View {
        Button { kind = value } label: {
            Text(title).font(.twPillTitle)
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(kind == value ? Color.twTextPrimary : Color.twTextSecondary)
                .frame(minHeight: TW.Size.tapTarget)
                .overlay(alignment: .bottom) {
                    if kind == value {
                        Capsule().fill(Color.twAccent).frame(height: TW.Size.ringMinStroke)
                    }
                }
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityAddTraits(kind == value ? .isSelected : [])
    }

    @ViewBuilder private var titleArea: some View {
        if kind == .quest && quests.isEmpty {
            Button("Neue Quest", systemImage: Icon.add) { creatingQuest = true }
                .twPlainButtonStyle(outset: TW.Space.xxs)
                .font(.twBody).foregroundStyle(Color.twAccentText)
                .frame(minHeight: TW.Size.tapTarget)
        } else {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                HStack(spacing: TW.Space.s) {
                    Capsule().fill(shownQuest?.color.color ?? Color.twTextSecondary)
                        .frame(width: TW.Size.logColorBar)
                    if kind == .task && task == nil {
                        TextField(plansTask ? "Was steht an?" : "Was war es?", text: $newTitle)
                            .textFieldStyle(.plain).font(.twLargeTitle)
                            .focused($titleFocused)
                            .taskSuggestionTab(suggestions)
                            .onSubmit {
                                if suggestions.confirmHighlighted() { return }
                                #if os(macOS)
                                if canSave { save() }   // Das Textfeld fängt Return ab, „Sichern“ bekäme es nicht.
                                #endif
                            }
                        Button { toggle(.title) } label: {
                            disclosure.frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                                .contentShape(Rectangle())
                        }
                        .twPlainButtonStyle()
                        .accessibilityLabel("Vorhandene Aufgabe wählen")
                    } else {
                        Button { toggle(.title) } label: {
                            HStack(spacing: TW.Space.s) {
                                Text(kind == .quest ? quest?.name ?? "Quest wählen" : task?.title ?? "")
                                    .font(.twLargeTitle).foregroundStyle(Color.twTextPrimary)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                disclosure
                            }
                            .contentShape(Rectangle())
                        }
                        .twPlainButtonStyle()
                        .accessibilityHint(kind == .quest ? "Andere Quest wählen" : "Andere Aufgabe wählen")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if kind == .task, task == nil, suggestions.isVisible { suggestions }
                if choosing == .title {
                    optionList {
                        if kind == .quest {
                            questOptions
                        } else {
                            Button {
                                task = nil
                                choosing = nil
                                titleFocused = true
                            } label: {
                                Label("Neue Aufgabe", systemImage: Icon.add)
                                    .font(.twBody).foregroundStyle(Color.twAccentText)
                                    .padding(.horizontal, TW.Space.s)
                                    .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .twPlainButtonStyle()
                            ForEach(pickableTasks) { t in
                                option(t.title, color: t.quest?.color.color, selected: task == t) { task = t }
                            }
                        }
                    }
                }
            }
        }
    }

    private var disclosure: some View {
        Image(systemName: Icon.disclosure).foregroundStyle(Color.twTextSecondary)
    }

    @ViewBuilder private var chips: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: TW.Space.xs) { questChip; deliverableChip; dayChip }
                VStack(alignment: .leading, spacing: TW.Space.xs) { questChip; deliverableChip; dayChip }
            }
            if choosing == .quest {
                optionList {
                    option("Sonstiges", color: nil, selected: quest == nil) { selectQuest(nil) }
                    if let quest, quest.modelContext == nil {
                        option(quest.name, color: quest.color.color, selected: true) {}
                    }
                    questOptions
                }
            }
            if choosing == .deliverable, let quest {
                optionList {
                    option("Kein Deliverable", color: nil, selected: deliverable == nil) { deliverable = nil }
                    if let deliverable, deliverable.modelContext == nil {
                        option(deliverable.name, color: quest.color.color, selected: true) {}
                    }
                    ForEach(quest.sortedDeliverables) { d in
                        option(d.name, color: quest.color.color, selected: deliverable == d) { deliverable = d }
                    }
                }
            }
        }
    }

    /// Bei einer bestehenden Aufgabe nur Anzeige, bei einer neuen wählbar.
    @ViewBuilder private var questChip: some View {
        if kind == .task {
            let label = HStack(spacing: TW.Space.dot) {
                Circle().fill(shownQuest?.color.color ?? Color.twTextSecondary)
                    .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(shownQuest?.name ?? "Sonstiges").lineLimit(1)
                if task == nil { disclosure.font(.twCaption) }
            }
            .taskChip()
            if task == nil {
                Button { toggle(.quest) } label: { label }.twPlainButtonStyle(in: Capsule())
            } else {
                label
            }
        }
    }

    @ViewBuilder private var deliverableChip: some View {
        if kind == .task, task == nil, let quest, deliverable != nil || !quest.sortedDeliverables.isEmpty {
            Button { toggle(.deliverable) } label: {
                HStack(spacing: TW.Space.dot) {
                    Text(deliverable?.name ?? "Deliverable").lineLimit(1)
                    disclosure.font(.twCaption)
                }
                .taskChip()
            }
            .twPlainButtonStyle(in: Capsule())
        }
    }

    private var dayChip: some View {
        Button { showsDate = true } label: {
            Label(TWFormat.shortDay(start), systemImage: Icon.week).taskChip()
        }
        .twPlainButtonStyle(in: Capsule())
        .popover(isPresented: $showsDate) {
            TWDatePopover(selection: Binding(get: { start }, set: moveToDay), onPick: { showsDate = false })
                .presentationCompactAdaptation(.popover)
        }
    }

    private var questOptions: some View {
        ForEach(quests) { q in
            option(q.name, color: q.color.color, selected: quest == q) { selectQuest(q) }
        }
    }

    private func optionList(@ViewBuilder content: () -> some View) -> some View {
        LazyVStack(spacing: 0, content: content)
            .padding(TW.Space.dot)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.field))
    }

    private func option(_ name: String, color: Color?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            choosing = nil
        } label: {
            HStack(spacing: TW.Space.s) {
                Circle().fill(color ?? Color.twTextSecondary)
                    .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(name).font(.twBody).foregroundStyle(Color.twTextPrimary).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, TW.Space.s)
            .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget, alignment: .leading)
            .background(selected ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.s))
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func toggle(_ choice: Choice) {
        withAnimation(reduceMotion ? nil : TW.Motion.quick) {
            choosing = choosing == choice ? nil : choice
            editingTime = nil
        }
    }

    private func selectQuest(_ selected: Quest?) {
        quest = selected
        deliverable = nil
        if kind == .task { titleFocused = true }
    }

    private var timeCard: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    timeButton("Beginn", start, .start)
                    Image(systemName: "arrow.right").foregroundStyle(Color.twTextSecondary)
                        .accessibilityHidden(true)
                    timeButton("Ende", end, .end)
                }
                .padding(TW.Space.dot)
                if let editingTime {
                    DatePicker(editingTime == .start ? "Beginn" : "Ende",
                               selection: editingTime == .start ? Binding(get: { start }, set: setStart)
                                                                : Binding(get: { end }, set: { end = resolvedEnd($0) }),
                               displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        #if os(iOS)
                        .datePickerStyle(.wheel)
                        #else
                        .datePickerStyle(.stepperField)
                        .padding(.vertical, TW.Space.s)
                        #endif
                        .id(editingTime)
                }
                Divider().padding(.horizontal, TW.Space.m)
                HStack {
                    Text(kind == .quest || plansTask ? "Geplant" : "Erfasst")
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    Spacer()
                    Text(end > start ? TWFormat.duration(TWFormat.span(from: start, to: end)) : "–")
                        .font(.twPillTitle).monospacedDigit()
                }
                .padding(.horizontal, TW.Space.m)
                .padding(.vertical, TW.Space.s)
                .accessibilityElement(children: .combine)
            }
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.card))
            if end <= start {
                Text("Das Ende muss nach dem Beginn liegen.")
                    .font(.twMeta).foregroundStyle(Color.twDanger)
            } else if kind == .task && entry != nil && end > .now && end != entry?.end {
                Text("Erfasste Aufgaben-Zeit reicht nur bis jetzt.")
                    .font(.twMeta).foregroundStyle(Color.twDanger)
            }
        }
    }

    private func timeButton(_ title: String, _ date: Date, _ field: TimeField) -> some View {
        let isOpen = editingTime == field
        return Button {
            titleFocused = false
            withAnimation(reduceMotion ? nil : TW.Motion.quick) {
                editingTime = isOpen ? nil : field
                choosing = nil
            }
            if !isOpen { detent = .large }   // sonst ist das Zeit-Rad unten abgeschnitten
        } label: {
            VStack(alignment: field == .start ? .leading : .trailing, spacing: 0) {
                Text(field == .end && !Calendar.current.isDate(start, inSameDayAs: end)
                     ? "\(title) \(TWFormat.shortDay(end))" : title)
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                Text(TWFormat.clock(date))
                    .twTimerHero(scale: 0.625)   // 40 pt
                    .foregroundStyle(isOpen ? Color.twAccentText : Color.twTextPrimary)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, TW.Space.s)
            .padding(.vertical, TW.Space.xs)
            .frame(maxWidth: .infinity, alignment: field == .start ? .leading : .trailing)
            .background(isOpen ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.field))
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle(in: RoundedRectangle.tw(TW.Radius.field))
        .accessibilityHint("Uhrzeit ändern")
    }

    private var bottomBar: some View {
        HStack(spacing: TW.Space.s) {
            if isEditing {
                Button("Entfernen", systemImage: Icon.delete, role: .destructive, action: remove)
                    .twPlainButtonStyle(outset: TW.Space.xxs)
                    .font(.twBody).foregroundStyle(Color.twDanger)
                    .frame(minHeight: TW.Size.tapTarget)
                    .accessibilityLabel(timebox != nil ? "Timebox entfernen" : "Zeiteintrag entfernen")
            }
            Button("Sichern", systemImage: Icon.done, action: save)
                .buttonStyle(.borderedProminent)
                .tint(.twAccent)
                .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.5)   // große Schrift: kleiner statt mitten im Wort getrennt
        .padding(.horizontal, TW.Space.l)
        .padding(.vertical, TW.Space.s)
        .background(Color.twSurface1)
    }

    /// Verschiebt Beginn und Ende gemeinsam auf den gewählten Tag.
    private func moveToDay(_ day: Date) {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                           to: calendar.startOfDay(for: day)).day ?? 0
        let newEnd = calendar.date(byAdding: .day, value: days, to: end) ?? end
        start = calendar.date(byAdding: .day, value: days, to: start) ?? start
        end = newEnd
    }

    /// Neuer Beginn am selben Tag; läge das Ende davor, wandert es mit gleicher Dauer mit.
    private func setStart(_ new: Date) {
        let length = max(60, end.timeIntervalSince(start))
        let crossesMidnight = !Calendar.current.isDate(start, inSameDayAs: end)
        start = new
        if crossesMidnight { end = resolvedEnd(end) }
        if end <= new { end = new.addingTimeInterval(length) }
    }

    /// Gewählt wird nur die Uhrzeit: gleicher Tag wie der Beginn, bei Zeiten über Mitternacht
    /// (höchstens zwölf Stunden) der Folgetag.
    private func resolvedEnd(_ time: Date) -> Date {
        let calendar = Calendar.current
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        let midnight = calendar.startOfDay(for: start)
        guard let sameDay = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: midnight),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: sameDay) else { return time }
        return sameDay <= start && nextDay.timeIntervalSince(start) <= 12 * 3600 ? nextDay : sameDay
    }

    /// Standard für Timeboxen: die aktive Quest, sonst die erste.
    private func preselectQuest() {
        guard kind == .quest, quest == nil else { return }
        quest = quests.first { $0.persistentModelID == app.activeQuest } ?? quests.first
    }

    private func save() {
        switch kind {
        case .task:
            if plansTask { saveTaskPlan() }
            else { saveEntry() }
        case .quest: saveTimebox()
        }
        dismiss()
    }

    /// Entfernt Timebox bzw. Zeiteintrag; der Toast stellt ihn wieder her.
    private func remove() {
        if let timebox {
            TaskActions.deleteTimebox(timebox, context: context, toasts: toasts)
        } else if let entry {
            TaskActions.deleteEntry(entry, context: context, toasts: toasts)
        }
        dismiss()
    }

    private func saveEntry() {
        let target: TaskItem
        if let task {
            target = task
        } else {
            target = suggestions.makeTask(day: start, in: context)
            target.isDone = end <= .now
            target.doneAt = target.isDone ? end : nil
            context.insert(target)
        }
        let record: TimeEntry
        if let entry {
            record = entry
            record.timerCommand = nil
            record.start = start
            record.end = end
        } else {
            record = TimeEntry(start: start, end: end, isPomodoro: false)
            context.insert(record)
        }
        record.task = target
        // Aus einer Timebox umgewandelt: die Timebox entfällt.
        if let timebox { context.delete(timebox) }
        reportSaved(record)
    }

    private func saveTaskPlan() {
        let target: TaskItem
        if let task {
            target = task
            target.day = Day.label(for: start)
        } else {
            target = suggestions.makeTask(day: start, in: context)
            context.insert(target)
        }
        let plan: Timebox
        if let timebox {
            plan = timebox
            plan.start = start
            plan.end = end
            plan.quest = target.quest
        } else {
            plan = Timebox(start: start, end: end, quest: target.quest)
            context.insert(plan)
        }
        plan.task = target
        reportSaved(plan)
    }

    private func saveTimebox() {
        guard let quest else { return }
        let saved: Timebox
        if let timebox {
            saved = timebox
            timebox.start = start
            timebox.end = end
            timebox.quest = quest
            timebox.task = nil
        } else {
            saved = Timebox(start: start, end: end, quest: quest)
            context.insert(saved)
        }
        // Aus einem Eintrag umgewandelt: der Eintrag entfällt, die Aufgabe bleibt bestehen.
        if let entry { context.delete(entry) }
        reportSaved(saved)
    }

    /// Erst speichern, denn neue Objekte bekommen dabei ihre endgültige Kennung.
    private func reportSaved(_ model: any PersistentModel) {
        guard let savedHandler else { return }
        try? context.save()
        savedHandler(model.persistentModelID)
    }
}
