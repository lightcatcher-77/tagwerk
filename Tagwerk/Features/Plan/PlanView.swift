import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum. Am Mac steht sie
/// als ausklappbare Seitenleiste links, damit sie neben jedem Tag zum Ziehen bereitliegt.
/// iPhone: Liste mit einem Kopf pro Tag; Halten und Ziehen sortiert um und verschiebt zwischen Tagen.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var newTaskDay: Date?
    @State private var showNewTask = false
    /// iPhone: Tag, über dem gerade eine Karte aus der Ablage schwebt.
    @State private var targetDay: Date?
    /// Zählt hoch, wenn „Heute“ gedrückt wird; Board und Liste scrollen darauf zu heute.
    @State private var jumpToToday = 0
    @AppStorage(SettingKey.planSidebar) private var showSidebar = true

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
            if usesBoard { board } else { list }
        }
        .background(Color.twBackground)
        .navigationTitle("Woche planen")
        .sheet(isPresented: $showNewTask) { TaskEditSheet(day: newTaskDay) }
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
        let task = TaskItem(title: habit.name, day: day, quest: habit.quest)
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
    /// einzigen ForEach, damit .onMove (Halten und Ziehen wie auf Start) auch über Tage hinweg geht.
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
            return [PlanRow.header(day)] + dayTasks.map { PlanRow.task($0, day: day) }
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
        List {
            ForEach(rows) { row in
                switch row {
                case .header(let day):
                    // Bewusst nicht moveDisabled: zwischen zwei unbeweglichen Zeilen lässt die Liste
                    // nichts ablegen, leere Tage wären dann kein Ziel. Einen Kopf zu ziehen bewirkt nichts (siehe move).
                    header(day)
                case .task(let task, let day):
                    let isPast = day.map { $0 < Day.today } ?? false
                    TaskRow(task: task)
                        .opacity(isPast ? TW.Size.pastDayOpacity : 1)
                        .moveDisabled(task.isDone)
                }
            }
            .onMove(perform: move)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay { trayDropTargets }
    }

    /// Solange eine Karte aus der Ablage gezogen wird, liegen die Tage (heute bis +7) als Ablageziele über der Liste.
    @ViewBuilder private var trayDropTargets: some View {
        if app.tray.state == .dragging {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: TW.Space.s) {
                ForEach(Day.planDays.filter { $0 >= Day.today }, id: \.self) { day in
                    Text(title(day))
                        .font(.twBody).foregroundStyle(Color.twTextPrimary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color.twSurface1, in: RoundedRectangle(cornerRadius: TW.Radius.card))
                        .overlay {
                            if targetDay == day {
                                RoundedRectangle(cornerRadius: TW.Radius.card).stroke(Color.twAccent, lineWidth: 2)
                            }
                        }
                        .onDrop(of: [.plainText], delegate: PlanDayDropDelegate(
                            hover: { targeted in
                                if targeted { targetDay = day } else if targetDay == day { targetDay = nil }
                            },
                            commit: { raw in
                                let ok = dropFromTray(raw, on: day)
                                targetDay = nil
                                app.tray.finishDrag(reopen: !ok)
                            }))
                }
            }
            .padding(TW.Space.m)
            .frame(maxHeight: .infinity, alignment: .top)
        }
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
                Button {
                    newTaskDay = day
                    showNewTask = true
                } label: {
                    Image(systemName: Icon.add)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.twAccent)
                .accessibilityLabel("Aufgabe für \(title) hinzufügen")
            }
        }
        .foregroundStyle(day.map { Calendar.current.isDateInToday($0) } == true ? Color.twAccent : Color.twTextPrimary)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: TW.Space.m, leading: TW.Space.m, bottom: 0, trailing: TW.Space.m))
    }

    /// Nach dem Ziehen gehört jede Aufgabe zu dem Tageskopf darüber; der Tag wird neu nummeriert.
    /// Ablegen in einem vergangenen Tag (dort steht nur Erledigtes) macht nichts.
    private func move(from source: IndexSet, to destination: Int) {
        var moved = rows
        moved.move(fromOffsets: source, toOffset: destination)
        if case .task? = moved.first { return }   // über den ersten Tag gezogen
        var day: Date?
        var dayTasks: [TaskItem] = []
        var changes: [(TaskItem, Date?, Int)] = []
        func flush() {
            for (position, task) in dayTasks.enumerated() { changes.append((task, day, position)) }
            dayTasks = []
        }
        for row in moved {
            switch row {
            case .header(let next):
                flush()
                day = next
            case .task(let task, _):
                dayTasks.append(task)
            }
        }
        flush()
        let movedTasks = source.compactMap { index -> TaskItem? in
            if case .task(let task, _) = rows[index] { task } else { nil }
        }
        guard movedTasks.count == source.count else { return }   // ein Tageskopf wurde gezogen
        let target = changes.first { movedTasks.contains($0.0) }?.1
        if let target, target < Day.today { return }
        for (task, newDay, position) in changes {
            if movedTasks.contains(task) { task.day = newDay }
            task.sortIndex = position
        }
    }

    // MARK: Mac / iPad

    private var board: some View {
        #if os(macOS)
        // „Irgendwann“ gleitet vom linken Fensterrand über den Plan und bleibt dort verbunden.
        ZStack(alignment: .topLeading) {
            dayBoard
            if showSidebar {
                DayColumn(day: nil, tasks: backlog) { toggleSidebar() }
                    .padding(.bottom, TW.Space.l)
                    .transition(.move(edge: .leading))
            } else {
                Button("„Irgendwann“ einblenden", systemImage: Icon.sidebar) { toggleSidebar() }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(width: TW.Size.sidebarToggle, height: TW.Size.sidebarToggle)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(.leading, TW.Space.s)
                    .help("„Irgendwann“ einblenden")
                    .transition(.opacity)
            }
        }
        #else
        dayBoard
        #endif
    }

    private func toggleSidebar() {
        withAnimation(TW.Motion.standard) { showSidebar.toggle() }
    }

    private var dayBoard: some View {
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
                .padding(.horizontal, TW.Space.l)
                .padding(.bottom, TW.Space.l)
            }
            // Heute in den Blick holen, wie Quest beim Öffnen des Plans.
            .onAppear { proxy.scrollTo(Day.today, anchor: .center) }
            .onChange(of: jumpToToday) {
                withAnimation { proxy.scrollTo(Day.today, anchor: .center) }
            }
        }
    }
}

/// Ablegen der Ablage-Karte auf eine Tages-Kachel. Die Karte kommt als NSItemProvider (Text), wie im Kalender.
private struct PlanDayDropDelegate: DropDelegate {
    let hover: (Bool) -> Void
    let commit: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover(true) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }
    func dropExited(info: DropInfo) { hover(false) }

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
    @State private var isTargeted = false
    /// Karte, über der gerade gezogen wird: die Aufgabe landet davor.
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
        .dropDestination(for: String.self) { items, _ in
            place(items, at: tasks.count)
        } isTargeted: { isTargeted = $0 }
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
                // Platz, damit die Linie über der ersten und unter der letzten Karte nicht abgeschnitten wird.
                .padding(.vertical, TW.Space.xs / 2 + 1)
            }
        }
        .padding(TW.Space.s)
        .frame(width: TW.Size.boardColumn)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func card(_ task: TaskItem) -> some View {
        let index = tasks.firstIndex(of: task) ?? tasks.count
        return TaskRow(task: task)
            .draggable(task.uid.uuidString)
            .dropDestination(for: String.self) { items, _ in
                place(items, at: index)
            } isTargeted: { targeted in
                if targeted { targetedIndex = index } else if targetedIndex == index { targetedIndex = nil }
            }
            .overlay(alignment: .top) {
                if targetedIndex == index { dropLine.offset(y: -TW.Space.xs / 2 - 1) }
            }
    }

    /// Ablegeposition beim Ziehen; liegt in der Lücke zwischen zwei Karten und verschiebt nichts.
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
                .fill(isToday ? Color.twAccent : Color.twHairline)
                .frame(height: isToday ? 2 : 1)
        }
    }

    private func place(_ items: [String], at index: Int) -> Bool {
        guard !isPast else { return false }
        let moved = items.compactMap { raw -> TaskItem? in
            guard let uid = UUID(uuidString: raw) else { return nil }
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid && !$0.isDone })
            return try? context.fetch(descriptor).first
        }
        TaskActions.place(moved, on: day, in: tasks, at: index)
        return !moved.isEmpty
    }
}
