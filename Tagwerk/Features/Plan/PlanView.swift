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
    @State private var activeNoteDayID: String?
    @State private var dropTarget: PlanDropTarget?
    @State private var dropFeedbackStep = 0
    @State private var lastHapticDayID: String?
    /// Zählt hoch, wenn „Heute“ gedrückt wird; Board und Liste scrollen darauf zu heute.
    @State private var jumpToToday = 0

    private var usesBoard: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    private var backlog: [TaskItem] { allTasks.filter { $0.day == nil && !$0.isDone && app.shows($0) } }

    /// Wie bei Quest: offene Aufgaben stehen an ihrem Tag, Erledigtes an dem Tag, an dem es
    /// erledigt wurde. Vergangene Tage zeigen nur Erledigtes (Offenes rutscht auf Start nach heute).
    private func tasks(on day: Date) -> [TaskItem] {
        let isPast = day < Day.today
        let shown = allTasks.filter { app.shows($0) }
        let open: [TaskItem] = isPast ? [] : shown.filter { task in
            !task.isDone && task.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
        }
        let done = shown.filter { $0.isDone && Calendar.current.isDate($0.doneAt ?? .distantPast, inSameDayAs: day) }
        return open + done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Woche planen") {
                TaskFilterButtons()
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
        .onAppear(perform: syncTray)
        .onChange(of: backlog.map(\.uid)) { syncTray() }
        .onChange(of: usesBoard) { syncTray() }
        .onDisappear { app.tray.release("Irgendwann") }
    }

    /// iPhone: „Irgendwann“-Ablage wie die Geplant-Ablage im Kalender. Mac und iPad haben die Spalte „Irgendwann“.
    private func syncTray() {
        if usesBoard {
            app.tray.release("Irgendwann")
        } else {
            app.tray.configure(title: "Irgendwann", tracksHover: false, tasks: backlog)
        }
    }

    /// Ablegen aus der Ablage auf einen Tag: wie „Auf morgen“, mit Rückgängig-Toast.
    private func dropFromTray(_ raw: String, on day: Date) -> Bool {
        if raw == AblageTray.habitPayload { return dropHabit(on: day) }
        if raw == AblageTray.questPayload { return dropQuest(on: day) }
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

        var id: String {
            switch self {
            case .header(let day): "header-\(day?.timeIntervalSince1970 ?? -1)"
            case .task(let task, _): task.uid.uuidString
            }
        }
    }

    private var rows: [PlanRow] {
        let days: [Date?] = Day.planDays + [nil]
        return days.flatMap { day -> [PlanRow] in
            let dayTasks = day.map { tasks(on: $0) } ?? backlog
            return [PlanRow.header(day)]
                + dayTasks.map { PlanRow.task($0, day: day) }
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            listContent
                .onChange(of: jumpToToday) {
                    withAnimation { proxy.scrollTo(PlanRow.header(Day.today).id, anchor: .top) }
                }
                .onChange(of: activeNoteDayID) { _, id in
                    guard let id else { return }
                    // Give SwiftUI a frame to insert the inline composer before scrolling to it.
                    DispatchQueue.main.async {
                        withAnimation(TW.Motion.standard) {
                            proxy.scrollTo("note-\(id)", anchor: .bottom)
                        }
                    }
                }
        }
    }

    private var listContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    switch row {
                    case .header(let day):
                        VStack(spacing: TW.Space.xs) {
                            header(day)
                                .padding(.horizontal, TW.Space.l)
                                .contentShape(Rectangle())
                                .onTapGesture { toggleNoteField(for: day) }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { toggleNoteField(for: day) }
                                .onDrop(of: [.plainText], delegate: PlanListDropDelegate(
                                    hover: { updateDropTarget($0, day: day, before: nil) },
                                    commit: { raw in
                                        _ = dropOnList(raw, on: day, before: firstTask(on: day))
                                        withAnimation(TW.Motion.standard) { dropTarget = nil }
                                        lastHapticDayID = nil
                                    }))
                            if isDropTarget(day: day, before: nil) {
                                dropPlaceholder
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            if activeNoteDayID == row.id {
                                QuickInputBar(day: day, placeholderText: "Notiz hinzufügen …") {
                                    withAnimation(TW.Motion.standard) { activeNoteDayID = nil }
                                }
                                .transition(.move(edge: .top).combined(with: .opacity))
                                .id("note-\(row.id)")
                            }
                        }
                        .animation(TW.Motion.standard, value: activeNoteDayID)
                        .id(row.id)
                    case .task(let task, let day):
                        let isPast = day.map { $0 < Day.today } ?? false
                        let taskRow = TaskRow(task: task, showsPlannedTimebox: true)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.rowGap)
                            .opacity(isPast ? TW.Size.pastDayOpacity : 1)
                        if task.isDone {
                            taskRow.id(row.id)
                        } else {
                            VStack(spacing: TW.Space.xs) {
                                taskRow
                                if isDropTarget(day: day, before: task.uid) {
                                    dropPlaceholder
                                        .transition(.move(edge: .top).combined(with: .opacity))
                                }
                            }
                            .contentShape(Rectangle())
                            .onDrop(of: [.plainText], delegate: PlanListDropDelegate(
                                hover: { updateDropTarget($0, day: day, before: task.uid) },
                                commit: { raw in
                                    _ = dropOnList(raw, on: day, before: taskAfter(task, on: day))
                                    withAnimation(TW.Motion.standard) { dropTarget = nil }
                                    lastHapticDayID = nil
                                }))
                            .id(row.id)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .animation(TW.Motion.standard, value: dropTarget)
        .sensoryFeedback(.selection, trigger: dropFeedbackStep)
    }

    private var dropPlaceholder: some View {
        HStack(spacing: TW.Space.s) {
            Image(systemName: "circle.dotted")
                .font(.title2)
                .foregroundStyle(Color.twAccent)
            Text("Hier ablegen")
                .font(.twMeta)
                .foregroundStyle(Color.twAccent)
            Spacer()
        }
        .padding(.horizontal, TW.Space.m)
        .frame(maxWidth: .infinity, minHeight: 68)
        .background(Color.twAccent.opacity(0.08), in: RoundedRectangle.tw(TW.Radius.card))
        .overlay {
            RoundedRectangle.tw(TW.Radius.card)
                .strokeBorder(Color.twAccent.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .padding(.horizontal, TW.Space.m)
        .allowsHitTesting(false)
    }

    private func firstTask(on day: Date?) -> TaskItem? {
        (day.map { tasks(on: $0) } ?? backlog).first
    }

    private func taskAfter(_ task: TaskItem, on day: Date?) -> TaskItem? {
        let dayTasks = day.map { tasks(on: $0) } ?? backlog
        guard let index = dayTasks.firstIndex(where: { $0.uid == task.uid }) else { return nil }
        let nextIndex = dayTasks.index(after: index)
        return nextIndex < dayTasks.endIndex ? dayTasks[nextIndex] : nil
    }

    private func isDropTarget(day: Date?, before uid: UUID?) -> Bool {
        dropTarget == PlanDropTarget(day: day, before: uid)
    }

    private func updateDropTarget(_ hovering: Bool, day: Date?, before uid: UUID?) {
        let next = PlanDropTarget(day: day, before: uid)
        if hovering {
            let dayID = PlanRow.header(day).id
            if lastHapticDayID != dayID {
                dropFeedbackStep += 1
                lastHapticDayID = dayID
            }
            withAnimation(TW.Motion.standard) { dropTarget = next }
        } else if dropTarget == next {
            withAnimation(TW.Motion.standard) { dropTarget = nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if dropTarget == nil { lastHapticDayID = nil }
            }
        }
    }

    private func toggleNoteField(for day: Date?) {
        guard day.map({ $0 >= Day.today }) ?? true else { return }
        let id = PlanRow.header(day).id
        withAnimation(TW.Motion.standard) {
            activeNoteDayID = activeNoteDayID == id ? nil : id
        }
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
        guard let uid = UUID(uuidString: raw) else { return false }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
        guard let task = try? context.fetch(descriptor).first else { return false }

        let destination = day.map { tasks(on: $0) } ?? backlog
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
                Image(systemName: Icon.add)
                    .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    .foregroundStyle(Color.twAccent)
            }
        }
        .accessibilityLabel("Notiz zu \(title) hinzufügen")
        .accessibilityAddTraits(isPast ? [] : .isButton)
        .disabled(isPast)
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
}

/// SwiftUI `onDrag`/`onDrop` shares the provider type used by the Plan board and calendar.
private struct PlanListDropDelegate: DropDelegate {
    let hover: (Bool) -> Void
    let commit: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) { hover(true) }
    func dropExited(info: DropInfo) { hover(false) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String else { return }
            Task { @MainActor in commit(raw) }
        }
        return true
    }
}

/// Ablegen der Ablage-Karte auf eine Tages-Kachel. Die Karte kommt als NSItemProvider (Text), wie im Kalender.
private struct PlanDayDropDelegate: DropDelegate {
    var hover: ((Bool) -> Void)? = nil
    let commit: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover?(true) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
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
        .opacity(isPast ? TW.Size.pastDayOpacity : 1)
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
                        .buttonStyle(.plain)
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
