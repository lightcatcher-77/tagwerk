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

/// Arbeit nachträglich erfassen (wie Quests „Arbeit erfassen“): bestehende Aufgabe wählen
/// oder eine neue, bereits erledigte anlegen; Zeitraum vorbelegt mit den letzten 15 Minuten.
struct ManualEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    @State private var task: TaskItem?
    @State private var newTitle = ""
    @State private var quest: Quest?
    @State private var start: Date
    @State private var end: Date

    /// Ohne Angabe die letzten 15 Minuten; der Kalender übergibt die lange gedrückte Uhrzeit.
    init(start: Date = .now.addingTimeInterval(-15 * 60), end: Date = .now) {
        _start = State(initialValue: start)
        _end = State(initialValue: end)
    }

    private var canSave: Bool {
        end > start && (task != nil || !newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Woran hast du gearbeitet?") {
                    Picker("Aufgabe", selection: $task) {
                        Text("Neue Aufgabe").tag(TaskItem?.none)
                        ForEach(tasks.prefix(40)) { t in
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
                Section {
                    DatePicker("Beginn", selection: $start)
                    DatePicker("Ende", selection: $end, in: start...)
                    LabeledContent("Dauer", value: TWFormat.duration(max(0, end.timeIntervalSince(start))))
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Arbeit erfassen")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Arbeit erfassen", systemImage: Icon.done, action: save)
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }

    private func save() {
        let target: TaskItem
        if let task {
            target = task
        } else {
            target = TaskItem(title: newTitle.trimmingCharacters(in: .whitespaces), day: start, quest: quest)
            // Im Kalender kann der Zeitraum in der Zukunft liegen: dann bleibt die Aufgabe offen.
            target.isDone = end <= .now
            target.doneAt = target.isDone ? end : nil
            context.insert(target)
        }
        let entry = TimeEntry(start: start, end: end, isPomodoro: false)
        context.insert(entry)
        entry.task = target
        dismiss()
    }
}
