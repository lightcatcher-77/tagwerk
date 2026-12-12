import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum. Am Mac steht sie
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
    @State private var dropTarget: PlanDropTarget?
    @State private var dropFeedbackStep = 0
    @State private var listScrollPosition = ScrollPosition()
    @State private var listScrollOffset: CGFloat = 0
    @State private var autoScrollTask: Task<Void, Never>?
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

    private func showsInPlan(_ task: TaskItem) -> Bool {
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
            $0.isDone && Calendar.current.isDate($0.doneAt ?? .distantPast, inSameDayAs: day)
        }
        return open.sorted { $0.sortIndex < $1.sortIndex }
            + done.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Woche planen") {
                TaskFilterButtons(completedFilter: $hideCompleted)
                Button("Heute") { jumpToToday += 1 }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.twAccent)
                    .accessibilityLabel("Zu heute springen")
                if usesBoard {
                    Text(Day.today.formatted(.dateTime.month(.wide).year()))
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                }
            }
            .padding(.horizontal, usesBoard ? TW.Space.l : TW.Space.m)
            if usesBoard {
                board.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
        .background(Color.twBackground)
        .navigationTitle("Woche planen")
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
        .onDisappear {
            closeInput()
            app.tray.release("Irgendwann")
        }
    }

    private var inputDay: Date? {
        Day.planDays.first { PlanRow.header($0).id == activeNoteDayID }
    }

    private func closeInput() {
        activeNoteDayID = nil
        app.planInputActive = false
    }

    /// iPhone: „Irgendwann“-Ablage wie die Geplant-Ablage im Kalender. Mac und iPad haben die Spalte „Irgendwann“.
    private func syncTray() {
        if usesBoard {
            app.tray.release("Irgendwann")
        } else {
            app.tray.configure(title: "Irgendwann", tracksHover: false, tasks: backlog)
            // „Irgendwann“ hat kein Datum; Erinnerungen mit Fälligkeit gehören nicht in die Ablage.
            app.tray.reminders = []
        }
    }

    /// Ablegen aus der Ablage auf einen Tag: wie „Auf morgen“, mit Rückgängig-Toast.
    private func dropFromTray(_ raw: String, on day: Date) -> Bool {
        if raw == AblageTray.habitPayload { return dropHabit(on: day) }
        if raw == AblageTray.questPayload { return dropQuest(on: day) }
        if raw.hasPrefix(ReminderDrag.prefix), let reminder = app.tray.draggedReminder {
            let moved = reminders.moveToDay(reminder, day: day)
            if !moved { toasts.show(reminders.error ?? "Erinnerung konnte nicht verschoben werden") }
            app.tray.finishDrag(reopen: !moved)
            return moved
        }
        guard let uid = UUID(uuidString: raw) else { return false }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
        guard let task = try? context.fetch(descriptor).first else { return false }
        TaskActions.move(task, to: day, toasts: toasts)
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
            toasts.show("Keine offene Aufgabe ohne Tag in „\(quest.name)“")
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

        var id: String {
            switch self {
            case .header(let day): "header-\(day?.timeIntervalSince1970 ?? -1)"
            case .task(let task, _): task.uid.uuidString
            case .reminder(let reminder): "reminder-\(reminder.id)"
            }
        }
    }

    private var rows: [PlanRow] {
        let days: [Date?] = Day.planDays + [nil]
        return days.flatMap { day -> [PlanRow] in
            let dayTasks = day.map { tasks(on: $0) } ?? backlog
            return [PlanRow.header(day)]
                + (day.map { reminders.onDay($0).map { PlanRow.reminder($0) } } ?? [])
                + dayTasks.map { PlanRow.task($0, day: day) }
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
            LazyVStack(spacing: 0) {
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
                                        _ = dropOnList(raw, on: day, before: firstTask(on: day))
                                        withAnimation(TW.Motion.standard) { dropTarget = nil }
                                    }))
                            if isDropTarget(day: day, lineAfter: nil) {
                                dropPlaceholder
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .id(row.id)
                    case .reminder(let reminder):
                        DeviceReminderRow(reminder: reminder)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.rowGap)
                    case .task(let task, let day):
                        let taskRow = TaskRow(task: task, showsPlannedTimebox: true)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.rowGap)
                            .opacity(app.tray.draggedTaskID == task.uid ? 0 : 1)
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
                                    let above = y < 48
                                    updateDropTarget(hovering, day: day,
                                                     before: above ? task.uid : taskAfter(task, on: day)?.uid,
                                                     lineAfter: above ? taskBefore(task, on: day)?.uid : task.uid)
                                },
                                commit: { raw, y in
                                    _ = dropOnList(raw, on: day,
                                                   before: y < 48 ? task : taskAfter(task, on: day))
                                    withAnimation(TW.Motion.standard) { dropTarget = nil }
                                }))
                            .frame(height: app.tray.draggedTaskID == task.uid ? 0 : nil, alignment: .top)
                            .clipped()
                            .id(row.id)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: TW.Size.addButton + TW.Space.l) }
        .scrollPosition($listScrollPosition)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, offset in
            listScrollOffset = offset
        }
        .overlay(alignment: .bottom) {
            if app.tray.isDragging {
                Color.clear.frame(height: 48)
                    .contentShape(Rectangle())
                    .onDrop(of: [.plainText], delegate: PlanScrollEdgeDelegate { scrolling in
                        if scrolling { startAutoScroll() } else { stopAutoScroll() }
                    })
            }
        }
        .onDisappear { stopAutoScroll() }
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

    private func startAutoScroll() {
        guard autoScrollTask == nil else { return }
        autoScrollTask = Task { @MainActor in
            while !Task.isCancelled && app.tray.isDragging {
                listScrollPosition.scrollTo(y: listScrollOffset + 18)
                try? await Task.sleep(for: .milliseconds(70))
            }
            autoScrollTask = nil
        }
    }

    private func stopAutoScroll() {
        autoScrollTask?.cancel()
        autoScrollTask = nil
    }

    private func firstTask(on day: Date?) -> TaskItem? {
        (day.map { tasks(on: $0) } ?? backlog).first { $0.uid != app.tray.draggedTaskID }
    }

    private func taskAfter(_ task: TaskItem, on day: Date?) -> TaskItem? {
        let dayTasks = (day.map { tasks(on: $0) } ?? backlog).filter { $0.uid != app.tray.draggedTaskID }
        guard let index = dayTasks.firstIndex(where: { $0.uid == task.uid }) else { return nil }
        let nextIndex = dayTasks.index(after: index)
        return nextIndex < dayTasks.endIndex ? dayTasks[nextIndex] : nil
    }

    private func taskBefore(_ task: TaskItem, on day: Date?) -> TaskItem? {
        let dayTasks = (day.map { tasks(on: $0) } ?? backlog).filter { $0.uid != app.tray.draggedTaskID }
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
            let moved = reminders.moveToDay(reminder, day: day)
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
        var previous: [(TaskItem, Date?, Int)] = []
        for item in destination + [task] where !previous.contains(where: { $0.0.uid == item.uid }) {
            previous.append((item, item.day, item.sortIndex))
        }
        TaskActions.place([task], on: day, in: destination, at: index)
        try? context.save()
        toasts.show("Auf \(title(day)) gelegt") {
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
        guard let day else { return "Irgendwann" }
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
            SectionHeader(title: title)
            if !isPast {
                Button { toggleNoteField(for: day) } label: {
                    Image(systemName: Icon.add)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .foregroundStyle(Color.twAccent)
                }
                .twPlainButtonStyle()
                .accessibilityLabel("Aufgabe zu \(title) hinzufügen")
            }
        }
        .foregroundStyle(day.map { Calendar.current.isDateInToday($0) } == true ? Color.twAccent : Color.twTextPrimary)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: TW.Space.m, leading: TW.Space.m, bottom: 0, trailing: TW.Space.m))
    }

    // MARK: Mac / iPad

    private var board: some View {
        #if os(macOS)
        // Die gemeinsame Ablage sitzt in MacRootView als ausklappbare Fenster-Seitenleiste.
        // Keine zweite „Irgendwann“-Leiste oder ein schwebender Toggle über dem ersten Tag.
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
                        #if !os(macOS)
                        DayColumn(day: nil, tasks: backlog)
                        #endif
                    }
                    .frame(height: geometry.size.height, alignment: .top)
                    .padding(.horizontal, TW.Space.xl)
                    .padding(.bottom, TW.Space.l)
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

private struct PlanScrollEdgeDelegate: DropDelegate {
    let hover: (Bool) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover(true) }
    func dropExited(info: DropInfo) { hover(false) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        hover(true)
        return DropProposal(operation: .move)
    }
    func performDrop(info: DropInfo) -> Bool { hover(false); return false }
}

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

/// Eine Tagesspalte im Wochen-Board wie bei Quest: Kopf „Mi 2“ (heute mit Akzent-Linie),
/// Eingabefeld, Karten. Aufgaben lassen sich zwischen Spalten ziehen und innerhalb einer Spalte
/// umsortieren: Ablegen auf einer Karte setzt davor, Ablegen auf freier Fläche hängt hinten an.
/// Eine Linie in Akzentfarbe zeigt beim Ziehen, wo die Aufgabe landet.
/// Mit `onCollapse` ist die Spalte die Mac-Seitenleiste „Irgendwann“: ein Glas-Panel, das am linken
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

    private var isToday: Bool { day.map { Calendar.current.isDateInToday($0) } ?? false }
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

        .onDrop(of: [.plainText], delegate: PlanDayDropDelegate(
            hover: { isTargeted = $0 },
            commit: { raw in
                let placed = place([raw], at: tasks.count)
                isTargeted = false
                targetedIndex = nil
                app.tray.finishDrag(reopen: !placed)
            }))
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
            if !isPast {
                QuickInputBar(day: day, inline: true)
            }
            ScrollView {
                LazyVStack(spacing: TW.Space.xs) {
                    if day == nil {
                        // „Irgendwann“: nach Quest gruppiert, je Gruppe einklappbar.
                        ForEach(QuestGroup.groups(tasks)) { group in
                            QuestGroupHeader(group: group, collapsed: app.isCollapsed(group, scope: "Irgendwann")) {
                                withAnimation(TW.Motion.standard) { app.toggleCollapsed(group, scope: "Irgendwann") }
                            }
                            if !app.isCollapsed(group, scope: "Irgendwann") {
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
        }
        .padding(TW.Space.s)
        .frame(width: TW.Size.boardColumn)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func card(_ task: TaskItem) -> some View {
        let index = tasks.firstIndex(of: task) ?? tasks.count
        return TaskRow(task: task, showsPlannedTimebox: true)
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
                if let day {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.twSection)
                        .foregroundStyle(isToday ? Color.twTextPrimary : Color.twTextSecondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.twSection)
                        .foregroundStyle(isToday ? Color.twAccent : Color.twTextSecondary)
                } else {
                    Text("Irgendwann").font(.twSection).foregroundStyle(Color.twTextSecondary)
                }
                Spacer()
                if plannedMinutes > 0 {
                    Text(TWFormat.duration(TimeInterval(plannedMinutes * 60)))
                        .font(.twMeta).monospacedDigit()
                        .foregroundStyle(plannedMinutes > capacityMinutes ? Color.twWarning : Color.twTextSecondary)
                }
                if let onCollapse {
                    Button("„Irgendwann“ einklappen", systemImage: Icon.sidebar, action: onCollapse)
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .frame(width: TW.Size.sidebarToggle, height: TW.Size.sidebarToggle)
                        .contentShape(Rectangle())
                        .twPlainButtonStyle()
                        .foregroundStyle(Color.twTextSecondary)
                        .help("„Irgendwann“ einklappen")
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
            if let task = try? context.fetch(descriptor).first { moved.append(task) }
        }
        var previous: [(TaskItem, Date?, Int)] = []
        for task in tasks + moved where !created.contains(where: { $0.uid == task.uid }) {
            if !previous.contains(where: { $0.0.uid == task.uid }) {
                previous.append((task, task.day, task.sortIndex))
            }
        }
        TaskActions.place(moved, on: day, in: tasks, at: index)
        if !moved.isEmpty {
            let destination = day.map { $0.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) } ?? "Irgendwann"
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
