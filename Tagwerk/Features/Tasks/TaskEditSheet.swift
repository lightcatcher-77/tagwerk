import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#endif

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
    @State private var highlighted = 0
    private let defaultDeliverable: Deliverable?
    @State private var minutes: Int
    @State private var day: Date
    @State private var someday: Bool
    @State private var notes: String
    @State private var notesFormat: Data?
    @State private var plans: [TaskPlanDraft]
    @State private var entriesExpanded: Bool?
    @State private var removedEntries: Set<PersistentIdentifier> = []
    @State private var showsDate = false
    @State private var showsAssignment = false
    @State private var showsNewQuest = false
    @State private var showsNewDeliverable = false
    @State private var newDeliverableName = ""
    @State private var showsDuration = false
    @State private var noteEditing = false
    @State private var noteCaretFrame = CGRect.zero
    @State private var notesViewport = CGRect.zero
    @State private var noteToolbar: AnyView?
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

    private var suggestions: TaskSuggestions {
        TaskSuggestions(text: $title, quest: $quest, deliverable: $deliverable,
                        highlighted: $highlighted, focus: $titleFocused, quests: quests)
    }
    private var trimmedTitle: String {
        task == nil ? suggestions.titleForSubmission : title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var canSave: Bool { !trimmedTitle.isEmpty && plans.allSatisfy { $0.end > $0.start } }
    /// Enter übernimmt zuerst die markierte Quest bzw. das Deliverable, sonst endet die Titeleingabe.
    private func submitTitle() {
        if task == nil && suggestions.confirmHighlighted() { return }
        titleFocused = false
    }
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
                    .scrollDismissesKeyboard(.never)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { notesViewport = $0 }
                    .onChange(of: noteCaretFrame) { scrollToCaretIfNeeded(proxy) }
                    .onChange(of: notesViewport) { scrollToCaretIfNeeded(proxy) }
                }
                #if os(iOS)
                if !noteEditing { bottomBar }
                #else
                bottomBar
                #endif
            }
            .background(Color.twBackground)
            #if os(iOS)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if noteEditing, let noteToolbar {
                    noteToolbar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .presentationBackgroundInteraction(.disabled)
        #if os(iOS)
        .presentationDetents([.large])
        #else
        .frame(minWidth: 760, minHeight: 600)
        .background { TaskSheetOutsideClick { dismiss() } }
        #endif
        .onAppear {
            if let task { TheoSync.shared.beginNoteEditing(task.uid) }
            else { titleFocused = true }
        }
        .onDisappear { if let task { TheoSync.shared.endNoteEditing(task.uid) } }
    }

    private func selectQuest(_ selected: Quest?) {
        guard quest != selected else { return }
        quest = selected
        deliverable = defaultDeliverable?.quest == selected ? defaultDeliverable : nil
    }

    private func scrollToCaretIfNeeded(_ proxy: ScrollViewProxy) {
        guard noteEditing, !notesViewport.isEmpty, !noteCaretFrame.isEmpty,
              noteCaretFrame.minY < notesViewport.minY || noteCaretFrame.maxY > notesViewport.maxY else { return }
        DispatchQueue.main.async {
            guard noteEditing, !notesViewport.isEmpty, !noteCaretFrame.isEmpty,
                  noteCaretFrame.minY < notesViewport.minY || noteCaretFrame.maxY > notesViewport.maxY else { return }
            proxy.scrollTo("notesCaret", anchor: noteCaretFrame.minY < notesViewport.minY ? .top : .bottom)
        }
    }

    private var header: some View {
        HStack {
            Text(task == nil ? "Neue Aufgabe" : "Aufgabe").font(.twSection)
            Spacer()
            Button("Schließen", systemImage: Icon.close) { dismiss() }
                .labelStyle(.iconOnly).twPlainButtonStyle(outset: TW.Space.xxs)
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
                    .taskSuggestionTab(task == nil ? suggestions : nil)
                    .submitLabel(.done)
                    .onSubmit(submitTitle)
                    .onChange(of: title) { _, value in
                        guard value.contains("\n") else { return }
                        title = value.replacingOccurrences(of: "\n", with: " ")
                        submitTitle()
                    }
            }
            if task == nil && suggestions.isVisible { suggestions }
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
        }
    }

    private var questMenu: some View {
        Button { showsAssignment = true } label: {
            HStack(spacing: TW.Space.dot) {
                Circle().fill(quest?.color.color ?? Color.twTextSecondary)
                    .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(deliverable.map { "\(quest?.compactName ?? "") · \($0.name)" } ?? quest?.compactName ?? "Sonstiges")
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
            .taskChip()
        }
        .twPlainButtonStyle(in: Capsule())
        .popover(isPresented: $showsAssignment) {
            assignmentPopover
                .presentationCompactAdaptation(.popover)
        }
    }

    private var assignmentPopover: some View {
        VStack(alignment: .leading, spacing: TW.Space.m) {
            HStack {
                Text("Zuordnung").font(.twBody)
                Spacer()
                Button("Fertig") { showsAssignment = false }
                    .twPlainButtonStyle(outset: TW.Space.xxs).foregroundStyle(Color.twAccentText)
            }
            HStack {
                sectionLabel("Vision")
                Spacer()
                Button("Neue Vision", systemImage: Icon.add) { showsNewQuest = true }
                    .twPlainButtonStyle(outset: TW.Space.xxs).font(.twMeta).foregroundStyle(Color.twAccentText)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: TW.Space.xs) {
                    assignmentRow("Sonstiges", color: .twTextSecondary, selected: quest == nil) { selectQuest(nil) }
                    ForEach(quests) { item in
                        assignmentRow(item.compactName, color: item.color.color, selected: quest == item) { selectQuest(item) }
                    }
                }
            }
            if let quest {
                HStack {
                    sectionLabel("Mission")
                    Spacer()
                    Button("Neu", systemImage: Icon.add) {
                        newDeliverableName = ""
                        showsNewDeliverable = true
                    }
                    .twPlainButtonStyle().font(.twMeta).foregroundStyle(Color.twAccentText)
                }
                ScrollView {
                    VStack(spacing: TW.Space.xs) {
                        assignmentRow("Keine Mission", color: .twTextSecondary, selected: deliverable == nil) { deliverable = nil }
                        ForEach(quest.sortedDeliverables.filter { $0.completedAt == nil || $0 == defaultDeliverable }) { item in
                            assignmentRow(item.name, color: quest.color.color, selected: deliverable == item) { deliverable = item }
                        }
                    }
                }
                .frame(maxHeight: 140)
            }
        }
        .padding(TW.Space.m)
        #if os(macOS)
        .frame(width: 300, height: 400)
        #else
        // Am iPhone bekommt das Fenster neben der Kapsel weniger Platz: mitschrumpfen statt abschneiden.
        .frame(idealWidth: 300, maxWidth: 300, idealHeight: 400, maxHeight: 400)
        #endif
        .background(Color.twSurface1)
        .sheet(isPresented: $showsNewQuest) {
            NewQuestSheet(onCreate: { selectQuest($0) })
        }
        .alert("Neue Mission", isPresented: $showsNewDeliverable) {
            TextField("z. B. „Klickbarer Prototyp“", text: $newDeliverableName)
            Button("Abbrechen", role: .cancel) {}
            Button("Anlegen") {
                let name = newDeliverableName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let quest, !name.isEmpty else { return }
                let new = Deliverable(name: name, quest: quest)
                context.insert(new)
                deliverable = new
            }
            .disabled(newDeliverableName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Eine Mission ist ein konkretes Ergebnis innerhalb der Vision.")
        }
    }

    private func assignmentRow(_ name: String, color: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: TW.Space.s) {
                Circle().fill(color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(name).font(.twBody).multilineTextAlignment(.leading)
                Spacer(minLength: TW.Space.xs)
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.twAccentText) }
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(.horizontal, TW.Space.s)
            .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget, alignment: .leading)
            .background(selected ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.s))
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dateChip: some View {
        Button { showsDate = true } label: {
            Label(someday ? "Kein Datum" : TWFormat.shortDay(day), systemImage: Icon.week)
                .taskChip()
        }
        .twPlainButtonStyle(in: Capsule())
        .popover(isPresented: $showsDate) {
            TWDatePopover(selection: Binding(
                get: { day }, set: { day = $0; someday = false }
            ), onSomeday: { someday = true; showsDate = false }, isSomeday: someday) { showsDate = false }
            .presentationCompactAdaptation(.popover)
        }
    }

    private var durationChip: some View {
        Button { showsDuration = true } label: {
            Label(minutes == 0 ? "Dauer" : TWFormat.duration(TimeInterval(minutes * 60)), systemImage: "clock")
                .taskChip()
        }
        .twPlainButtonStyle(in: Capsule())
        .popover(isPresented: $showsDuration) {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                Text("Geschätzte Dauer").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                HStack(spacing: TW.Space.m) {
                    durationField("Stunden", value: Binding(
                        get: { minutes / 60 },
                        set: { minutes = min(480, $0 * 60 + minutes % 60) }
                    ), maximum: 8)
                    durationField("Minuten", value: Binding(
                        get: { minutes % 60 },
                        set: { minutes = min(480, minutes / 60 * 60 + $0) }
                    ), maximum: 59)
                }
                Text("Bis zu 8 Stunden · 0 = keine Schätzung")
                    .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                Button("Fertig") { showsDuration = false }
                    .buttonStyle(.borderedProminent)
                    .tint(.twAccent)
                    .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(TW.Space.l)
            .frame(minWidth: 230)
            .presentationCompactAdaptation(.popover)
        }
    }

    private func durationField(_ title: String, value: Binding<Int>, maximum: Int) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            Text(title).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            TextField("0", text: Binding(
                get: { value.wrappedValue == 0 ? "" : String(value.wrappedValue) },
                set: { input in
                    let digits = input.filter { $0.isASCII && $0.isNumber }.prefix(2)
                    value.wrappedValue = min(maximum, Int(digits) ?? 0)
                }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.twBody).monospacedDigit()
            .accessibilityLabel(title)
            #if os(iOS)
            .keyboardType(.numberPad)
            .frame(minHeight: TW.Size.tapTarget)
            #endif
        }
    }

    private var planningArea: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                sectionLabel("Geplant")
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
                .twPlainButtonStyle(outset: TW.Space.xxs).font(.twMeta).foregroundStyle(Color.twAccentText)
                .frame(minHeight: TW.Size.tapTarget, alignment: .leading)
            if let task {
                let entries = (task.entries ?? []).filter { !$0.isTimerPending && !removedEntries.contains($0.persistentModelID) }
                    .sorted { $0.start > $1.start }
                let expanded = entriesExpanded ?? (entries.count <= 3)
                if entries.isEmpty {
                    sectionLabel("Erfasst")
                        .padding(.top, TW.Space.m)
                    Text("Keine Zeiträume erfasst")
                        .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                } else {
                    Button {
                        withAnimation(.snappy) { entriesExpanded = !expanded }
                    } label: {
                        HStack(spacing: TW.Space.xs) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                                .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                                .accessibilityHidden(true)
                            sectionLabel("Erfasst (\(entries.count))")
                        }
                        .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .twPlainButtonStyle()
                    .accessibilityValue(expanded ? "Ausgeklappt" : "Eingeklappt")
                }
                if expanded {
                    ForEach(entries) { entry in
                        HStack(spacing: TW.Space.s) {
                            VStack(alignment: .leading, spacing: TW.Space.xxs) {
                                Text(TWFormat.shortDay(entry.start))
                                Text("\(TWFormat.clock(entry.start))–\(TWFormat.clock(entry.end)) · \(TWFormat.duration(TWFormat.span(from: entry.start, to: entry.end)))")
                                    .monospacedDigit()
                            }
                            .font(.twMeta)
                            Spacer()
                            Button("Erfassten Zeitraum entfernen", systemImage: Icon.close) {
                                removedEntries.insert(entry.persistentModelID)
                            }
                            .labelStyle(.iconOnly).twPlainButtonStyle()
                            .foregroundStyle(Color.twTextSecondary)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        }
                        .padding(.horizontal, TW.Space.m)
                        .padding(.vertical, TW.Space.xs)
                        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.field))
                    }
                }
                HStack(spacing: TW.Space.xs) {
                    Text("Erfasst \(TWFormat.duration(entries.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) }))")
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
                        onCaretFrameChange: { noteCaretFrame = $0 },
                        onToolbarChange: { noteToolbar = $0 })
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
                .buttonStyle(.bordered)
                .tint(.twAccentText)
                .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                .disabled(!canSave)
            }
            Button("Sichern", systemImage: Icon.done, action: save)
                .buttonStyle(.borderedProminent)
                .tint(.twAccent)
                .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                .disabled(!canSave)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.5)   // große Schrift: kleiner statt mitten im Wort getrennt
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // sonst passt „Timer starten“ nicht neben „Sichern“
        .padding(.horizontal, TW.Space.l)
        .padding(.vertical, TW.Space.s)
        .background(Color.twSurface1)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title).font(.twPillTitle)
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
        if let task {
            item = task
            item.title = trimmedTitle
            item.quest = quest
            item.deliverable = deliverable
        } else {
            item = suggestions.makeTask(day: someday ? nil : day, in: context)
            context.insert(item)
        }
        item.estimatedMinutes = minutes
        item.day = someday ? nil : Calendar.current.startOfDay(for: day)
        item.notes = notes
        item.notesFormat = notesFormat
        for entry in task?.entries ?? [] where removedEntries.contains(entry.persistentModelID) {
            context.delete(entry)
        }
        for old in task?.timeboxes ?? [] where !plans.contains(where: { $0.timebox?.persistentModelID == old.persistentModelID }) {
            context.delete(old)
        }
        for draft in plans {
            if let box = draft.timebox {
                box.start = draft.start
                box.end = draft.end
                box.quest = item.quest
            } else {
                context.insert(Timebox(start: draft.start, end: draft.end, quest: item.quest, task: item))
            }
        }
        if dismissAfter { dismiss() }
    }
}

#if os(macOS)
/// Das native Mac-Sheet sperrt den Hintergrund, schließt sich aber bei einem Klick darauf nicht selbst.
private struct TaskSheetOutsideClick: NSViewRepresentable {
    let dismiss: () -> Void

    final class Coordinator {
        var monitor: Any?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak view] event in
            guard let sheet = view?.window, sheet.attachedSheet == nil else { return event }
            // Auch aus dem Logbuch kann ein weiteres Sheet geöffnet werden.
            // Nur Klicks auf die Elternfenster abfangen, Popover und andere Fenster bleiben bedienbar.
            var parent = sheet.sheetParent
            while let window = parent {
                if event.window === window {
                    dismiss()
                    return nil
                }
                parent = window.sheetParent
            }
            return event
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}
#endif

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
            let oldDay = Day.label(for: plan.start)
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
                    .labelStyle(.iconOnly).twPlainButtonStyle(outset: TW.Space.xxs)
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

extension View {
    /// Kapsel in Aufgaben- und Zeiteintrag-Fenster.
    func taskChip() -> some View {
        self.font(.twChip).foregroundStyle(Color.twTextPrimary)
            .padding(.horizontal, TW.Space.s)
            .frame(minHeight: TW.Size.tapTarget)
            .background(Color.twSurface1, in: Capsule())
    }
}
