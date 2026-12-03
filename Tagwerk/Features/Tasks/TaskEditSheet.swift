import SwiftUI
import SwiftData

/// Sheet „Neue Aufgabe / Aufgabe bearbeiten“ (5.16).
struct TaskEditSheet: View {
    let task: TaskItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Quest.createdAt) private var quests: [Quest]

    @State private var title: String
    @State private var quest: Quest?
    @State private var deliverable: Deliverable?
    @State private var minutes: Int
    @State private var day: Date
    @State private var notes: String
    @FocusState private var titleFocused: Bool

    init(task: TaskItem? = nil, quest: Quest? = nil, deliverable: Deliverable? = nil, day: Date = .now) {
        self.task = task
        _title = State(initialValue: task?.title ?? "")
        _quest = State(initialValue: task?.quest ?? quest ?? deliverable?.quest)
        _deliverable = State(initialValue: task?.deliverable ?? deliverable)
        _minutes = State(initialValue: task?.estimatedMinutes ?? 0)
        _day = State(initialValue: task?.day ?? day)
        _notes = State(initialValue: task?.notes ?? "")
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
                    DatePicker("Datum", selection: $day, displayedComponents: .date)
                }
                Section("Notiz") {
                    TextField("Notiz", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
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
                            if timer.isRunning(task) { timer.stop() }
                            let name = task.title
                            context.delete(task)
                            toasts.show("„\(name)“ gelöscht")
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
                    deliverable = nil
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
            // Neue Aufgaben landen unten in der Liste.
            item = TaskItem(title: trimmedTitle, day: day, sortIndex: Int(Date.now.timeIntervalSince1970))
            context.insert(item)
        }
        item.title = trimmedTitle
        item.quest = quest
        item.deliverable = deliverable
        item.estimatedMinutes = minutes
        item.day = Calendar.current.startOfDay(for: day)
        item.notes = notes
        dismiss()
    }
}
