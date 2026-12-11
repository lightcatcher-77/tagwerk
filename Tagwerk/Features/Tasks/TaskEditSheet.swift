import SwiftUI
import SwiftData

/// Gemeinsame Schreibfläche auf iPhone, iPad und Mac.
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
    @State private var plans: [TaskPlanDraft]
    @State private var showsDate = false
    @State private var showsDuration = false
    @State private var noteEditing = false
    @State private var noteCaretStep = 0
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
        _plans = State(initialValue: (task?.timeboxes ?? []).sorted { $0.start < $1.start }
            .map { TaskPlanDraft(timebox: $0, start: $0.start, end: $0.end) })
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedTitle.isEmpty && plans.allSatisfy { $0.end > $0.start } }
    private var plannedDuration: TimeInterval { plans.reduce(0) { $0 + max(0, $1.end.timeIntervalSince($1.start)) } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: TW.Space.xl) {
                            titleArea
                            planningArea
                            notesArea.id("taskNotes")
                            if task != nil { deleteButton }
                        }
                        .frame(maxWidth: 720, alignment: .leading)
                        .padding(.horizontal, TW.Space.l)
                        .padding(.top, TW.Space.l)
                        .padding(.bottom, noteEditing ? TW.Space.xxl + TW.Size.tapTarget : TW.Space.xxl)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if noteEditing { Color.clear.frame(height: TW.Size.tapTarget + TW.Space.s) }
                    }
                    .onChange(of: noteEditing) { _, isEditing in
                        guard isEditing else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation(TW.Motion.quick) { proxy.scrollTo("notesCaret", anchor: .bottom) }
                        }
                    }
                    .onChange(of: noteCaretStep) {
                        guard noteEditing else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            proxy.scrollTo("notesCaret", anchor: .bottom)
                        }
                    }
                }
                #if os(iOS)
                if !noteEditing { bottomBar }
                #else
                bottomBar
                #endif
            }
            .background(Color.twBackground)
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        #if os(iOS)
        .presentationDetents([.large])
        #else
        .frame(minWidth: 760, minHeight: 600)
        #endif
        .onAppear { if task == nil { titleFocused = true } }
        .onChange(of: quest) { _, selected in
            if deliverable?.quest?.persistentModelID != selected?.persistentModelID {
                deliverable = defaultDeliverable?.quest?.persistentModelID == selected?.persistentModelID
                    ? defaultDeliverable : nil
            }
        }
    }

    private var header: some View {
        HStack {
            Text(task == nil ? "NEUE AUFGABE" : "AUFGABE")
                .font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
            Spacer()
            Button("Schließen", systemImage: Icon.close) { dismiss() }
                .labelStyle(.iconOnly).twPlainButtonStyle()
                .foregroundStyle(Color.twTextSecondary)
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, TW.Space.l)
        .frame(height: 52)
        .background(Color.twSurface1)
    }

    private var titleArea: some View {
        VStack(alignment: .leading, spacing: TW.Space.l) {
            HStack(alignment: .top, spacing: TW.Space.s) {
                if let task {
                    CheckCircle(isDone: task.isDone, color: quest?.color.color ?? .twTextSecondary) {
                        TaskActions.toggleDone(task, timer: timer, toasts: toasts)
                    }
                    .padding(.top, TW.Space.xs)
                }
                TextField("Was steht an?", text: $title, axis: .vertical)
                    .textFieldStyle(.plain).font(.twLargeTitle)
                    .lineLimit(1...3).focused($titleFocused)
                    .submitLabel(.done)
                    .onSubmit { titleFocused = false }
                    .onChange(of: title) { _, value in
                        guard value.contains("\n") else { return }
                        title = value.replacingOccurrences(of: "\n", with: " ")
                        titleFocused = false
                    }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: TW.Space.xs) {
                    questMenu
                    dateChip
                    durationChip
                }
                VStack(alignment: .leading, spacing: TW.Space.xs) {
                    questMenu
                    HStack(spacing: TW.Space.xs) { dateChip; durationChip }
                }
            }
            if let quest, !quest.sortedDeliverables.isEmpty { deliverableMenu(quest) }
        }
    }

    private var questMenu: some View {
        Menu {
            Button("Sonstiges") { quest = nil }
            ForEach(quests) { item in Button(item.name) { quest = item } }
        } label: {
            HStack(spacing: TW.Space.dot) {
                Circle().fill(quest?.color.color ?? Color.twTextSecondary)
                    .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(quest?.name ?? "Sonstiges").lineLimit(1)
            }
            .taskChip()
        }
    }

    private var dateChip: some View {
        Button { showsDate = true } label: {
            Label(someday ? "Irgendwann" : day.formatted(.dateTime.day().month(.abbreviated)), systemImage: Icon.week)
                .taskChip()
        }
        .popover(isPresented: $showsDate) {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                Button("Irgendwann") { someday = true; showsDate = false }
                    .twPlainButtonStyle()
                TWDatePopover(selection: Binding(
                    get: { day }, set: { day = $0; someday = false }
                )) { showsDate = false }
            }
            .padding(TW.Space.m)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var durationChip: some View {
        Button { showsDuration = true } label: {
            Label(minutes == 0 ? "Dauer" : TWFormat.duration(TimeInterval(minutes * 60)), systemImage: "clock")
                .taskChip()
        }
        .popover(isPresented: $showsDuration) {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                Text("Geschätzte Dauer").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                Stepper(minutes == 0 ? "Keine Schätzung" : TWFormat.duration(TimeInterval(minutes * 60)),
                        value: $minutes, in: 0...480, step: 5)
            }
            .padding(TW.Space.l)
            .frame(minWidth: 230)
            .presentationCompactAdaptation(.popover)
        }
    }

    private func deliverableMenu(_ quest: Quest) -> some View {
        Menu {
            Button("Kein Deliverable") { deliverable = nil }
            ForEach(quest.sortedDeliverables) { item in Button(item.name) { deliverable = item } }
        } label: {
            Label(deliverable?.name ?? "Deliverable wählen", systemImage: Icon.quests).taskChip()
        }
    }

    private var planningArea: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                sectionLabel("Verplanung")
                Spacer()
                if !plans.isEmpty {
                    Text(TWFormat.duration(plannedDuration) + " verplant")
                        .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                }
            }
            ForEach($plans) { $plan in
                TaskPlanCard(plan: $plan) {
                    let id = plan.id
                    plans.removeAll { $0.id == id }
                }
            }
            Button("Weiteren Zeitraum planen", systemImage: "plus", action: addPlan)
                .twPlainButtonStyle().font(.twMeta).foregroundStyle(Color.twAccent)
                .frame(minHeight: TW.Size.tapTarget, alignment: .leading)
            if let task {
                HStack(spacing: TW.Space.xs) {
                    Text("Investiert \(TWFormat.duration(task.investedTime))")
                    Text("·")
                    Text("Geschätzt \(minutes == 0 ? "–" : TWFormat.duration(TimeInterval(minutes * 60)))")
                }
                .font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
        }
    }

    private var notesArea: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            sectionLabel("Notiz")
            NotesEditor(notes: $notes, format: $notesFormat,
                        isExpanded: .constant(true), showsHeader: false,
                        onEditingChange: { noteEditing = $0 },
                        onCaretChange: { noteCaretStep += 1 })
        }
    }

    private var deleteButton: some View {
        Button("Aufgabe löschen", systemImage: Icon.delete, role: .destructive) {
            guard let task else { return }
            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
            dismiss()
        }
        .twPlainButtonStyle().foregroundStyle(Color.twDanger)
    }

    private var bottomBar: some View {
        HStack(spacing: TW.Space.s) {
            if let task, !task.isDone {
                Button("Timer starten", systemImage: Icon.play) {
                    guard canSave else { return }
                    save(dismissAfter: false)
                    timer.start(task)
                    dismiss()
                }
                .buttonStyle(.bordered).disabled(!canSave)
            }
            Button("Sichern", systemImage: Icon.done, action: save)
                .buttonStyle(.borderedProminent).disabled(!canSave)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, TW.Space.l)
        .padding(.vertical, TW.Space.s)
        .background(Color.twSurface1)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased()).font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
    }

    private func addPlan() {
        let calendar = Calendar.current
        let base = max(plans.last?.end ?? (someday ? Date.now : day), Date.now)
        let next: Date
        if plans.isEmpty && calendar.isDateInToday(base) {
            let hourStart = calendar.dateInterval(of: .hour, for: .now)?.start ?? .now
            next = calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? base
        } else if plans.isEmpty {
            next = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: base) ?? base
        } else {
            next = base
        }
        let length = TimeInterval((minutes > 0 ? minutes : 30) * 60)
        plans.append(TaskPlanDraft(timebox: nil, start: next, end: next.addingTimeInterval(length)))
        if someday { day = calendar.startOfDay(for: next); someday = false }
    }

    private func save() { save(dismissAfter: true) }

    private func save(dismissAfter: Bool) {
        guard canSave else { return }
        let item: TaskItem
        if let task { item = task }
        else {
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
        for old in task?.timeboxes ?? [] where !plans.contains(where: { $0.timebox?.persistentModelID == old.persistentModelID }) {
            context.delete(old)
        }
        for draft in plans {
            if let box = draft.timebox {
                box.start = draft.start
                box.end = draft.end
                box.quest = quest
            } else {
                context.insert(Timebox(start: draft.start, end: draft.end, quest: quest, task: item))
            }
        }
        if dismissAfter { dismiss() }
    }
}

private struct TaskPlanDraft: Identifiable {
    let id = UUID()
    let timebox: Timebox?
    var start: Date
    var end: Date
}

private struct TaskPlanCard: View {
    @Binding var plan: TaskPlanDraft
    let remove: () -> Void

    private var dayBinding: Binding<Date> {
        Binding(get: { plan.start }, set: { newDay in
            let oldDay = Calendar.current.startOfDay(for: plan.start)
            let delta = Calendar.current.startOfDay(for: newDay).timeIntervalSince(oldDay)
            plan.start = plan.start.addingTimeInterval(delta)
            plan.end = plan.end.addingTimeInterval(delta)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                DatePicker("Plantag", selection: dayBinding, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.compact)
                Spacer()
                Button("Zeitraum entfernen", systemImage: Icon.close, action: remove)
                    .labelStyle(.iconOnly).twPlainButtonStyle()
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
            }
            HStack(spacing: TW.Space.s) {
                timeField("Anfang", date: $plan.start)
                Image(systemName: "arrow.right").foregroundStyle(Color.twTextSecondary)
                timeField("Ende", date: $plan.end)
            }
            if plan.end <= plan.start {
                Text("Das Ende muss nach dem Anfang liegen.")
                    .font(.twCaption).foregroundStyle(Color.twDanger)
            }
        }
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.field))
    }

    private func timeField(_ title: String, date: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(title).font(.twCaption).foregroundStyle(Color.twTextSecondary)
            DatePicker(title, selection: date, displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    func taskChip() -> some View {
        self.font(.twChip).foregroundStyle(Color.twTextPrimary)
            .padding(.horizontal, TW.Space.s)
            .frame(minHeight: TW.Size.tapTarget)
            .background(Color.twSurface1, in: Capsule())
    }
}
