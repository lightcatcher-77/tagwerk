import SwiftUI
import SwiftData

/// Liste der Habits. Start: Habits für heute wählen (oben/unten in die Liste). Plan: zusätzlich
/// Wochentage wählen, die Habits kommen in jeden gewählten Tag. Quest: neue Habits anlegen und
/// vorhandene der Quest zuordnen.
struct HabitPanel: View {
    enum Mode {
        case today, week, quest(Quest), deliverable(Deliverable)
    }

    let mode: Mode
    var onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @State private var selected: Set<PersistentIdentifier> = []
    @State private var days: Set<Date> = [Day.today]
    @State private var atTop = false
    @State private var newName = ""
    @State private var newMinutes = "30"
    @State private var editingHabit: Habit?
    @FocusState private var newFocused: Bool

    private var weekDays: [Date] { (0...7).map { Day.adding($0) } }

    /// In der Quest nur Habits anderer Quests bzw. ohne Quest (zum Zuordnen); sonst alle.
    private var listed: [Habit] {
        if case .quest(let quest) = mode { return habits.filter { $0.quest?.persistentModelID != quest.persistentModelID } }
        if case .deliverable(let deliverable) = mode { return habits.filter { $0.deliverable?.persistentModelID != deliverable.persistentModelID } }
        return habits
    }
    private var targetDays: [Date] {
        if case .week = mode { return weekDays.filter(days.contains) }
        return [Day.today]
    }
    private var presetQuest: Quest? {
        if case .quest(let quest) = mode { return quest }
        if case .deliverable(let deliverable) = mode { return deliverable.quest }
        return nil
    }
    private var presetDeliverable: Deliverable? {
        if case .deliverable(let deliverable) = mode { return deliverable }
        return nil
    }
    private var isQuestMode: Bool { presetQuest != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            ScrollView {
                VStack(alignment: .leading, spacing: TW.Space.m) {
                    newField
                    if case .week = mode { dayChips }
                    if !listed.isEmpty {
                        Text(isQuestMode ? "Habits zuordnen" : "Habits auswählen")
                            .font(.twSection)
                        VStack(spacing: TW.Space.xs) {
                            ForEach(listed) { habit in row(habit) }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !isQuestMode {
                positionToggle
                Button(action: add) {
                    Text(addTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                .tint(.twAccent)
                .disabled(selected.isEmpty || targetDays.isEmpty)
            }
        }
        .padding(TW.Space.m)
        #if os(macOS)
        .frame(width: TW.Size.sheetMinWidth, height: TW.Size.sheetMinHeight)
        #else
        .frame(idealWidth: TW.Size.sheetMinWidth, maxWidth: .infinity,
               idealHeight: TW.Size.sheetMinHeight, maxHeight: .infinity, alignment: .top)
        #endif
        .sheet(item: $editingHabit) { HabitEditSheet(habit: $0) }
    }

    private var addTitle: String {
        if case .week = mode { return "Zu \(targetDays.count) \(targetDays.count == 1 ? "Tag" : "Tagen") hinzufügen" }
        return "Heute hinzufügen"
    }

    private var dayChips: some View {
        ScrollView(.horizontal) {
        HStack(spacing: TW.Space.xxs) {
            ForEach(weekDays, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.remove(day) } else { days.insert(day) }
                } label: {
                    VStack(spacing: 0) {
                        Text(day.formatted(.dateTime.weekday(.short))).font(.twCaption)
                        Text(day.formatted(.dateTime.day())).font(.twMeta).monospacedDigit()
                    }
                    .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    .foregroundStyle(on ? Color.twOnAccent : Color.twTextPrimary)
                    .background(on ? Color.twAccent : Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
                }
                .twPlainButtonStyle()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        }
        .scrollIndicators(.hidden)
    }

    /// Wie bei der Schnelleingabe: oben oder unten in die Tagesliste.
    private var positionToggle: some View {
        HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { top in
                let on = atTop == top
                Button { atTop = top } label: {
                    Label(top ? "Oben" : "Unten", systemImage: top ? Icon.insertTop : Icon.insertBottom)
                        .font(.twCaption)
                        .frame(maxWidth: .infinity, minHeight: TW.Size.chipLarge)
                        .background(on ? Color.twSurface2 : Color.clear, in: RoundedRectangle.tw(TW.Radius.xs))
                        .foregroundStyle(on ? Color.twTextPrimary : Color.twTextSecondary)
                }
                .twPlainButtonStyle()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background(Color.twSurface2.opacity(0.5), in: RoundedRectangle.tw(TW.Radius.xs))
    }

    private func row(_ habit: Habit) -> some View {
        let on = selected.contains(habit.persistentModelID)
        return Button {
            if isQuestMode {
                habit.quest = presetQuest
                habit.deliverable = presetDeliverable
                toasts.show("„\(habit.name)“ hinzugefügt")
            } else if on {
                selected.remove(habit.persistentModelID)
            } else {
                selected.insert(habit.persistentModelID)
            }
        } label: {
            HStack(spacing: TW.Space.s) {
                if !isQuestMode {
                    Image(systemName: on ? Icon.selected : Icon.unselected)
                        .foregroundStyle(on ? Color.twAccentText : Color.twTextSecondary)
                        .twCheckboxPointer()
                }
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    Text(habit.name).font(.twTask).foregroundStyle(Color.twTextPrimary)
                    if let quest = habit.quest {
                        HStack(spacing: TW.Space.dot) {
                            Circle().fill(quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                            Text(quest.name).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                        }
                    }
                }
                Spacer(minLength: 0)
                Text(TWFormat.duration(minutes: habit.durationMinutes)).monospacedDigit().font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .fixedSize()
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: TW.Size.tapTarget)
            .padding(.horizontal, TW.Space.s)
            .padding(.vertical, TW.Space.xs)
            .background(on ? Color.twAccent.opacity(0.16) : Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.s))
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .contextMenu {
            Button("Habit bearbeiten", systemImage: Icon.edit) { editingHabit = habit }
        }
        .onDrag {
            app.tray.beginDrag(habit)
            return NSItemProvider(object: AblageTray.habitPayload as NSString)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var newField: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            Text("Neuer Habit").font(.twSection)
            TextField("Name des Habits", text: $newName)
                .font(.twTask).textFieldStyle(.plain)
                .focused($newFocused)
                .onSubmit(create)
                .frame(minHeight: TW.Size.tapTarget)
            Divider()
            HStack(spacing: TW.Space.s) {
                HabitDurationField(text: $newMinutes)
                Spacer(minLength: 0)
                Button("Anlegen", action: create)
                    .buttonStyle(.glassProminent)
                    .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                    .tint(.twAccent)
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              HabitDurationField.minutes(newMinutes) == nil)
            }
        }
        .padding(TW.Space.s)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.card))
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let minutes = HabitDurationField.minutes(newMinutes) else { return }
        let habit = Habit(name: name, quest: presetQuest, deliverable: presetDeliverable, durationMinutes: minutes)
        context.insert(habit)
        try? context.save()
        if !isQuestMode { selected.insert(habit.persistentModelID) }
        newName = ""
        newFocused = false
    }

    /// Legt je Habit und Tag eine Aufgabe an; ein Habit, das an dem Tag schon steht (auch erledigt), wird übersprungen.
    private func add() {
        let chosen = habits.filter { selected.contains($0.persistentModelID) }
        var first = FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.sortIndex)])
        first.fetchLimit = 1
        let lowest = (try? context.fetch(first))?.first?.sortIndex ?? 0
        let now = Int(Date.now.timeIntervalSince1970)
        var created: [TaskItem] = []
        for day in targetDays {
            for habit in chosen {
                let exists = (habit.instances ?? []).contains { $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }
                if exists { continue }
                let task = TaskItem(title: habit.name, day: day, quest: habit.quest, deliverable: habit.deliverable)
                task.habit = habit
                context.insert(task)
                task.sortIndex = atTop ? lowest - chosen.count + created.count : now + created.count
                created.append(task)
            }
        }
        if created.isEmpty {
            toasts.show("Schon in der Liste")
        } else {
            toasts.show(created.count == 1 ? "Habit hinzugefügt" : "\(created.count) Habits hinzugefügt") {
                for task in created where !task.isDeleted { context.delete(task) }
            }
        }
        onClose()
    }
}

private struct HabitDurationField: View {
    @Binding var text: String

    static func minutes(_ text: String) -> Int? {
        guard text.allSatisfy(\.isNumber), let value = Int(text), (5...480).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            HStack(spacing: TW.Space.xs) {
                Text("Dauer")
                TextField("30", text: $text)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .textFieldStyle(.plain)
                    .labelsHidden()
                    .multilineTextAlignment(.center)
                    .monospacedDigit()
                    .frame(width: TW.Size.tapTarget + TW.Space.m, height: TW.Size.tapTarget)
                    .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
                    .accessibilityLabel("Dauer in Minuten")
                Text("Min.")
            }
            .font(.twBody)
            if Self.minutes(text) == nil {
                Text("5 bis 480 Minuten eingeben").font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
        }
    }
}

/// Habit anlegen (`habit` nil) bzw. bearbeiten: Name, Dauer, Quest und Symbol.
struct HabitEditSheet: View {
    let habit: Habit?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \Quest.sortIndex) private var quests: [Quest]
    @State private var name: String
    @State private var minutes: String
    @State private var quest: Quest?
    @State private var symbol: String
    @State private var confirmDelete = false

    private static let symbols = [Icon.habit, "book", "figure.mind.and.body", "pianokeys", "figure.run", "dumbbell",
                                  "drop", "fork.knife", "bed.double", "leaf", "pencil", "brain.head.profile"]

    init(habit: Habit?) {
        self.habit = habit
        _name = State(initialValue: habit?.name ?? "")
        _minutes = State(initialValue: String(habit?.durationMinutes ?? 30))
        _quest = State(initialValue: habit?.quest)
        _symbol = State(initialValue: habit?.symbol ?? Icon.habit)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Name", text: $name)
                    HabitDurationField(text: $minutes)
                    Picker("Vision", selection: $quest) {
                        Text("Ohne Vision").tag(Quest?.none)
                        ForEach(quests.filter { $0.isActive || $0 == quest }) { Text($0.name).tag(Quest?.some($0)) }
                    }
                    Section("Symbol") { symbolGrid }
                    if habit != nil {
                        Button("Habit löschen", role: .destructive) { confirmDelete = true }
                    }
                }
                .twFormRows()
            }
            .twFormBackground()
            .formStyle(.grouped)
            .navigationTitle(habit == nil ? "Neuer Habit" : "Habit bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(habit == nil ? "Anlegen" : "Sichern", action: save)
                        .disabled(trimmedName.isEmpty || HabitDurationField.minutes(minutes) == nil)
                }
            }
            .confirmationDialog("„\(habit?.name ?? "")“ löschen?", isPresented: $confirmDelete) {
                Button("Habit löschen", role: .destructive, action: delete)
            } message: {
                Text("Der Verlauf im Habit-Tracker geht verloren. Erledigte Aufgaben bleiben erhalten.")
            }
        }
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }

    private var symbolGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: TW.Space.xs) {
            ForEach(Self.symbols, id: \.self) { name in
                let on = name == symbol
                Button { symbol = name } label: {
                    Image(systemName: name)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .foregroundStyle(on ? Color.twOnAccent : Color.twTextPrimary)
                        .background(on ? Color.twAccent : Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
                }
                .twPlainButtonStyle()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, TW.Space.xs)
    }

    private func save() {
        guard let minutes = HabitDurationField.minutes(minutes) else { return }
        let target: Habit
        if let habit {
            target = habit
            // Ein Deliverable gehört immer zur Quest des Habits.
            if habit.quest != quest { habit.deliverable = nil }
        } else {
            target = Habit(name: trimmedName, quest: nil)
            context.insert(target)
        }
        target.name = trimmedName
        target.durationMinutes = minutes
        target.quest = quest
        target.symbol = symbol
        // Der gesicherte Habit soll sichtbar bleiben, auch wenn der Quest-Filter ihn ausblenden würde.
        if !app.habitFilter.shows(target) { app.habitFilter = .all }
        dismiss()
    }

    private func delete() {
        guard let habit else { return }
        app.habitPath.removeAll { $0 == .habit(habit) }
        app.habitFilter = .all
        context.delete(habit)
        dismiss()
    }
}
