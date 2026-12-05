import SwiftUI
import SwiftData

/// Logbuch (6.5): alle Zeiteinträge, nach Tag gruppiert.
struct LogbookView: View {
    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @Environment(\.modelContext) private var context
    @State private var showManual = false

    private struct DayGroup: Identifiable {
        let day: Date
        let entries: [TimeEntry]
        var id: Date { day }
    }

    private var days: [DayGroup] {
        let groups = Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.start) }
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
                        LogRow(entry: entry)
                            .swipeActions {
                                Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                                    context.delete(entry)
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
        .accessibilityElement(children: .combine)
    }
}

/// Arbeit nachträglich erfassen (wie Quests „Arbeit erfassen“) oder eine Timebox für eine Quest planen.
/// Oben der Schalter Aufgabe | Quest wie „Ereignis | Erinnerung“ in Apples Kalender; er gilt auch beim
/// Bearbeiten und wandelt einen Eintrag nachträglich in eine Timebox um und umgekehrt.
/// Aufgaben-Einträge sind Aufzeichnungen und reichen nur bis jetzt, Timeboxen dürfen in der Zukunft liegen.
struct ManualEntrySheet: View {
    enum Kind: Hashable { case task, quest }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    private let entry: TimeEntry?
    private let timebox: Timebox?
    @State private var kind: Kind
    @State private var task: TaskItem?
    @State private var newTitle = ""
    @State private var quest: Quest?
    @State private var start: Date
    @State private var end: Date

    /// Neuer Eintrag. Ohne Angabe die letzten 15 Minuten; der Kalender übergibt die lange gedrückte Uhrzeit.
    init(start: Date = .now.addingTimeInterval(-15 * 60), end: Date = .now, kind: Kind = .task) {
        entry = nil
        timebox = nil
        _kind = State(initialValue: kind)
        _start = State(initialValue: start)
        // Aufzeichnungen enden spätestens jetzt.
        _end = State(initialValue: kind == .task && start < .now ? min(end, .now) : end)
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
        _kind = State(initialValue: .quest)
        _quest = State(initialValue: timebox.quest)
        _start = State(initialValue: timebox.start)
        _end = State(initialValue: timebox.end)
    }

    private var isEditing: Bool { entry != nil || timebox != nil }

    private var canSave: Bool {
        guard end > start else { return false }
        switch kind {
        case .task:
            // Ein bereits späteres altes Ende darf bleiben, solange es nicht verschoben wurde.
            let inPast = end <= .now || end == entry?.end
            return inPast && (task != nil || !newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
        case .quest:
            return quest != nil
        }
    }

    /// Auswahl der Aufgaben; die des bearbeiteten Eintrags ist immer dabei.
    private var pickableTasks: [TaskItem] {
        let recent = Array(tasks.prefix(40))
        if let task, !recent.contains(task) { return recent + [task] }
        return recent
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
                    Section("Woran hast du gearbeitet?") {
                        Picker("Aufgabe", selection: $task) {
                            Text("Neue Aufgabe").tag(TaskItem?.none)
                            ForEach(pickableTasks) { t in
                                Text(t.title).tag(Optional(t))
                            }
                        }
                        if task == nil {
                            TextField("Titel", text: $newTitle)
                            Picker("Quest", selection: $quest) {
                                Text("Sonstiges").tag(Quest?.none)
                                ForEach(quests) { q in Text(q.name).tag(Optional(q)) }
                            }
                        }
                    }
                case .quest:
                    Section("Woran willst du arbeiten?") {
                        Picker("Quest", selection: $quest) {
                            ForEach(quests) { q in Text(q.name).tag(Optional(q)) }
                        }
                    }
                }
                Section {
                    DatePicker("Beginn", selection: $start)
                    DatePicker("Ende", selection: $end, in: start...)
                    LabeledContent("Dauer", value: TWFormat.duration(max(0, end.timeIntervalSince(start))))
                } footer: {
                    if kind == .task && !canSave && end > .now && end != entry?.end {
                        Text("Aufgaben-Einträge sind Aufzeichnungen und reichen nur bis jetzt. Für die Zukunft eine Timebox wählen (Quest).")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEditing ? "Bearbeiten" : kind == .quest ? "Quest planen" : "Arbeit erfassen")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Sichern" : kind == .quest ? "Planen" : "Arbeit erfassen",
                           systemImage: Icon.done, action: save)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: preselectQuest)
            .onChange(of: kind) { preselectQuest() }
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
        case .task: saveEntry()
        case .quest: saveTimebox()
        }
        dismiss()
    }

    private func saveEntry() {
        let target: TaskItem
        if let task {
            target = task
        } else {
            target = TaskItem(title: newTitle.trimmingCharacters(in: .whitespaces), day: start, quest: quest)
            target.isDone = end <= .now
            target.doneAt = target.isDone ? end : nil
            context.insert(target)
        }
        let record: TimeEntry
        if let entry {
            record = entry
            record.start = start
            record.end = end
        } else {
            record = TimeEntry(start: start, end: end, isPomodoro: false)
            context.insert(record)
        }
        record.task = target
        // Aus einer Timebox umgewandelt: die Timebox entfällt.
        if let timebox { context.delete(timebox) }
    }

    private func saveTimebox() {
        guard let quest else { return }
        if let timebox {
            timebox.start = start
            timebox.end = end
            timebox.quest = quest
        } else {
            context.insert(Timebox(start: start, end: end, quest: quest))
        }
        // Aus einem Eintrag umgewandelt: der Eintrag entfällt, die Aufgabe bleibt bestehen.
        if let entry { context.delete(entry) }
    }
}
