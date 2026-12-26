import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Kein Datum“ für Aufgaben ohne Datum. Am Mac steht sie
/// als ausklappbare Seitenleiste links, damit sie neben jedem Tag zum Ziehen bereitliegt.
/// iPhone: Liste mit einem Kopf pro Tag; Halten und Ziehen sortiert Aufgaben und verschiebt sie zwischen Tagen.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let reminders = DeviceReminderStore.shared
    @State private var activeNoteDayID: String?
    @State private var collapsedSections: Set<String> = []
    @State private var dropTarget: PlanDropTarget?
    @State private var dropFeedbackStep = 0
    @State private var headerHeight: CGFloat = 0
    @State private var headerIsNarrow = false
    /// Zählt hoch, wenn „Heute“ gedrückt wird; Board und Liste scrollen darauf zu heute.
    @State private var jumpToToday = 0
    @AppStorage("planHideCompleted") private var hideCompleted = false

    private var usesBoard: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    private var backlog: [TaskItem] {
        allTasks.filter { $0.day == nil && !$0.isDone && showsInPlan($0) }
            .sorted { $0.sortIndex < $1.sortIndex }
    }

    private var later: [TaskItem] {
        let lastDay = Day.planDays.last ?? Day.today
        return allTasks.filter { !$0.isDone && showsInPlan($0) && ($0.day.map { $0 > lastDay } ?? false) }
            .sorted { ($0.day ?? .distantFuture, $0.sortIndex) < ($1.day ?? .distantFuture, $1.sortIndex) }
    }

    private func showsInPlan(_ task: TaskItem) -> Bool {
        guard SystemFocusFilter.shared.shows(task.quest) else { return false }
        guard let quest = app.effectiveQuestFilter else { return true }
        return task.quest?.persistentModelID == quest
    }

    /// Wie bei Quest: offene Aufgaben stehen an ihrem Tag, Erledigtes an dem Tag, an dem es
    /// erledigt wurde. Vergangene Tage zeigen nur Erledigtes (Offenes rutscht auf Start nach heute).
    private func tasks(on day: Date) -> [TaskItem] {
        let isPast = day < Day.today
        let shown = allTasks.filter { showsInPlan($0) }
        let open: [TaskItem] = isPast ? [] : shown.filter { task in
            !task.isDone && task.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
        }
        let done = hideCompleted ? [] : shown.filter {
            $0.isDone && Day.contains($0.doneAt ?? .distantPast, in: day)
        }
        return open + done.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }

    var body: some View {
        Group {
            #if os(iOS)
            Group {
                if usesBoard { board } else { list }
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                planHeader
                    .overlay {
                        // Auf dem Kopf losgelassen: Zug beenden, sonst meldet ihn niemand als abgebrochen.
                        if !usesBoard && app.tray.isDragging {
                            Color.clear
                                .contentShape(Rectangle())
                                .onDrop(of: [.plainText], isTargeted: nil) { _, _ in
                                    app.tray.finishDrag(reopen: app.tray.dragStartedInTray)
                                    return false
                                }
                        }
                    }
            }
            #else
            if usesBoard {
                VStack(alignment: .leading, spacing: 0) {
                    planHeader
                    board.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                list
                    .overlay(alignment: .top) {
                        planHeader
                            .background {
                                Color.twBackground
                                .ignoresSafeArea(edges: .top)
                                .allowsHitTesting(false)
                            }
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    }
            }
            #endif
        }
        .background {
            Color.twBackground
            PageGlow(placement: .plan)
        }
        .navigationTitle("Plan")
        #if os(iOS)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !usesBoard, activeNoteDayID != nil {
                QuickInputBar(day: inputDay, placeholderText: "Aufgabe hinzufügen …",
                              closeOnSubmit: true, dockedAboveKeyboard: true) {
                    closeInput()
                }
                .id(activeNoteDayID)
                .padding(.horizontal, TW.Space.m)
                .padding(.bottom, TW.Space.xs)
                .background(Color.twBackground)
            }
        }
        #endif
        .onAppear(perform: syncTray)
        .onChange(of: backlog.map(\.uid)) { syncTray() }
        .onChange(of: reminders.reminders.map { "\($0.id):\($0.due.timeIntervalSince1970)" }) { syncTray() }
        .onChange(of: usesBoard) { syncTray() }
        .onChange(of: app.section) { syncTray() }
        .onDisappear {
            closeInput()
            app.tray.release("Kein Datum")
        }
    }

    private var planHeader: some View {
        PageHeader(title: "Plan", sidebarSpacing: TW.Space.l) {
            // Wird es eng, entfällt erst der Monat; danach kürzt sich nur der Quest-Name im Filter.
            ViewThatFits(in: .horizontal) {
                if usesBoard { headerControls(showsMonth: true) }
                headerControls(showsMonth: false)
            }
            .layoutPriority(-0.5)   // erst der Titel, dann diese Zeile, zuletzt der Leerraum (-1)
        }
        // Schmales Mac-Fenster: Titel in eigener Zeile wie am iPhone.
        .environment(\.horizontalSizeClass, headerIsNarrow ? .compact : sizeClass)
        .padding(.horizontal, usesBoard ? TW.Space.l : TW.Space.m)
        .onGeometryChange(for: Bool.self) { $0.size.width < TW.Size.narrowHeader } action: { headerIsNarrow = $0 }
    }

    private func headerControls(showsMonth: Bool) -> some View {
        HStack(spacing: usesBoard ? TW.Space.m : TW.Space.s) {
            TaskFilterButtons(completedFilter: $hideCompleted)
            Button("Heute") { jumpToToday += 1 }
                .buttonStyle(.borderless)
                .twHoverHighlight(in: Capsule(), outset: TW.Space.xxs)
                .foregroundStyle(Color.twAccentText)
                .accessibilityLabel("Zu heute springen")
                .fixedSize()
            if showsMonth {
                Text(Day.today.formatted(.dateTime.month(.wide).year()))
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .fixedSize()
            }
        }
    }

    private var inputDay: Date? {
        Day.planDays.first { PlanRow.header($0).id == activeNoteDayID }
    }

    private func closeInput() {
        activeNoteDayID = nil
        app.planInputActive = false
    }

    /// iPhone: „Kein Datum“-Ablage wie die Geplant-Ablage im Kalender. Mac und iPad haben die Spalte „Kein Datum“.
    private func syncTray() {
        guard app.section == .plan else { return }
        if usesBoard {
            app.tray.release("Kein Datum")
        } else {
            app.tray.configure(title: "Kein Datum", tracksHover: false, tasks: backlog)
            // „Kein Datum“ hat kein Datum; Erinnerungen mit Fälligkeit gehören nicht in die Ablage.
            app.tray.reminders = []
        }
    }

    /// Ablegen aus der Ablage auf einen Tag: wie „Auf morgen“, mit Rückgängig-Toast.
    private func dropFromTray(_ raw: String, on day: Date) -> Bool {
        if raw == AblageTray.habitPayload { return dropHabit(on: day) }
        if raw == AblageTray.questPayload { return dropQuest(on: day) }
        if raw.hasPrefix(ReminderDrag.prefix), let reminder = app.tray.draggedReminder {
            let moved = reminder.day == day || reminders.moveToDay(reminder, day: day)
            if !moved { toasts.show(reminders.error ?? "Erinnerung konnte nicht verschoben werden") }
            app.tray.finishDrag(reopen: !moved)
            return moved
        }
        guard let uid = UUID(uuidString: raw) else { return false }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
        guard let task = try? context.fetch(descriptor).first else { return false }
        app.tray.moveTasks(task, to: day, toasts: toasts)
        return true
    }

    /// Habit aus der Ablage: Tagesaufgabe anlegen, am selben Tag nur einmal.
    private func dropHabit(on day: Date) -> Bool {
        guard let habit = app.tray.draggedHabit else { return false }
        let exists = (habit.instances ?? []).contains { $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }
        guard !exists else {
            toasts.show("„\(habit.name)“ ist an diesem Tag schon dran")
            return false
        }
        let task = TaskItem(title: habit.name, day: day, quest: habit.quest, deliverable: habit.deliverable)
        context.insert(task)
        task.habit = habit
        toasts.show("Habit „\(habit.name)“ hinzugefügt") { context.delete(task) }
        return true
    }

    /// Quest aus der Ablage: Die nächste offene Aufgabe der Quest ohne Tag kommt auf den Tag.
    private func dropQuest(on day: Date) -> Bool {
        guard let quest = app.tray.draggedQuest else { return false }
        let open = (quest.tasks ?? []).filter { !$0.isDone && $0.day == nil }.sorted { $0.sortIndex < $1.sortIndex }
        guard let task = open.first else {
            toasts.show("Keine offene Aufgabe ohne Tag in „\(quest.compactName)“")
            return false
        }
        TaskActions.move(task, to: day, toasts: toasts)
        return true
    }

    // MARK: iPhone

    /// Eine Zeile der iPhone-Liste: Tageskopf oder Aufgabe. Köpfe und Aufgaben stehen in einem
    /// gemeinsamen ForEach, damit Aufgaben direkt auf Karten oder Tagesköpfe gezogen werden können.
    private enum PlanRow: Identifiable {
        case header(Date?)
        case task(TaskItem, day: Date?)
        case reminder(DeviceReminder)
        case laterHeader
        case laterTask(TaskItem)

        var id: String {
            switch self {
            case .header(let day): "header-\(day?.timeIntervalSince1970 ?? -1)"
            case .task(let task, _): task.uid.uuidString
            case .reminder(let reminder): "reminder-\(reminder.id)"
            case .laterHeader: "later"
            case .laterTask(let task): task.uid.uuidString
            }
        }
    }

    private var rows: [PlanRow] {
        let days: [Date?] = Day.planDays
        let dated = days.flatMap { day -> [PlanRow] in
            let header = PlanRow.header(day)
            guard !collapsedSections.contains(header.id) else { return [header] }
            return [header] + (day.map { orderedRows(on: $0) } ?? [])
        }
        let laterRows: [PlanRow] = [.laterHeader] + (collapsedSections.contains("later") ? [] : later.map { .laterTask($0) })
        let someday = PlanRow.header(nil)
        return dated + laterRows + [someday] + (collapsedSections.contains(someday.id) ? [] : backlog.map { .task($0, day: nil) })
    }

    private func orderedRows(on day: Date) -> [PlanRow] {
        let values = reminders.onDay(day).map { PlanRow.reminder($0) }
            + tasks(on: day).map { PlanRow.task($0, day: day) }
        return MixedTaskOrder.arrange(values, savedIDs: reminders.planOrder(for: day), id: \.id) {
            if case .task = $0 { return true }
            return false
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            listContent
                .onChange(of: jumpToToday) {
                    withAnimation { proxy.scrollTo(PlanRow.header(Day.today).id, anchor: .top) }
                }
        }
    }

    private var listContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    switch row {
                    case .header(let day):
                        VStack(spacing: 0) {
                            header(day)
                                .padding(.horizontal, TW.Space.l)
                                .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget + TW.Space.s,
                                       alignment: .leading)
                                .contentShape(Rectangle())
                                .onDrop(of: [.plainText], delegate: PlanListDropDelegate(
                                    acceptsDrop: acceptsDrop(on: day), tray: app.tray,
                                    hover: { hovering, _ in
                                        updateDropTarget(hovering, day: day,
                                                         before: firstTask(on: day)?.uid, lineAfter: nil)
                                    },
                                    commit: { raw, _ in
                                        if let day {
                                            _ = dropMixed(raw, on: day, before: orderedRows(on: day).first?.id)
                                        } else {
                                            _ = dropOnList(raw, on: day, before: firstTask(on: day))
                                        }
                                        withAnimation(TW.Motion.standard) { dropTarget = nil }
                                    }))
                            if isDropTarget(day: day, lineAfter: nil) {
                                dropPlaceholder
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .id(row.id)
                    case .laterHeader:
                        HStack {
                            collapseButton(id: "later", title: "Später")
                            SectionHeader(title: "Später")
                        }
                        .padding(.horizontal, TW.Space.l)
                        .frame(maxWidth: .infinity, minHeight: TW.Size.tapTarget + TW.Space.s, alignment: .leading)
                    case .laterTask(let task):
                        TaskRow(task: task, showsDate: true, showsPlannedTimebox: true)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.rowGap)
                    case .reminder(let reminder):
                        let day = reminder.day
                        let dayRows = orderedRows(on: day)
                        let position = dayRows.firstIndex { $0.id == row.id } ?? 0
                        VStack(spacing: 0) {
                            DeviceReminderRow(reminder: reminder, allowsReordering: false)
                                .padding(.horizontal, TW.Space.m)
                                .padding(.vertical, TW.Space.rowGap)
                            if isDropTarget(day: day, lineAfterReminder: reminder.id) { dropPlaceholder }
                        }
                        .contentShape(Rectangle())
                        .onDrop(of: [.plainText], delegate: PlanListDropDelegate(
                            acceptsDrop: acceptsDrop(on: day), tray: app.tray,
                            hover: { hovering, y in
                                let previous = position > 0 ? dayRows[position - 1].id : nil
                                updateMixedTarget(hovering, day: day, lineAfter: y < 48 ? previous : row.id)
                            },
                            commit: { raw, y in
                                let next = position + 1 < dayRows.count ? dayRows[position + 1].id : nil
                                _ = dropMixed(raw, on: day, before: y < 48 ? row.id : next)
                                dropTarget = nil
                            }))
                    case .task(let task, let day):
                        let taskRow = TaskRow(task: task, showsPlannedTimebox: true)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.rowGap)
                            .opacity(app.tray.draggedTasks.contains(task) ? 0 : 1)
                        if task.isDone {
                            taskRow.id(row.id)
                        } else {
                            VStack(spacing: 0) {
                                taskRow
                                if isDropTarget(day: day, lineAfter: task.uid) {
                                    dropPlaceholder
                                        .transition(.move(edge: .top).combined(with: .opacity))
                                }
                            }
                            .contentShape(Rectangle())
                            .onDrop(of: [.plainText], delegate: PlanListDropDelegate(
                                acceptsDrop: acceptsDrop(on: day), tray: app.tray,
                                hover: { hovering, y in
                                    if let day {
                                        let dayRows = orderedRows(on: day)
                                        let position = dayRows.firstIndex { $0.id == row.id } ?? 0
                                        let previous = position > 0 ? dayRows[position - 1].id : nil
                                        updateMixedTarget(hovering, day: day, lineAfter: y < 48 ? previous : row.id)
                                    } else {
                                        let above = y < 48
                                        updateDropTarget(hovering, day: day,
                                                         before: above ? task.uid : taskAfter(task, on: day)?.uid,
                                                         lineAfter: above ? taskBefore(task, on: day)?.uid : task.uid)
                                    }
                                },
                                commit: { raw, y in
                                    if let day {
                                        let dayRows = orderedRows(on: day)
                                        let position = dayRows.firstIndex { $0.id == row.id } ?? 0
                                        let next = position + 1 < dayRows.count ? dayRows[position + 1].id : nil
                                        _ = dropMixed(raw, on: day, before: y < 48 ? row.id : next)
                                    } else {
                                        _ = dropOnList(raw, on: day, before: y < 48 ? task : taskAfter(task, on: day))
                                    }
                                    withAnimation(TW.Motion.standard) { dropTarget = nil }
                                }))
                            .frame(height: app.tray.draggedTasks.contains(task) ? 0 : nil, alignment: .top)
                            .clipped()
                            .id(row.id)
                        }
                    }
                }
            }
            .animation(TW.Motion.quick, value: app.tray.draggedTaskID)
        }
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: TW.Size.addButton + TW.Space.l) }
        #if os(macOS)
        .contentMargins(.top, headerHeight + TW.Space.xs, for: .scrollContent)
        #endif
        .modifier(TaskListAutoScroll(tray: app.tray, headerHeight: headerHeight))
        .scrollIndicators(.hidden)
        .animation(TW.Motion.standard, value: dropTarget)
        .sensoryFeedback(.selection, trigger: dropFeedbackStep)
    }

    private var dropPlaceholder: some View {
        Capsule().fill(Color.twAccent)
        .frame(height: 3)
        .padding(.horizontal, TW.Space.m)
        .allowsHitTesting(false)
    }

    private func isDropTarget(day: Date, lineAfterReminder id: String) -> Bool {
        dropTarget?.day == day && dropTarget?.lineAfterReminder == id
    }

    private func updateMixedTarget(_ hovering: Bool, day: Date, lineAfter id: String?) {
        let reminderID = id.flatMap { $0.hasPrefix("reminder-") ? String($0.dropFirst(9)) : nil }
        let next = PlanDropTarget(day: day, before: nil, lineAfter: id.flatMap(UUID.init(uuidString:)), lineAfterReminder: reminderID)
        if hovering { dropTarget = next } else if dropTarget == next { dropTarget = nil }
    }

    private func dropMixed(_ raw: String, on day: Date, before targetID: String?) -> Bool {
        var dayRows = orderedRows(on: day)
        let sourceID = raw.hasPrefix(ReminderDrag.prefix) ? "reminder-" + raw.dropFirst(ReminderDrag.prefix.count) : raw
        let sourceIDs = app.tray.draggedTaskID?.uuidString == raw
            ? app.tray.draggedTasks.map { $0.uid.uuidString } : [sourceID]
        if sourceIDs.count == 1 && sourceID == targetID {
            app.tray.finishDrag(reopen: false)
            return true
        }
        let target = targetID.flatMap { id in dayRows.firstIndex { $0.id == id } } ?? dayRows.count
        let index = dayRows.prefix(target).filter { !sourceIDs.contains($0.id) }.count
        dayRows.removeAll { sourceIDs.contains($0.id) }
        let nextTask = dayRows.dropFirst(index).compactMap { row -> TaskItem? in
            if case .task(let task, _) = row, !task.isDone { return task }
            return nil
        }.first
        guard dropOnList(raw, on: day, before: nextTask) else { return false }
        var ids = dayRows.map(\.id)
        ids.insert(contentsOf: sourceIDs, at: index)
        reminders.setPlanOrder(ids, for: day)
        return true
    }

    private func firstTask(on day: Date?) -> TaskItem? {
        (day.map { tasks(on: $0) } ?? backlog).first { !app.tray.draggedTasks.contains($0) }
    }

    private func taskAfter(_ task: TaskItem, on day: Date?) -> TaskItem? {
        let dayTasks = (day.map { tasks(on: $0) } ?? backlog).filter { !app.tray.draggedTasks.contains($0) }
        guard let index = dayTasks.firstIndex(where: { $0.uid == task.uid }) else { return nil }
        let nextIndex = dayTasks.index(after: index)
        return nextIndex < dayTasks.endIndex ? dayTasks[nextIndex] : nil
    }

    private func taskBefore(_ task: TaskItem, on day: Date?) -> TaskItem? {
        let dayTasks = (day.map { tasks(on: $0) } ?? backlog).filter { !app.tray.draggedTasks.contains($0) }
        guard let index = dayTasks.firstIndex(where: { $0.uid == task.uid }), index > 0 else { return nil }
        return dayTasks[index - 1]
    }

    private func isDropTarget(day: Date?, lineAfter uid: UUID?) -> Bool {
        guard let dropTarget else { return false }
        return dropTarget.day == day && dropTarget.lineAfter == uid
    }

    private func updateDropTarget(_ hovering: Bool, day: Date?, before uid: UUID?, lineAfter: UUID?) {
        let next = PlanDropTarget(day: day, before: uid, lineAfter: lineAfter)
        if hovering {
            if dropTarget != next {
                dropFeedbackStep += 1
                withAnimation(TW.Motion.standard) { dropTarget = next }
            }
        } else if dropTarget == next {
            withAnimation(TW.Motion.standard) { dropTarget = nil }
        }
    }

    private func toggleNoteField(for day: Date?) {
        guard day.map({ $0 >= Day.today }) ?? true else { return }
        let id = PlanRow.header(day).id
        activeNoteDayID = activeNoteDayID == id ? nil : id
        app.planInputActive = activeNoteDayID != nil
    }

    private func acceptsDrop(on day: Date?) -> Bool {
        if let day { return day >= Day.today }
        return app.tray.draggedHabit == nil && app.tray.draggedQuest == nil
    }

    /// Nimmt Aufgaben direkt auf Karten oder Tagesköpfen an, ohne zusätzliche unsichtbare Listenzeilen.
    private func dropOnList(_ raw: String, on day: Date?, before target: TaskItem?) -> Bool {
        guard day.map({ $0 >= Day.today }) ?? true else { return false }
        if raw == AblageTray.habitPayload || raw == AblageTray.questPayload {
            guard let day else { return false }
            let placed = dropFromTray(raw, on: day)
            if app.tray.state == .dragging { app.tray.finishDrag(reopen: !placed) }
            return placed
        }
        if raw.hasPrefix(ReminderDrag.prefix), let day, let reminder = app.tray.draggedReminder {
            let moved = reminder.day == day || reminders.moveToDay(reminder, day: day)
            if !moved { toasts.show(reminders.error ?? "Erinnerung konnte nicht verschoben werden") }
            app.tray.finishDrag(reopen: !moved)
            return moved
        }
        guard let uid = UUID(uuidString: raw) else { return false }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
        guard let task = try? context.fetch(descriptor).first else { return false }

        let destination = allTasks.filter { item in
            guard !item.isDone else { return false }
            switch (item.day, day) {
            case (nil, nil): return true
            case (let itemDay?, let day?): return Calendar.current.isDate(itemDay, inSameDayAs: day)
            default: return false
            }
        }.sorted { $0.sortIndex < $1.sortIndex }
        let index = target.flatMap { target in destination.firstIndex { $0.uid == target.uid } } ?? destination.count
        let previousOrder = day.map { reminders.planOrder(for: $0) }
        let sameDay = task.day == nil && day == nil || (task.day != nil && day != nil && Calendar.current.isDate(task.day!, inSameDayAs: day!))
        var previous: [(TaskItem, Date?, Int)] = []
        let moved = app.tray.tasksForDrop(task)
        for item in destination + moved where !previous.contains(where: { $0.0.uid == item.uid }) {
            previous.append((item, item.day, item.sortIndex))
        }
        TaskActions.place(moved, on: day, in: destination, at: index)
        try? context.save()
        toasts.show(sameDay ? "Umgeplant" : "Auf \(title(day)) gelegt") {
            if let day, let previousOrder { reminders.setPlanOrder(previousOrder, for: day) }
            for (item, oldDay, oldIndex) in previous {
                item.day = oldDay
                item.sortIndex = oldIndex
            }
            try? context.save()
        }
        if app.tray.state == .dragging { app.tray.finishDrag(reopen: false) }
        return true
    }

    /// Wie in der Erinnerungen-App: „Gestern“, „Heute“, „Morgen“, „Übermorgen“, danach „Di. 8. Dez.“.
    private func title(_ day: Date?) -> String {
        guard let day else { return "Kein Datum" }
        switch Calendar.current.dateComponents([.day], from: Day.today, to: day).day {
        case -1: return "Gestern"
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2: return "Übermorgen"
        default: return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    private func header(_ day: Date?) -> some View {
        let title = title(day)
        let isPast = day.map { $0 < Day.today } ?? false
        return HStack(alignment: .firstTextBaseline) {
            collapseButton(id: PlanRow.header(day).id, title: title)
            SectionHeader(title: title)
            if !isPast {
                Button { toggleNoteField(for: day) } label: {
                    Image(systemName: Icon.add)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .foregroundStyle(Color.twAccentText)
                }
                .twPlainButtonStyle()
                .accessibilityLabel("Aufgabe zu \(title) hinzufügen")
            }
        }
        .foregroundStyle(day.map { Calendar.current.isDate($0, inSameDayAs: Day.today) } == true ? Color.twAccentText : Color.twTextPrimary)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: TW.Space.m, leading: TW.Space.m, bottom: 0, trailing: TW.Space.m))
    }

    private func collapseButton(id: String, title: String) -> some View {
        Button {
            withAnimation(TW.Motion.quick) {
                if collapsedSections.contains(id) { collapsedSections.remove(id) }
                else { collapsedSections.insert(id) }
            }
        } label: {
            Image(systemName: Icon.disclosure)
                .rotationEffect(.degrees(collapsedSections.contains(id) ? -90 : 0))
                .foregroundStyle(Color.twTextSecondary)
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityLabel("\(title) \(collapsedSections.contains(id) ? "ausklappen" : "einklappen")")
    }

    // MARK: Mac / iPad

    private var board: some View {
        #if os(macOS)
        // Die gemeinsame Ablage sitzt in MacRootView als ausklappbare Fenster-Seitenleiste.
        // Keine zweite „Kein Datum“-Leiste oder ein schwebender Toggle über dem ersten Tag.
        dayBoard
        #else
        dayBoard
        #endif
    }

    private var dayBoard: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: TW.Space.s) {
                        ForEach(Day.planDays, id: \.self) { day in
                            DayColumn(day: day, tasks: tasks(on: day)).id(day)
                        }
                        VStack(alignment: .leading, spacing: TW.Space.xs) {
                            HStack {
                                collapseButton(id: "later", title: "Später")
                                SectionHeader(title: "Später")
                            }
                            if !collapsedSections.contains("later") {
                                ScrollView {
                                    LazyVStack(spacing: TW.Space.xs) {
                                        ForEach(later) { task in
                                            TaskRow(task: task, showsDate: true, showsPlannedTimebox: true, timerOnHover: true)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(TW.Space.s)
                        .frame(width: TW.Size.boardColumn)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .background(Color.twSurface2.opacity(0.3), in: RoundedRectangle.tw(TW.Radius.card))
                        #if !os(macOS)
                        DayColumn(day: nil, tasks: backlog)
                        #endif
                    }
                    .frame(height: geometry.size.height, alignment: .top)
                    .padding(.horizontal, TW.Space.xl)
                    .padding(.bottom, TW.Space.l)
                    #if os(macOS)
                    .background {
                        if app.tray.draggedTaskID != nil { PlanHorizontalScroll() }
                    }
                    #endif
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Heute in den Blick holen, wie Quest beim Öffnen des Plans.
                .onAppear { proxy.scrollTo(Day.today, anchor: .center) }
                .onChange(of: jumpToToday) {
                    withAnimation { proxy.scrollTo(Day.today, anchor: .center) }
                }
            }
        }
    }
}

private struct PlanDropTarget: Equatable {
    let day: Date?
    let before: UUID?
    let lineAfter: UUID?
    var lineAfterReminder: String? = nil
}

/// SwiftUI `onDrag`/`onDrop` shares the provider type used by the Plan board and calendar.
private struct PlanListDropDelegate: DropDelegate {
    let acceptsDrop: Bool
    let tray: PlannedTrayModel
    let hover: (Bool, CGFloat) -> Void
    let commit: (String, CGFloat) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        acceptsDrop && info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) { hover(true, info.location.y) }
    func dropExited(info: DropInfo) { hover(false, info.location.y) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        hover(true, info.location.y)
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard acceptsDrop else { return false }
        let localPayload: String?
        if let uid = tray.draggedTaskID { localPayload = uid.uuidString }
        else if tray.draggedHabit != nil { localPayload = AblageTray.habitPayload }
        else if tray.draggedQuest != nil { localPayload = AblageTray.questPayload }
        else if let reminder = tray.draggedReminder { localPayload = ReminderDrag.prefix + reminder.id }
        else { localPayload = nil }
        if let localPayload {
            commit(localPayload, info.location.y)
            return true
        }
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let y = info.location.y
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String else { return }
            Task { @MainActor in commit(raw, y) }
        }
        return true
    }
}

#if os(macOS)
/// Bleibt beim Ziehen auch zwischen den Tagesspalten aktiv und lässt die Ablageziele frei.
struct PlanHorizontalScroll: NSViewRepresentable {
    func makeNSView(context: Context) -> Tracker { Tracker() }
    func updateNSView(_ view: Tracker, context: Context) {}

    final class Tracker: NSView {
        private var timer: Timer?
        private var lastTime: TimeInterval = 0

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            guard window != nil else { return }
            lastTime = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { timer.invalidate(); return }
                    let now = ProcessInfo.processInfo.systemUptime
                    self.step(at: window.mouseLocationOutsideOfEventStream, seconds: min(now - self.lastTime, 0.1))
                    self.lastTime = now
                }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        func step(at point: CGPoint, seconds: TimeInterval) {
            guard let scroll = enclosingScrollView else { return }
            let clip = scroll.contentView
            let local = clip.convert(point, from: nil)
            var rect = clip.bounds
            guard rect.contains(local) else { return }
            let speed = TaskListAutoScroll.edgeSpeed(position: local.x - rect.minX, length: rect.width)
            guard speed != 0 else { return }
            rect.origin.x += speed * seconds
            clip.scroll(to: clip.constrainBoundsRect(rect).origin)
            scroll.reflectScrolledClipView(clip)
        }
    }
}

private struct PlanCardBounds: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
#else
/// Ablegen der Ablage-Karte auf eine Tages-Kachel. Die Karte kommt als NSItemProvider (Text), wie im Kalender.
private struct PlanDayDropDelegate: DropDelegate {
    var hover: ((Bool) -> Void)? = nil
    let commit: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover?(true) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        hover?(true)
        return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) { hover?(false) }

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            let raw = object as? String
            Task { @MainActor in commit(raw ?? "") }
        }
        return true
    }
}

#endif

/// Eine Tagesspalte im Wochen-Board wie bei Quest: Kopf „Mi 2“ (heute mit Akzent-Linie),
/// Eingabefeld, Karten. Aufgaben lassen sich zwischen Spalten ziehen und innerhalb einer Spalte
/// umsortieren: Ablegen auf einer Karte setzt davor, Ablegen auf freier Fläche hängt hinten an.
/// Eine Linie in Akzentfarbe zeigt beim Ziehen, wo die Aufgabe landet.
/// Mit `onCollapse` ist die Spalte die Mac-Seitenleiste „Kein Datum“: ein Glas-Panel, das am linken
/// Fensterrand hängt (nur rechts abgerundet) und sich mit einem Knopf einklappen lässt.
struct DayColumn: View {
    let day: Date?
    let tasks: [TaskItem]
    var onCollapse: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @State private var isTargeted = false
    @State private var targetedIndex: Int?
    @State private var contentsCollapsed = false

    private var isToday: Bool { day.map { Calendar.current.isDate($0, inSameDayAs: Day.today) } ?? false }
    private var isPast: Bool { day.map { $0 < Day.today } ?? false }
    private var plannedMinutes: Int { tasks.filter { !$0.isDone }.reduce(0) { $0 + $1.estimatedMinutes } }
    /// Tageskapazität (Design-System 6.2): 6 h.
    private let capacityMinutes = 6 * 60

    var body: some View {
        Group {
            if onCollapse != nil {
                column.twGlass(in: UnevenRoundedRectangle(bottomTrailingRadius: TW.Radius.panel,
                                                          topTrailingRadius: TW.Radius.panel),
                               tint: isTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : nil)
            } else {
                column.background(isTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : Color.twSurface2.opacity(0.3),
                                  in: RoundedRectangle.tw(TW.Radius.card))
            }
        }

        #if os(macOS)
        // Ein festes Ziel pro Spalte bleibt auch beim Umsortieren unter der Maus bestehen.
        .overlayPreferenceValue(PlanCardBounds.self) { bounds in
            GeometryReader { geometry in
                let frames = bounds.mapValues { geometry[$0] }
                let indexAt: (CGFloat) -> Int = { y in
                    frames.first { _, frame in
                        y >= frame.minY - TW.Space.xs && y < frame.maxY
                    }?.key ?? tasks.count
                }
                TaskListDropSurface(tray: app.tray, hover: { y in
                    let index = y.map(indexAt)
                    isTargeted = index == tasks.count
                    targetedIndex = isTargeted ? nil : index
                }, rowFramesForDrag: { _ in nil }, commit: { raw, y in
                    let placed = place([raw], at: indexAt(y))
                    app.tray.finishDrag(reopen: !placed)
                    return placed
                })
            }
        }
        #else
        .onDrop(of: [.plainText], delegate: PlanDayDropDelegate(
            hover: { isTargeted = $0 },
            commit: { raw in
                let placed = place([raw], at: tasks.count)
                isTargeted = false
                targetedIndex = nil
                app.tray.finishDrag(reopen: !placed)
            }))
        #endif
        .onChange(of: app.tray.isDragging) { _, dragging in
            if !dragging {
                isTargeted = false
                targetedIndex = nil
            }
        }
        .sensoryFeedback(.selection, trigger: isTargeted) { _, targeted in targeted }
        .sensoryFeedback(.selection, trigger: targetedIndex) { _, index in index != nil }
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            header
            if !isPast && !contentsCollapsed {
                QuickInputBar(day: day, inline: true, expandsInColumn: true)
            }
            if !contentsCollapsed {
            ScrollView {
                LazyVStack(spacing: TW.Space.xs) {
                    if day == nil {
                        // „Kein Datum“: nach Quest gruppiert, je Gruppe einklappbar.
                        ForEach(QuestGroup.groups(tasks)) { group in
                            QuestGroupHeader(group: group, collapsed: app.isCollapsed(group, scope: "Kein Datum")) {
                                withAnimation(TW.Motion.standard) { app.toggleCollapsed(group, scope: "Kein Datum") }
                            }
                            if !app.isCollapsed(group, scope: "Kein Datum") {
                                ForEach(group.tasks) { card($0) }
                            }
                        }
                    } else {
                        if let day {
                            ForEach(DeviceReminderStore.shared.onDay(day)) { DeviceReminderRow(reminder: $0) }
                        }
                        ForEach(tasks) { card($0) }
                    }
                }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    if isTargeted { dropLine.offset(y: TW.Space.xs / 2 + 1) }
                }
            }
            #if os(macOS)
            .transaction(value: tasks.map(\.uid)) { $0.scrollContentOffsetAdjustmentBehavior = .disabled }
            #endif
            }
        }
        .padding(TW.Space.s)
        .frame(width: TW.Size.boardColumn)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func card(_ task: TaskItem) -> some View {
        let index = tasks.firstIndex(of: task) ?? tasks.count
        return TaskRow(task: task, showsPlannedTimebox: true, timerOnHover: true)
            .opacity(app.tray.draggedTasks.contains(task) ? 0.25 : 1)
            #if os(macOS)
            .anchorPreference(key: PlanCardBounds.self, value: .bounds) { [index: $0] }
            #else
            .onDrop(of: [.plainText], delegate: PlanDayDropDelegate(
                hover: { targeted in
                    if targeted { targetedIndex = index }
                    else if targetedIndex == index { targetedIndex = nil }
                },
                commit: { raw in
                    let placed = place([raw], at: index)
                    targetedIndex = nil
                    isTargeted = false
                    app.tray.finishDrag(reopen: !placed)
                }))
            #endif
            .overlay(alignment: .top) {
                if targetedIndex == index { dropLine.offset(y: -TW.Space.xs / 2 - 1) }
            }
    }

    /// Zeigt während des Ziehens die Einfügeposition an.
    private var dropLine: some View {
        Capsule().fill(Color.twAccent).frame(height: 2)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xxs) {
                Button { withAnimation(TW.Motion.quick) { contentsCollapsed.toggle() } } label: {
                    Image(systemName: Icon.disclosure)
                        .rotationEffect(.degrees(contentsCollapsed ? -90 : 0))
                        .foregroundStyle(Color.twTextSecondary)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                }
                .twPlainButtonStyle()
                .accessibilityLabel(contentsCollapsed ? "Inhalt ausklappen" : "Inhalt einklappen")
                if let day {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.twSection)
                        .foregroundStyle(isToday ? Color.twTextPrimary : Color.twTextSecondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.twSection)
                        .foregroundStyle(isToday ? Color.twAccentText : Color.twTextSecondary)
                } else {
                    Text("Kein Datum").font(.twSection).foregroundStyle(Color.twTextSecondary)
                }
                Spacer()
                if plannedMinutes > 0 {
                    Text(TWFormat.duration(TimeInterval(plannedMinutes * 60)))
                        .font(.twMeta).monospacedDigit()
                        .foregroundStyle(plannedMinutes > capacityMinutes ? Color.twWarning : Color.twTextSecondary)
                }
                if let onCollapse {
                    Button("„Kein Datum“ einklappen", systemImage: Icon.sidebar, action: onCollapse)
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .frame(width: TW.Size.sidebarToggle, height: TW.Size.sidebarToggle)
                        .contentShape(Rectangle())
                        .twPlainButtonStyle()
                        .foregroundStyle(Color.twTextSecondary)
                        .help("„Kein Datum“ einklappen")
                }
            }
            Rectangle()
                .fill(Color.twHairline)
                .frame(height: 1)
        }
    }

    private func place(_ items: [String], at index: Int) -> Bool {
        guard !isPast else { return false }
        var moved: [TaskItem] = []
        var created: [TaskItem] = []
        for raw in items {
            if raw == AblageTray.habitPayload, let habit = app.tray.draggedHabit, let day {
                guard !(habit.instances ?? []).contains(where: { $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }) else {
                    toasts.show("„\(habit.name)“ ist an diesem Tag schon dran")
                    continue
                }
                let task = TaskItem(title: habit.name, day: day, quest: habit.quest, deliverable: habit.deliverable)
                context.insert(task)
                task.habit = habit
                moved.append(task)
                created.append(task)
                continue
            }
            if raw == AblageTray.questPayload, let quest = app.tray.draggedQuest {
                if let task = (quest.tasks ?? []).filter({ !$0.isDone && $0.day == nil }).sorted(by: { $0.sortIndex < $1.sortIndex }).first {
                    moved.append(task)
                }
                continue
            }
            guard let uid = UUID(uuidString: raw) else { continue }
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
            if let task = try? context.fetch(descriptor).first { moved.append(contentsOf: app.tray.tasksForDrop(task)) }
        }
        var previous: [(TaskItem, Date?, Int)] = []
        for task in tasks + moved where !created.contains(where: { $0.uid == task.uid }) {
            if !previous.contains(where: { $0.0.uid == task.uid }) {
                previous.append((task, task.day, task.sortIndex))
            }
        }
        TaskActions.place(moved, on: day, in: tasks, at: index)
        if !moved.isEmpty {
            let destination = day.map { $0.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) } ?? "Kein Datum"
            toasts.show("Auf \(destination) gelegt") {
                for (task, oldDay, oldIndex) in previous {
                    task.day = oldDay
                    task.sortIndex = oldIndex
                }
                created.forEach { context.delete($0) }
            }
        }
        return !moved.isEmpty
    }

}
