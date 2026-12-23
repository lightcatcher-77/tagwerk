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
/// Oben der Schalter Aufgabe | Quest wie „Ereignis | Erinnerung“ in Apples Kalender; er gilt auch beim
/// Bearbeiten und wandelt einen Eintrag nachträglich in eine Timebox um und umgekehrt.
/// Vergangene Aufgaben-Zeit wird erfasst; zukünftige Aufgaben-Zeit wird als Plan-Block gespeichert.
struct ManualEntrySheet: View {
    enum Kind: Hashable { case task, quest }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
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
        } : Array(tasks.prefix(40))
        if let task, !candidates.contains(task) { return candidates + [task] }
        return candidates
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Art", selection: $kind) {
                        Text("Aufgabe").tag(Kind.task)
                        Text("Quest").tag(Kind.quest)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                switch kind {
                case .task:
                    Section(plansTask ? "Woran willst du arbeiten?" : "Woran hast du gearbeitet?") {
                        Picker("Aufgabe", selection: $task) {
                            Text("Neue Aufgabe").tag(TaskItem?.none)
                            ForEach(pickableTasks) { t in
                                Text(t.title).tag(Optional(t))
                            }
                        }
                        if isEditing, task != nil {
                            Button("Aufgabe ansehen", systemImage: Icon.edit) { showingTask = true }
                        }
                        if task == nil {
                            TextField("Titel", text: $newTitle)
                                .focused($titleFocused)
                                .taskSuggestionTab(suggestions)
                                .onSubmit { _ = suggestions.confirmHighlighted() }
                            if suggestions.isVisible { suggestions }
                            Picker("Quest", selection: Binding(get: { quest }, set: { selected in
                                quest = selected
                                deliverable = nil
                                titleFocused = true
                            })) {
                                Text("Sonstiges").tag(Quest?.none)
                                if let quest, quest.modelContext == nil { Text(quest.name).tag(Optional(quest)) }
                                ForEach(quests) { q in Text(q.name).tag(Optional(q)) }
                            }
                            if let quest, deliverable != nil || !quest.sortedDeliverables.isEmpty {
                                Picker("Deliverable", selection: $deliverable) {
                                    Text("Keines").tag(Deliverable?.none)
                                    if let deliverable, deliverable.modelContext == nil {
                                        Text(deliverable.name).tag(Optional(deliverable))
                                    }
                                    ForEach(quest.sortedDeliverables) { d in Text(d.name).tag(Optional(d)) }
                                }
                            }
                        }
                    }
                case .quest:
                    Section("Woran willst du arbeiten?") {
                        if quests.isEmpty {
                            Button("Neue Quest", systemImage: Icon.add) { creatingQuest = true }
                        } else {
                            Picker("Quest", selection: $quest) {
                                ForEach(quests) { q in Text(q.name).tag(Optional(q)) }
                            }
                        }
                    }
                }
                Section {
                    DatePicker("Beginn", selection: $start)
                    DatePicker("Ende", selection: $end, in: start...)
                    LabeledContent("Dauer", value: TWFormat.duration(TWFormat.span(from: start, to: end)))
                } footer: {
                    if kind == .task && entry != nil && end > .now && end != entry?.end {
                        Text("Erfasste Aufgaben-Zeit reicht nur bis jetzt.")
                    }
                }
                if isEditing {
                    Section {
                        Button(timebox != nil ? "Timebox entfernen" : "Zeiteintrag entfernen",
                               systemImage: Icon.delete, role: .destructive, action: remove)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEditing ? "Bearbeiten" : kind == .quest ? "Quest planen" : plansTask ? "Aufgabe planen" : "Arbeit erfassen")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Sichern" : kind == .quest || plansTask ? "Planen" : "Arbeit erfassen",
                           systemImage: Icon.done, action: save)
                        .disabled(!canSave)
                }
            }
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
                preselectQuest()
            }
            .onChange(of: start) { previous, new in
                if end <= new { end = new.addingTimeInterval(max(60, end.timeIntervalSince(previous))) }
                if limitsTasksToStartDay, let task,
                   task.day.map({ Calendar.current.isDate($0, inSameDayAs: Day.label(for: start)) }) != true {
                    self.task = nil
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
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
