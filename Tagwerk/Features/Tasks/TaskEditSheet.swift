import SwiftUI
import SwiftData

/// Sheet „Neue Aufgabe / Aufgabe bearbeiten“ (5.16).
struct TaskEditSheet: View {
    let task: TaskItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    @State private var title: String
    @State private var quest: Quest?
    @State private var deliverable: Deliverable?
    private let defaultDeliverable: Deliverable?
    @State private var minutes: Int
    @State private var day: Date
    @State private var someday: Bool
    @State private var notes: String
    @State private var notesFormat: Data?
    @FocusState private var titleFocused: Bool

    init(task: TaskItem? = nil, quest: Quest? = nil, deliverable: Deliverable? = nil, day: Date? = .now) {
        self.task = task
        self.defaultDeliverable = task?.deliverable ?? deliverable
        _title = State(initialValue: task?.title ?? "")
        _quest = State(initialValue: task?.quest ?? quest ?? deliverable?.quest)
        _deliverable = State(initialValue: task?.deliverable ?? deliverable)
        _minutes = State(initialValue: task?.estimatedMinutes ?? 0)
        let initialDay = task == nil ? day : task?.day
        _day = State(initialValue: initialDay ?? .now)
        _someday = State(initialValue: initialDay == nil)
        _notes = State(initialValue: task?.notes ?? "")
        _notesFormat = State(initialValue: task?.notesFormat)
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Was steht an?", text: $title)
                        .font(.twTask)
                        .focused($titleFocused)
                        .onSubmit(save)
                }
                Section {
                    Picker("Quest", selection: $quest) {
                        Text("Sonstiges").tag(Quest?.none)
                        ForEach(quests) { q in
                            Text(q.name).tag(Optional(q))
                        }
                    }
                    if let quest, !quest.sortedDeliverables.isEmpty {
                        Picker("Deliverable", selection: $deliverable) {
                            Text("Keins").tag(Deliverable?.none)
                            ForEach(quest.sortedDeliverables) { d in
                                Text(d.name).tag(Optional(d))
                            }
                        }
                    }
                    Stepper(value: $minutes, in: 0...480, step: 5) {
                        LabeledContent("Dauer",
                                       value: minutes == 0 ? "–" : TWFormat.duration(TimeInterval(minutes * 60)))
                    }
                    Toggle("Irgendwann (ohne Datum)", isOn: $someday)
                    if !someday {
                        TWDateField(title: "Datum", date: $day)
                    }
                }
                if let task {
                    Section("Zeit") {
                        LabeledContent("Verplant", value: TWFormat.duration(task.plannedTime))
                        LabeledContent("Investiert", value: TWFormat.duration(task.investedTime))
                    }
                }
                Section("Notiz") {
                    NotesEditor(notes: $notes, format: $notesFormat, isExpanded: .constant(true), showsHeader: false)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if let task {
                    Section {
                        if !task.isDone {
                            Button("Timer starten", systemImage: Icon.play) {
                                save()
                                timer.start(task)
                            }
                        }
                        Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(task == nil ? "Neue Aufgabe" : "Aufgabe")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: Icon.done, action: save)
                        .disabled(trimmedTitle.isEmpty)
                }
            }
            .onChange(of: quest) { _, newQuest in
                if deliverable?.quest?.persistentModelID != newQuest?.persistentModelID {
                    deliverable = defaultDeliverable?.quest?.persistentModelID == newQuest?.persistentModelID
                        ? defaultDeliverable : nil
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
        .onAppear { if task == nil { titleFocused = true } }
    }

    private func save() {
        guard !trimmedTitle.isEmpty else { return }
        let item: TaskItem
        if let task {
            item = task
        } else {
            item = TaskItem(title: trimmedTitle, day: someday ? nil : day)
            context.insert(item)
        }
        item.title = trimmedTitle
        item.quest = quest
        item.deliverable = deliverable
        item.estimatedMinutes = minutes
        item.day = someday ? nil : Calendar.current.startOfDay(for: day)
        item.notes = notes
        item.notesFormat = notesFormat
        dismiss()
    }
}
