import SwiftUI
import SwiftData

/// Quest-Detail (6.4): Kopf mit Ring, darunter Deliverables mit ihren Aufgaben.
struct QuestDetailView: View {
    let quest: Quest
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @State private var newTaskRequest: NewTaskRequest?
    @State private var showNewDeliverable = false
    @State private var newDeliverableName = ""
    @State private var confirmDelete = false
    @State private var showEdit = false
    @State private var showQuestHabits = false
    @State private var collapsed: Set<PersistentIdentifier> = []
    @State private var looseCollapsed = false
    @State private var editingDeliverable: Deliverable?
    @State private var editingHabit: Habit?
    @State private var habitDeliverable: Deliverable?
    @State private var dueDeliverable: Deliverable?
    @State private var inlineEditing: Deliverable?
    @State private var nameDraft = ""
    @FocusState private var nameFocused: Bool

    private struct NewTaskRequest: Identifiable {
        let id = UUID()
        let deliverable: Deliverable?
    }

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }

    private func sorted(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            if a.day != b.day { return (a.day ?? .distantFuture) < (b.day ?? .distantFuture) }
            return a.sortIndex < b.sortIndex
        }
    }

    private var questHabits: [Habit] {
        (quest.habits ?? []).filter { $0.deliverable == nil }.sorted { $0.sortIndex < $1.sortIndex }
    }

    private var looseTasks: [TaskItem] {
        sorted((quest.tasks ?? []).filter { $0.deliverable == nil })
    }

    private enum Row: Identifiable {
        case deliverable(Deliverable)
        case loose
        case task(TaskItem)
        case habit(Habit)

        var id: String {
            switch self {
            case .deliverable(let d): "deliverable-\(d.persistentModelID.hashValue)"
            case .loose: "loose"
            case .task(let t): t.uid.uuidString
            case .habit(let h): "habit-\(h.persistentModelID.hashValue)"
            }
        }
    }

    private var rows: [Row] {
        var result: [Row] = []
        for d in quest.sortedDeliverables {
            result.append(.deliverable(d))
            if !collapsed.contains(d.persistentModelID) {
                result += (d.habits ?? []).sorted { $0.sortIndex < $1.sortIndex }.map(Row.habit)
                result += sorted(d.tasks ?? []).map(Row.task)
            }
        }
        if !looseTasks.isEmpty {
            result.append(.loose)
            if !looseCollapsed { result += looseTasks.map(Row.task) }
        }
        return result
    }

    /// Ablegen einer Aufgabe: sie gehört danach zum Deliverable, dessen Kopf darüber steht (auch bei
    /// eingeklapptem Kopf). Die Reihenfolge innerhalb eines Deliverables bleibt automatisch (offen, Datum,
    /// Plan-Reihenfolge). Köpfe sind moveDisabled, sonst fängt das Ziehen der Liste ihren Langdruck
    /// (Inline-Bearbeitung) ab; als Ablageziel bleiben sie trotzdem erhalten.
    private func move(from source: IndexSet, to destination: Int) {
        let all = rows
        guard let index = source.first, case .task(let task) = all[index] else { return }
        var target: Deliverable?
        for row in all[..<destination].reversed() {
            if case .deliverable(let d) = row { target = d; break }
            if case .loose = row { break }
        }
        assign(task, to: target)
    }

    private func assign(_ task: TaskItem, to target: Deliverable?) {
        let group = app.selected.contains(task.uid)
            ? (quest.tasks ?? []).filter { app.selected.contains($0.uid) } : [task]
        let previous = group.filter { $0.deliverable != target }.map { ($0, $0.deliverable) }
        guard !previous.isEmpty else { return }
        for (item, _) in previous { item.deliverable = target }
        toasts.show("Zu „\(target?.name ?? "Ohne Mission")“ verschoben") {
            for (item, original) in previous { item.deliverable = original }
        }
    }

    var body: some View {
        List {
            header
                #if os(macOS)
                .listRowInsets(EdgeInsets(top: TW.Space.xs, leading: 0, bottom: TW.Space.xs, trailing: 0))
                #else
                .listRowInsets(EdgeInsets(top: TW.Space.xs, leading: TW.Space.m, bottom: TW.Space.xs, trailing: TW.Space.m))
                #endif
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if !questHabits.isEmpty {
                Section {
                    ForEach(questHabits) { habit in
                        habitRow(habit)
                    }
                } header: {
                    SectionHeader(title: "Habits")
                }
            }

            // Köpfe und Aufgaben stehen als flache Zeilen in einem ForEach: so kann .onMove Aufgaben über
            // Deliverables hinweg verschieben (move), Köpfe haben Wisch-Aktionen, und eingeklappte
            // Deliverables lassen nur ihre Aufgaben weg, der Kopf bleibt Ablageziel.
            ForEach(rows) { row in
                switch row {
                case .deliverable(let d):
                    deliverableHeader(d)
                        .moveDisabled(true)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .leading) {
                            Button("Löschen", systemImage: Icon.delete, role: .destructive) { delete(d) }
                                .tint(.twDanger)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Frist", systemImage: Icon.week) { dueDeliverable = d }
                                .tint(.twAccent)
                            Button("Bearbeiten", systemImage: Icon.edit) { editingDeliverable = d }
                        }
                case .loose:
                    Button {
                        withAnimation(.snappy) { looseCollapsed.toggle() }
                    } label: {
                        HStack(spacing: TW.Space.xs) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(looseCollapsed ? 0 : 90))
                                .font(.twMeta)
                                .foregroundStyle(Color.twTextSecondary)
                            SectionHeader(title: "Ohne Mission (\(looseTasks.count))")
                        }
                        .contentShape(Rectangle())
                    }
                    .twPlainButtonStyle()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                case .task(let task):
                    #if os(iOS)
                    if task.deliverable == nil {
                        TaskRow(task: task, showsDate: true)
                            .moveDisabled(true)
                            .onDrag { NSItemProvider(object: task.uid.uuidString as NSString) }
                    } else {
                        TaskRow(task: task, showsDate: true, hidesDeliverable: true)
                    }
                    #else
                    TaskRow(task: task, showsDate: true, hidesDeliverable: true)
                    #endif
                case .habit(let habit):
                    habitRow(habit)
                }
            }
            .onMove(perform: move)

            Button {
                newDeliverableName = ""
                showNewDeliverable = true
            } label: {
                newDeliverableRow
            }
            .twPlainButtonStyle()
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .padding(.vertical, TW.Space.s)
            #if os(macOS)
            // Platz für Plus und Timer-Pille; contentMargins wirkt am Mac bei dieser Liste nicht.
            .padding(.bottom, TW.Size.addButton + TW.Space.m)
            #endif
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Gepushte Ansicht: Platz für Timer-Pille, Tab-Leiste und Plus-Knopf, wie auf Start.
        .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        // Auf breiten Mac-Fenstern nicht über die ganze Breite ziehen, damit Ring und Plus beim Inhalt bleiben.
        .frame(maxWidth: TW.Size.listMaxWidth)
        .frame(maxWidth: .infinity)
        .background(Color.twBackground)
        .navigationTitle(quest.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title) // steht groß im Kopf
        #endif
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { moreMenu }
        }
        #endif
        .sheet(isPresented: $showEdit) { NewQuestSheet(quest: quest) }
        .sheet(item: $editingDeliverable) { DeliverableSheet(deliverable: $0) }
        .sheet(item: $editingHabit) { HabitEditSheet(habit: $0) }
        .sheet(item: $dueDeliverable) { d in
            VStack(spacing: TW.Space.s) {
                TWDatePopover(selection: Binding(
                    get: { d.dueDate ?? Day.today },
                    set: { d.dueDate = Calendar.current.startOfDay(for: $0) }
                ), onPick: { dueDeliverable = nil })
                if d.dueDate != nil {
                    Button("Frist entfernen", role: .destructive) {
                        d.dueDate = nil
                        dueDeliverable = nil
                    }
                    .padding(.bottom, TW.Space.m)
                }
            }
            .presentationDetents([.medium])
        }
        .sheet(item: $newTaskRequest) { request in
            TaskEditSheet(quest: quest, deliverable: request.deliverable)
        }
        .alert("Neue Mission", isPresented: $showNewDeliverable) {
            TextField("z. B. „Klickbarer Prototyp“", text: $newDeliverableName)
            Button("Abbrechen", role: .cancel) {}
            Button("Anlegen") {
                let name = newDeliverableName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                context.insert(Deliverable(name: name, quest: quest))
            }
            .disabled(newDeliverableName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Eine Mission ist ein konkretes Ergebnis innerhalb der Vision.")
        }
        .confirmationDialog("„\(quest.name)“ löschen?", isPresented: $confirmDelete) {
            Button("Vision löschen", role: .destructive) {
                context.delete(quest)
                dismiss()
            }
        } message: {
            Text("Missionen werden gelöscht. Aufgaben bleiben unter „Sonstiges“ erhalten.")
        }
    }

    /// Löscht nur das Deliverable; die Aufgaben bleiben in der Quest (ohne Deliverable). Undo legt es neu an.
    private func delete(_ d: Deliverable) {
        let name = d.name, createdAt = d.createdAt, dueDate = d.dueDate, completedAt = d.completedAt
        let tasks = d.tasks ?? []
        let habits = d.habits ?? []
        context.delete(d)
        toasts.show("„\(name)“ gelöscht") {
            let restored = Deliverable(name: name, quest: quest)
            restored.createdAt = createdAt
            restored.dueDate = dueDate
            restored.completedAt = completedAt
            context.insert(restored)
            for task in tasks where !task.isDeleted { task.deliverable = restored }
            for habit in habits where !habit.isDeleted { habit.deliverable = restored }
        }
    }

    /// Wie bei Quest: kurz innehalten, Stunden bleiben in den Auswertungen. Ohne Konfetti (Design-System 1).
    private func completeQuest() {
        quest.completedAt = .now
        let q = quest
        toasts.show("Halte kurz inne. Du hast es geschafft.") { q.completedAt = nil }
    }

    /// Quest-Aktionen. iPhone: Navigationsleiste; Mac: im Kopf, damit die Fensterleiste nicht überläuft (»).
    private var moreMenu: some View {
        Menu {
            Button("Vision bearbeiten", systemImage: Icon.edit) { showEdit = true }
            Button("Aufgabe hinzufügen", systemImage: Icon.add) {
                newTaskRequest = NewTaskRequest(deliverable: nil)
            }
            Button("Mission hinzufügen", systemImage: "shippingbox") {
                newDeliverableName = ""
                showNewDeliverable = true
            }
            Button("Habit hinzufügen", systemImage: Icon.habit) { showQuestHabits = true }
            Divider()
            if quest.isActive {
                Button("Vision abschließen", systemImage: Icon.completeQuest, action: completeQuest)
            } else {
                Button("Wieder aktivieren", systemImage: Icon.reopen) { quest.completedAt = nil }
            }
            Button("Vision löschen", systemImage: Icon.delete, role: .destructive) {
                confirmDelete = true
            }
        } label: {
            Label("Mehr", systemImage: Icon.more)
        }
        .popover(isPresented: $showQuestHabits) {
            HabitPanel(mode: .quest(quest)) { showQuestHabits = false }
                .presentationCompactAdaptation(.popover)
        }
    }

    private var header: some View {
        let tile = QuestTile(quest: quest, size: TW.Size.questTileLarge)
        let shortName = quest.compactName
        let title = VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(quest.name).font(.twLargeTitle)
            if shortName != quest.name {
                Text(shortName)
                    .font(.twSubheadline.weight(.semibold))
                    .foregroundStyle(Color.twTextSecondary)
                    .accessibilityLabel("Kurztitel: \(shortName)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        let total = "\(TWFormat.duration(quest.trackedTime(since: .distantPast))) erfasst"
        let week = "\(TWFormat.duration(quest.trackedTime(since: weekStart))) diese Woche"
        let details = VStack(alignment: .leading, spacing: TW.Space.xxs) {
            if let done = quest.completedAt {
                Text("Abgeschlossen am \(TWFormat.dayMonth(done))")
            } else if let target = quest.targetDate {
                Text("bis \(TWFormat.dayMonth(target))")
            }
            ViewThatFits(in: .horizontal) {
                Text("\(total) · \(week)")
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    Text(total)
                    Text(week)
                }
            }
        }
        .font(.twMeta)
        .foregroundStyle(Color.twTextSecondary)

        return ViewThatFits(in: .horizontal) {
            if !typeSize.isAccessibilitySize {
                HStack(spacing: TW.Space.m) {
                    tile
                    VStack(alignment: .leading, spacing: TW.Space.xxs) {
                        title
                        details
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    headerControls(ringSize: TW.Size.ringLarge)
                }
            }
            VStack(alignment: .leading, spacing: TW.Space.xs) {
                title
                HStack(spacing: TW.Space.s) {
                    QuestTile(quest: quest, size: TW.Size.questTile)
                    if !typeSize.isAccessibilitySize {
                        details.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer(minLength: 0)
                    }
                    headerControls(ringSize: typeSize.isAccessibilitySize ? TW.Size.ringLarge : TW.Size.ringMedium)
                }
                if typeSize.isAccessibilitySize { details }
            }
        }
    }

    @ViewBuilder private func headerControls(ringSize: CGFloat) -> some View {
        #if os(macOS)
        moreMenu
            .menuStyle(.button)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .menuIndicator(.hidden)
            .labelStyle(.iconOnly)
            .twHoverHighlight(in: Circle(), outset: TW.Space.xs)
        #endif
        ProgressRingTW(value: quest.progress, color: quest.color.color, size: ringSize)
            .overlay {
                Text("\(Int(quest.progress * 100)) %")
                    .font(ringSize == TW.Size.ringMedium ? .twCaption : .twMeta)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .monospacedDigit()
                    .foregroundStyle(Color.twTextSecondary)
            }
    }

    private func habitRow(_ habit: Habit) -> some View {
        Label(habit.name, systemImage: Icon.habit)
            .font(.twTask)
            .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.s), outset: TW.Space.xxs)
            .onTapGesture { editingHabit = habit }
            .onDrag {
                app.tray.beginDrag(habit)
                return NSItemProvider(object: AblageTray.habitPayload as NSString)
            }
            .swipeActions {
                Button("Löschen", systemImage: Icon.delete, role: .destructive) { context.delete(habit) }
            }
            .contextMenu {
                Button("Bearbeiten", systemImage: Icon.edit) { editingHabit = habit }
                Button("Löschen", systemImage: Icon.delete, role: .destructive) { context.delete(habit) }
            }
    }

    private func deliverableHeader(_ d: Deliverable) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack(alignment: .center, spacing: TW.Space.s) {
                DeliverableCheck(deliverable: d)
                HStack(spacing: TW.Space.s) {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(collapsed.contains(d.persistentModelID) ? 0 : 90))
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: TW.Space.xs) {
                        if isInlineEditing(d) {
                            TextField("Name", text: $nameDraft)
                                .font(.twSection)
                                .textFieldStyle(.plain)
                                .focused($nameFocused)
                                .submitLabel(.done)
                                .onSubmit(commitInlineEdit)
                                .onChange(of: nameFocused) { _, focused in
                                    if !focused && isInlineEditing(d) { commitInlineEdit() }
                                }
                        } else {
                            Text(d.name).font(.twSection)
                                .foregroundStyle(d.completedAt == nil ? Color.twTextPrimary : Color.twTextSecondary)
                                .strikethrough(d.completedAt != nil, color: .twTextSecondary)
                        }
                        if d.completedAt == nil && d.isComplete {
                            Text("Fertig").font(.twMeta).foregroundStyle(Color.twSuccess)
                        }
                    }
                    Text("\(d.doneCount) von \(d.totalCount) · \(TWFormat.duration(d.trackedTime)) erfasst")
                        .font(.twMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                    if let due = d.dueDate {
                        Label(d.isOverdue ? "Überfällig seit \(TWFormat.dayMonth(due))" : "bis \(TWFormat.dayMonth(due))",
                              systemImage: Icon.week)
                            .font(.twMeta)
                            .foregroundStyle(d.isOverdue ? Color.twDanger : Color.twTextSecondary)
                    }
                }
                Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.s), outset: TW.Space.xxs)
                .onTapGesture {
                    guard !isInlineEditing(d) else { return }
                    withAnimation(.snappy) {
                        if collapsed.contains(d.persistentModelID) { collapsed.remove(d.persistentModelID) }
                        else { collapsed.insert(d.persistentModelID) }
                    }
                }
                .onLongPressGesture {
                    nameDraft = d.name
                    inlineEditing = d
                    nameFocused = true
                }
                .accessibilityLabel("\(d.name) ein- oder ausklappen")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(named: "Bearbeiten") {
                    nameDraft = d.name
                    inlineEditing = d
                    nameFocused = true
                }
                if isInlineEditing(d) {
                    Button {
                        dueDeliverable = d
                    } label: {
                        Image(systemName: Icon.week)
                            .font(.twSection)
                            .foregroundStyle(d.dueDate == nil ? Color.twAccentText : Color.twTextPrimary)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                            .background(Color.twAccent.opacity(TW.Size.accentTint), in: Circle())
                            .contentShape(Circle())
                    }
                    .twPlainButtonStyle(in: Circle())
                    .accessibilityLabel("Frist für \(d.name)")
                    Button("Fertig", action: commitInlineEdit)
                        .font(.twMeta)
                        .twPlainButtonStyle(outset: TW.Space.xxs)
                        .foregroundStyle(Color.twAccentText)
                        .frame(minHeight: TW.Size.tapTarget)
                } else {
                Menu {
                    Button("Bearbeiten", systemImage: Icon.edit) { editingDeliverable = d }
                    Button("Habit hinzufügen", systemImage: Icon.habit) { habitDeliverable = d }
                    Button("Löschen", systemImage: Icon.delete, role: .destructive) { delete(d) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.twSection)
                        .foregroundStyle(Color.twTextSecondary)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .contentShape(Rectangle())
                }
                .twPlainButtonStyle()
                .accessibilityLabel("Aktionen für \(d.name)")
                .popover(isPresented: Binding(
                    get: { habitDeliverable?.persistentModelID == d.persistentModelID },
                    set: { if !$0 { habitDeliverable = nil } }
                )) {
                    HabitPanel(mode: .deliverable(d)) { habitDeliverable = nil }
                        .presentationCompactAdaptation(.popover)
                }
                Button {
                    newTaskRequest = NewTaskRequest(deliverable: d)
                } label: {
                    Image(systemName: Icon.add)
                        .font(.twSection)
                        .foregroundStyle(Color.twAccentText)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .background(Color.twAccent.opacity(TW.Size.accentTint), in: Circle())
                        .contentShape(Circle())
                }
                .twPlainButtonStyle(in: Circle())
                .accessibilityLabel("Aufgabe zu \(d.name) hinzufügen")
                }
            }
            ProgressBarTW(value: d.progress, color: quest.color.color)
        }
        .textCase(nil)
        .padding(.top, TW.Space.m)
        .padding(.bottom, TW.Space.xs)
        .onDrop(of: [.plainText], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            provider.loadObject(ofClass: NSString.self) { object, _ in
                let raw = object as? String
                Task { @MainActor in
                    guard let raw, let uid = UUID(uuidString: raw),
                          let task = looseTasks.first(where: { $0.uid == uid }) else { return }
                    assign(task, to: d)
                }
            }
            return true
        }
    }

    private func isInlineEditing(_ d: Deliverable) -> Bool {
        inlineEditing?.persistentModelID == d.persistentModelID
    }

    /// Beendet die Inline-Bearbeitung (Fertig, Return oder Fokusverlust); leerer Name wird verworfen.
    private func commitInlineEdit() {
        guard let d = inlineEditing else { return }
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty && name != d.name {
            d.name = name
            do { try context.save() }
            catch { toasts.show("Mission konnte nicht gespeichert werden") }
        }
        inlineEditing = nil
        nameFocused = false
    }

    /// Gestrichelte Zeile am Ende wie „+ Neue Quest“ in der Übersicht.
    private var newDeliverableRow: some View {
        Label("Mission hinzufügen", systemImage: Icon.add)
            .font(.twTask)
            .foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, minHeight: TW.Size.quickInputHeight)
            .overlay {
                RoundedRectangle.tw(TW.Radius.card)
                    .strokeBorder(Color.twHairline, style: StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
            }
            .contentShape(RoundedRectangle.tw(TW.Radius.card))
    }
}
