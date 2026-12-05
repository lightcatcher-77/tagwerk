import SwiftUI
import SwiftData

/// Knopf für Habits (Start, Plan, Quest-Detail): öffnet die Liste der Habits.
/// iPhone: unten links gegenüber vom Plus (ControlLayer); Mac: im Kopf der Ansicht.
struct HabitButton: View {
    var mode: HabitPanel.Mode
    var compact = false   // Mac: kleines Symbol statt großem Glas-Knopf
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            if compact {
                Image(systemName: Icon.habit)
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(width: TW.Size.chipLarge, height: TW.Size.chipLarge)
            } else {
                Image(systemName: Icon.habit)
                    .font(.twSection)
                    .frame(width: TW.Size.addButton, height: TW.Size.addButton)
            }
        }
        .modifier(HabitButtonStyle(compact: compact))
        .accessibilityLabel("Habits")
        .popover(isPresented: $open) {
            HabitPanel(mode: mode) { open = false }
                .presentationCompactAdaptation(.popover)
        }
    }
}

private struct HabitButtonStyle: ViewModifier {
    let compact: Bool
    func body(content: Content) -> some View {
        if compact {
            content.buttonStyle(.plain)
        } else {
            content.buttonStyle(.glass).buttonBorderShape(.circle)
        }
    }
}

/// Liste der Habits. Start: Habits für heute wählen (oben/unten in die Liste). Plan: zusätzlich
/// Wochentage wählen, die Habits kommen in jeden gewählten Tag. Quest: neue Habits anlegen und
/// vorhandene der Quest zuordnen.
struct HabitPanel: View {
    enum Mode {
        case today, week, quest(Quest)
    }

    let mode: Mode
    var onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @State private var selected: Set<PersistentIdentifier> = []
    @State private var days: Set<Date> = [Day.today]
    @State private var atTop = false
    @State private var newName = ""
    @FocusState private var newFocused: Bool

    private var weekDays: [Date] { (0..<7).map { Day.adding($0) } }

    /// In der Quest nur Habits anderer Quests bzw. ohne Quest (zum Zuordnen); sonst alle.
    private var listed: [Habit] {
        if case .quest(let quest) = mode { return habits.filter { $0.quest?.persistentModelID != quest.persistentModelID } }
        return habits
    }
    private var targetDays: [Date] {
        if case .week = mode { return weekDays.filter(days.contains) }
        return [Day.today]
    }
    private var presetQuest: Quest? {
        if case .quest(let quest) = mode { return quest }
        return nil
    }
    private var isQuestMode: Bool { presetQuest != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            if case .week = mode { dayChips }
            if !isQuestMode { positionToggle }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(listed) { habit in row(habit) }
                }
            }
            .frame(maxHeight: 260)
            if listed.isEmpty {
                Text(isQuestMode ? "Keine weiteren Habits." : "Noch keine Habits. Lege unten den ersten an.")
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            newField
            if !isQuestMode {
                Button(action: add) {
                    Text(addTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(.twAccent)
                .disabled(selected.isEmpty || targetDays.isEmpty)
            }
        }
        .padding(TW.Space.m)
        .frame(width: 300)
    }

    private var addTitle: String {
        if case .week = mode { return "Zu \(targetDays.count) \(targetDays.count == 1 ? "Tag" : "Tagen") hinzufügen" }
        return "Heute hinzufügen"
    }

    private var dayChips: some View {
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
                    .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget)
                    .foregroundStyle(on ? Color.twOnAccent : Color.twTextPrimary)
                    .background(on ? Color.twAccent : Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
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
                .buttonStyle(.plain)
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
                toasts.show("„\(habit.name)“ zur Quest hinzugefügt")
            } else if on {
                selected.remove(habit.persistentModelID)
            } else {
                selected.insert(habit.persistentModelID)
            }
        } label: {
            HStack(spacing: TW.Space.s) {
                if !isQuestMode {
                    Image(systemName: on ? Icon.selected : Icon.unselected)
                        .foregroundStyle(on ? Color.twAccent : Color.twTextSecondary)
                }
                Text(habit.name).font(.twTask).foregroundStyle(Color.twTextPrimary)
                Spacer(minLength: 0)
                if let quest = habit.quest {
                    Circle().fill(quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                    Text(quest.name).font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                }
            }
            .frame(minHeight: TW.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var newField: some View {
        HStack(spacing: TW.Space.xs) {
            TextField("Neuer Habit …", text: $newName)
                .font(.twTask).textFieldStyle(.plain)
                .focused($newFocused)
                .onSubmit(create)
            Button(action: create) {
                Image(systemName: Icon.add)
                    .font(.twCaption.weight(.semibold))
                    .foregroundStyle(Color.twOnAccent)
                    .frame(width: TW.Size.chipSmall, height: TW.Size.chipSmall)
                    .background(Color.twAccent, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Habit anlegen")
        }
        .padding(.leading, TW.Space.s)
        .padding(.trailing, TW.Space.xxs)
        .frame(minHeight: TW.Size.inputHeight)
        .overlay {
            RoundedRectangle.tw(TW.Radius.s)
                .strokeBorder(Color.twHairline, style: StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let habit = Habit(name: name, quest: presetQuest)
        context.insert(habit)
        if !isQuestMode { selected.insert(habit.persistentModelID) }
        newName = ""
        newFocused = true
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
                let task = TaskItem(title: habit.name, day: day, quest: habit.quest)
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
