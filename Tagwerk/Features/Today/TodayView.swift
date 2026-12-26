import SwiftUI
import SwiftData

/// Start (6.1), aufgebaut wie Quests Start: Datum als Überschrift, rechts oben Zeit heute und
/// Wochenbalken, links die Aufgaben mit Eingabefeld oben (Oben/Unten, # für Quest),
/// Filter und Auge, Erledigtes als Stapel; rechts die Tages-Zeitleiste mit erfasster und geplanter Zeit und Terminen.
/// Abweichung von Quest: eine gemeinsame, frei sortierbare Liste statt „Quest-Aufgaben“ und „Sonstiges“,
/// darüber liegengebliebene Aufgaben der Vortage mit „Heute“ bzw. Wahl eines anderen Tages.
struct TodayView: View {
    var sidebarWidth: CGFloat = 0
    init(sidebarWidth: CGFloat = 0) { self.sidebarWidth = sidebarWidth }
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var entries: [TimeEntry]
    @Query private var timeboxes: [Timebox]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showDone = false
    @State private var isWideWindow = true
    @State private var headerHeight: CGFloat = 0
    private let deviceCalendars = DeviceCalendarStore.shared
    private let reminders = DeviceReminderStore.shared
    /// Lage der offenen Aufgaben in der Liste, für die Einfügelinie beim Ziehen.
    @State private var rowFrames: [UUID: CGRect] = [:]
    @State private var reminderFrames: [String: CGRect] = [:]
    /// Oberkante der Liste im Fenster; Zeilenrahmen und Ablageposition werden darauf umgerechnet.
    @State private var listTop: CGFloat = 0
    @State private var listHeight: CGFloat = 0
    /// Einfügeposition in `shownOpen` während des Ziehens.
    @State private var dropIndex: Int?
    #if os(iOS)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsHeaderGlass = false
    #endif

    private var today: Date { Day.today }

    /// Offene Aufgaben von heute.
    private var openTasks: [TaskItem] {
        allTasks.filter { !$0.isDone && $0.day.map { Calendar.current.isDate($0, inSameDayAs: today) } == true }
    }
    /// Liegengebliebene Aufgaben der Vortage, älteste zuerst.
    private var overdueTasks: [TaskItem] {
        allTasks.filter { !$0.isDone && ($0.day ?? today) < today && app.shows($0) }
            .sorted { ($0.day ?? today) < ($1.day ?? today) }
    }
    private var shownOpen: [TaskItem] { openTasks.filter { app.shows($0) } }
    private enum TodayItem: Identifiable {
        case task(TaskItem)
        case reminder(DeviceReminder)
        var id: String {
            switch self {
            case .task(let task): "task:" + task.uid.uuidString
            case .reminder(let reminder): "reminder:" + reminder.id
            }
        }
    }

    private var todayItems: [TodayItem] {
        let values = reminders.onDay(today).map { TodayItem.reminder($0) } + shownOpen.map { TodayItem.task($0) }
        let savedIDs = reminders.planOrder(for: today).map { id in
            id.hasPrefix("reminder-") ? "reminder:" + id.dropFirst(9) : "task:" + id
        }
        return MixedTaskOrder.arrange(values, savedIDs: savedIDs, id: \.id) {
            if case .task = $0 { return true }
            return false
        }
    }

    private func frame(for item: TodayItem) -> CGRect? {
        switch item {
        case .task(let task): rowFrames[task.uid]
        case .reminder(let reminder): reminderFrames[reminder.id]
        }
    }

    private var backlog: [TaskItem] {
        allTasks.filter { $0.day == nil && !$0.isDone && app.shows($0) }
            .sorted { $0.sortIndex < $1.sortIndex }
    }
    private var doneTasks: [TaskItem] {
        allTasks.filter { $0.isDone && Day.contains($0.doneAt ?? .distantPast, in: today) && app.shows($0) }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
    private var todayEntries: [TimeEntry] { entries.filter { Day.contains($0.start, in: today) } }
    private var todayTimeboxes: [Timebox] {
        timeboxes.filter { Day.contains($0.start, in: today) && SystemFocusFilter.shared.shows($0.quest ?? $0.task?.quest) }
    }
    private var trackedToday: TimeInterval { todayEntries.reduce(0) { $0 + $1.duration } }
    /// Nur mit mindestens einer aktiven Quest mit Wochenpensum.
    private var pensum: (done: TimeInterval, goalHours: Int)? {
        Quest.weekPensum(of: quests, weekStart: Day.weekStart())
    }
    private var isCompact: Bool { sizeClass == .compact }
    private var showsTimeline: Bool {
        #if os(macOS)
        isWideWindow
        #else
        // iPad: erst ab 760 pt Breite (mini 6 hochkant: 744 pt → einspaltig wie ein schmales Mac-Fenster).
        sizeClass == .regular && isWideWindow
        #endif
    }

    var body: some View {
        Group {
            #if os(iOS)
            if showsTimeline {
                HStack(alignment: .top, spacing: TW.Space.l) {
                    list
                    timeline.frame(width: TW.Size.timelineColumn)
                }
            } else {
                list
            }
            #else
            ZStack(alignment: .top) {
            HStack(alignment: .top, spacing: TW.Space.l) {
                list
                if showsTimeline {
                    timeline
                        #if os(macOS)
                        .padding(.top, headerHeight)
                        #endif
                        .frame(width: TW.Size.timelineColumn)
                }
            }
            #if os(macOS)
            todayHeader
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            #endif
            }
            #endif
        }
        #if os(iOS)
        .safeAreaBar(edge: .top, spacing: 0) {
            todayHeader
        }
        #endif
        .padding(.horizontal, isCompact ? 0 : TW.Space.l)
        .onGeometryChange(for: Bool.self) { $0.size.width >= TW.Size.wideLayoutMinWidth } action: {
            isWideWindow = $0
        }
        .background(Color.twTodayBackdrop)
        .navigationTitle("Heute")
        .onAppear(perform: syncTray)
        .onChange(of: backlog.map(\.uid)) { syncTray() }
        .onChange(of: reminders.reminders.map { "\($0.id):\($0.due.timeIntervalSince1970)" }) { syncTray() }
        .onChange(of: app.section) { if app.section == .today { syncTray() } }
        .onDisappear { app.tray.release("Heute") }
    }

    private var todayHeader: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            if isCompact || typeSize.isAccessibilitySize {
                Text(TWFormat.dayTitle(today).replacingOccurrences(of: ", ", with: ",\n"))
                    .font(.twLargeTitle)
                    .fixedSize(horizontal: false, vertical: true)
                headerActions
            } else {
                HStack {
                    Text(TWFormat.dayTitle(today)).font(.twLargeTitle)
                    Spacer(minLength: TW.Space.s)
                    headerActions
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, isCompact ? TW.Space.m : 0)
        #if os(iOS)
        .padding(.leading, isCompact ? 0 : TW.Size.headerButton + TW.Space.l)
        .padding(.top, TW.Space.s)
        #else
        .padding(.top, isCompact ? TW.Space.s : TW.Space.l)
        #endif
        .padding(.bottom, TW.Space.m)
        .background {
            ZStack {
                #if os(macOS)
                Color.twTodayBackdrop
                #elseif os(iOS)
                if reduceTransparency {
                    Color.twTodayBackdrop
                } else {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .opacity(showsHeaderGlass ? 1 : 0)
                        .animation(reduceMotion ? nil : TW.Motion.quick, value: showsHeaderGlass)
                }
                #endif
                if !reduceTransparency {
                    TodayHeaderGlow()
                }
            }
            .clipped()
            .padding(.horizontal, isCompact ? 0 : -TW.Space.l)
            .padding(.leading, -sidebarWidth)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    private var headerActions: some View {
        // Sehr große Schrift: Kennzahlen und Knöpfe untereinander.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.s))
                                                  : AnyLayout(HStackLayout(spacing: TW.Space.s))
        return layout {
            dayStats
            #if os(iOS)
            if isCompact && !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: TW.Space.s) {
                HeaderIconButton(title: "Fokus", systemImage: Icon.focusTarget) { app.showFocus = true }
                HeaderIconButton(title: "Einstellungen", systemImage: Icon.settings) { app.showSettings = true }
            }
            #endif
        }
    }

    private func syncTray() {
        guard app.section == .today else { return }
        app.tray.configure(title: "Heute", tracksHover: false, tasks: backlog)
        // Erinnerungen haben immer ein Datum: heute stehen sie in der Liste, andere Tage gehören nicht in die Ablage.
        app.tray.reminders = []
        // Start verwendet das feste Stundenraster, unabhängig vom Zoom im Kalender-Tab.
        app.tray.hourHeight = TW.Size.hourHeight
    }

    /// Rechts oben wie bei Quest: „0:16 heute“ und, falls Quests ein Wochenpensum haben, der Balken dagegen.
    private var dayStats: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xs))
                                                  : AnyLayout(HStackLayout(alignment: .center, spacing: TW.Space.m))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xxs) {
                Text(TWFormat.duration(trackedToday)).font(.twSection).monospacedDigit()
                Text("heute").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            .fixedSize()
            if let pensum {
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    ProgressBarTW(value: pensum.done / TimeInterval(pensum.goalHours * 3600), color: .twAccent)
                        .frame(width: typeSize.isAccessibilitySize ? nil : TW.Size.weekBarWidth)
                    Text("\(TWFormat.duration(pensum.done)) / \(TWFormat.duration(minutes: pensum.goalHours * 60)) diese Woche")
                        .font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        // Feste Höhe: der Fortschrittsbalken (GeometryReader) darf die Kopfzeile nie in die Höhe ziehen.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var tasksLabel: some View {
        Text("Aufgaben").font(.twSection)
    }

    @ViewBuilder private var todayRows: some View {
        #if os(iOS)
        let trackFrames = app.tray.isDragging
        #endif
        #if os(macOS)
        Color.clear
            .frame(height: headerHeight)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .accessibilityHidden(true)
        #endif
        if !overdueTasks.isEmpty || reminders.reminders.contains(where: { $0.day < today }) {
            Text("Überfällig").font(.twSection).foregroundStyle(Color.twWarning)
                .plainRow()
            ForEach(reminders.sorted(reminders.reminders.filter { $0.day < today })) { reminder in
                DeviceReminderRow(reminder: reminder).plainRow()
            }
            ForEach(overdueTasks) { task in
                TaskRow(task: task, accessory: AnyView(RescheduleButtons(task: task)), showsPlannedTimebox: true)
                    .todayRowSpacing(TW.Space.rowGap)
                    .accessibilityAction(named: "Auf heute") {
                        TaskActions.move(task, to: today, toasts: toasts)
                    }
            }
        }

        // Passt der Name der gefilterten Quest nicht mehr daneben (iPhone), rücken die Knöpfe unter die Überschrift.
        ViewThatFits(in: .horizontal) {
            HStack {
                tasksLabel
                Spacer()
                TaskFilterButtons()
                    .layoutPriority(1)   // sonst teilt sich die Zeile den Platz mit dem Spacer und kürzt den Namen
            }
            VStack(alignment: .leading, spacing: TW.Space.xs) {
                tasksLabel
                TaskFilterButtons()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .plainRow()

        QuickInputBar(day: today, inline: true,
                      presetQuest: quests.first { $0.persistentModelID == app.effectiveQuestFilter })
            .plainRow()

        if openTasks.isEmpty && doneTasks.isEmpty && reminders.completedToday.isEmpty && reminders.onDay(today).isEmpty {
            EmptyStateView(symbol: Icon.today,
                           title: "Noch nichts für heute",
                           message: "Tippe oben eine Aufgabe ein oder hol dir welche aus dem Plan.",
                           usesTagwerkLogo: true)
                .plainRow()
        } else if !openTasks.isEmpty && shownOpen.isEmpty {
            Text("Keine Aufgaben passen zu diesen Filtern.")
                .font(.twMeta)
                .foregroundStyle(Color.twTextSecondary)
                .plainRow()
        } else if openTasks.isEmpty && reminders.onDay(today).isEmpty {
            VStack(spacing: TW.Space.s) {
                Sunrise()
                Text("Alles erledigt.")
                    .font(.twSection)
            }
            .frame(maxWidth: .infinity)
            .padding(TW.Space.xl)
            .plainRow()
        }

        Section {
            ForEach(todayItems) { item in
                switch item {
                case .reminder(let reminder):
                    DeviceReminderRow(reminder: reminder, allowsReordering: false)
                        .onGeometryChange(for: CGRect?.self) { proxy in
                            #if os(iOS)
                            trackFrames ? proxy.frame(in: .global) : nil
                            #else
                            proxy.frame(in: .global)
                            #endif
                        } action: { frame in
                            if let frame { reminderFrames[reminder.id] = frame }
                        }
                        .plainRow()
                case .task(let task):
                TaskRow(task: task, showsPlannedTimebox: true)
                    #if os(iOS)
                    .opacity(app.tray.draggedTasks.contains(task) ? 0 : 1)
                    #else
                    // Eine vollständig transparente Quellansicht verliert in AppKit
                    // während der laufenden Drag-Sitzung ihr Hit-Testing.
                    .opacity(app.tray.draggedTasks.contains(task) ? 0.25 : 1)
                    #endif
                    .onGeometryChange(for: CGRect?.self) { proxy in
                        #if os(iOS)
                        trackFrames ? proxy.frame(in: .global) : nil
                        #else
                        proxy.frame(in: .global)
                        #endif
                    } action: { frame in
                        if let frame { rowFrames[task.uid] = frame }
                    }
                    .todayRowSpacing(TW.Space.rowGap)
                    // Die Zeilen-Einstellungen aus TaskRow erneut, sonst greifen sie hinter den Messern nicht.
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                              bottom: TW.Space.rowGap, trailing: TW.Space.m))
                }
            }
        }

        if !doneTasks.isEmpty || !reminders.completedToday.isEmpty {
            Section {
                if showDone {
                    ForEach(doneTasks) { TaskRow(task: $0, showsPlannedTimebox: true).todayRowSpacing(TW.Space.rowGap) }
                    ForEach(reminders.completedToday) { DeviceReminderRow(reminder: $0).plainRow() }
                }
            } header: {
                Button {
                    withAnimation(TW.Motion.standard) { showDone.toggle() }
                } label: {
                    HStack {
                        Text("\(doneTasks.count + reminders.completedToday.count) erledigt")
                        Spacer()
                        Text(showDone ? "Einklappen" : "Alle anzeigen")
                    }
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .contentShape(Rectangle())
                }
                .twPlainButtonStyle()
                .textCase(nil)
                .todayRowSpacing(TW.Space.rowGap)
            }
        }
    }

    private var taskList: some View {
        List { todayRows }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
    }

    @ViewBuilder private var scrollContent: some View {
        #if os(iOS)
        if #available(iOS 27, *) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { todayRows }
                    .padding(.horizontal, TW.Space.m)
                    .swipeActionsContainer()
            }
        } else {
            taskList
        }
        #else
        taskList
        #endif
    }

    private var list: some View {
        scrollContent
        #if os(iOS)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: TW.Size.addButton + TW.Space.l) }
        #endif
        .scrollEdgeEffectHidden(true, for: .top)
        #if os(iOS)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 0.5
        } action: { _, scrolled in
            showsHeaderGlass = scrolled
        }
        #elseif os(macOS)
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectHidden(isCompact, for: .bottom)
        #endif
        .frame(maxWidth: .infinity)
        // Eine feste Ablagefläche verwendet dieselben Koordinaten wie die Einfügelinie.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            listTop = $0.minY
            listHeight = $0.height
        }
        .overlay(alignment: .topLeading) { dropLine }
        #if os(macOS)
        .overlay {
            TaskListDropSurface(tray: app.tray, headerHeight: headerHeight, bottomInset: TW.Size.addButton + TW.Space.l,
                hover: { updateDropIndex($0) },
                rowFramesForDrag: { rowFrames[$0] },
                commit: { raw, y in
                    let index = insertionIndex(at: y)
                    if let index {
                        if app.tray.draggedReminder != nil { dropReminder(at: index) }
                        else { dropTask(raw, at: index) }
                    }
                    dropIndex = nil
                    return index != nil
                })
        }
        #else
        .overlay {
            if app.tray.isDragging {
                Color.clear
                    .contentShape(Rectangle())
                    .onDrop(of: [.plainText], delegate: TodayListDropDelegate(
                        tray: app.tray,
                        hover: { y in updateDropIndex(y) },
                        commit: { raw, y in
                            let index = insertionIndex(at: y)
                            if let index {
                                if app.tray.draggedReminder != nil { dropReminder(at: index) }
                                else { dropTask(raw, at: index) }
                            } else { app.tray.finishDrag(reopen: true) }
                            withAnimation(TW.Motion.standard) { dropIndex = nil }
                        }))
            }
        }
        .modifier(TaskListAutoScroll(tray: app.tray, headerHeight: headerHeight))
        #endif
        .sensoryFeedback(.selection, trigger: dropIndex) { _, index in index != nil }
        .onChange(of: app.tray.isDragging) { _, dragging in if !dragging { dropIndex = nil } }
    }

    /// Blaue Linie zwischen zwei Karten wie im Plan.
    @ViewBuilder private var dropLine: some View {
        if let dropIndex, let y = lineY(for: dropIndex) {
            Capsule().fill(Color.twAccent)
                .frame(height: 3)
                .padding(.horizontal, TW.Space.m)
                .offset(y: y - 1.5)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    private var remainingItems: [TodayItem] {
        todayItems.filter { item in
            switch item {
            case .task(let task): !app.tray.draggedTasks.contains(task)
            case .reminder(let reminder): reminder.id != app.tray.draggedReminder?.id
            }
        }
    }

    private func lineY(for index: Int) -> CGFloat? {
        let rows = visibleDropRows()
        return TodayDropPosition.line(at: index, rows: rows, gap: TW.Space.rowGap)
    }

    private func insertionIndex(at y: CGFloat) -> Int? {
        let items = remainingItems
        if items.isEmpty { return 0 }
        return TodayDropPosition.insertion(at: y, rows: visibleDropRows(),
                                           margin: TW.Size.tapTarget)
    }

    private func visibleDropRows() -> [TodayDropPosition.Row] {
        remainingItems.enumerated().compactMap { index, item in
            guard let frame = frame(for: item)?.offsetBy(dx: 0, dy: -listTop),
                  frame.maxY >= 0, frame.minY <= listHeight else { return nil }
            return TodayDropPosition.Row(index: index, frame: frame)
        }
    }

    private func updateDropIndex(_ y: CGFloat?) {
        let next = y.flatMap(insertionIndex(at:))
        if next != dropIndex {
            withAnimation(TW.Motion.standard) { dropIndex = next }
        }
    }

    private func dropReminder(at index: Int) {
        guard let reminder = app.tray.draggedReminder else { return }
        if reminder.day != today {
            guard reminders.moveToDay(reminder, day: today) else {
                toasts.show(reminders.error ?? "Erinnerung konnte nicht verschoben werden")
                app.tray.finishDrag(reopen: true)
                return
            }
        }
        var ids = todayItems.map(\.id).filter { $0 != "reminder:" + reminder.id }
        ids.insert("reminder:" + reminder.id, at: min(index, ids.count))
        reminders.setPlanOrder(ids.map { id in
            id.hasPrefix("reminder:") ? "reminder-" + id.dropFirst(9) : String(id.dropFirst(5))
        }, for: today)
        app.tray.finishDrag(reopen: false)
    }

    /// Legt die gezogene Aufgabe (auch überfällig oder aus der Ablage) an diese Stelle von heute.
    private func dropTask(_ raw: String, at index: Int) {
        let items = remainingItems
        let nextTask = items.dropFirst(min(index, items.count)).compactMap { item -> TaskItem? in
            if case .task(let task) = item { return task }
            return nil
        }.first
        let target = nextTask.flatMap { next in openTasks.firstIndex { $0.uid == next.uid } } ?? openTasks.count
        let moved = placeInToday(raw, at: target)
        if !moved.isEmpty {
            var ids = items.map(\.id)
            ids.insert(contentsOf: moved.map { "task:" + $0.uid.uuidString }, at: min(index, ids.count))
            reminders.setPlanOrder(ids.map { id in
                id.hasPrefix("reminder:") ? "reminder-" + id.dropFirst(9) : String(id.dropFirst(5))
            }, for: today)
        }
    }

    /// Tages-Zeitleiste wie bei Quest, scrollt beim Öffnen zur aktuellen Uhrzeit.
    private var timeline: some View {
        let events = deviceCalendars.events(on: today)
        return VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack {
                Text("Kalender").font(.twSection)
                Spacer()
                DeviceCalendarMenu(store: deviceCalendars)
            }
            .padding(.horizontal, TW.Space.s)
            .padding(.top, TW.Space.s)
            if events.contains(where: \.isAllDay) {
                AllDayRow(days: [today], events: { _ in events })
                    .padding(.horizontal, TW.Space.s)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        HourLabels()
                        DayTimeline(day: today, entries: todayEntries.filter { SystemFocusFilter.shared.shows($0.task?.quest) }, timeboxes: todayTimeboxes,
                                    deviceEvents: events, tray: app.tray, trailingReserve: TW.Size.addButtonReserve)
                    }
                    .padding(TW.Space.s)
                }
                .onAppear {
                    let hour = Int(Date.now.timeIntervalSince(Day.start(of: today)) / 3600)
                    proxy.scrollTo(max(0, hour - 4), anchor: .top)
                }
            }
        }
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .twCardLift(TW.Radius.m)
        .padding(.bottom, TW.Space.m)
    }

    /// Habits werden beim Ablegen zu Tagesaufgaben und teilen die Einfügeposition mit normalen Aufgaben.
    private func placeInToday(_ raw: String, at index: Int) -> [TaskItem] {
        let destination = openTasks
        let moved: TaskItem
        let isNewHabit = raw == AblageTray.habitPayload
        if isNewHabit {
            guard let habit = app.tray.draggedHabit else {
                app.tray.finishDrag(reopen: true)
                return []
            }
            guard !(habit.instances ?? []).contains(where: { $0.day.map { Calendar.current.isDate($0, inSameDayAs: today) } == true }) else {
                toasts.show("„\(habit.name)“ ist heute schon dran")
                app.tray.finishDrag(reopen: true)
                return []
            }
            moved = TaskItem(title: habit.name, day: today, quest: habit.quest, deliverable: habit.deliverable)
            context.insert(moved)
            moved.habit = habit
        } else if raw == AblageTray.questPayload, let quest = app.tray.draggedQuest {
            // Wie auf der Ziel-Leiste: die nächste offene Aufgabe der Quest ohne Tag.
            guard let task = (quest.tasks ?? []).filter({ !$0.isDone && $0.day == nil }).sorted(by: { $0.sortIndex < $1.sortIndex }).first else {
                toasts.show("Keine offene Aufgabe ohne Tag in „\(quest.compactName)“")
                app.tray.finishDrag(reopen: true)
                return []
            }
            moved = task
        } else {
            guard let uid = UUID(uuidString: raw),
                  let task = allTasks.first(where: { $0.uid == uid && !$0.isDone }) else {
                app.tray.finishDrag(reopen: true)
                return []
            }
            moved = task
        }
        let previousOrder = reminders.planOrder(for: today)
        let sameDay = moved.day.map { Calendar.current.isDate($0, inSameDayAs: today) } ?? false
        let group = app.tray.tasksForDrop(moved)
        let previous = (destination + group.filter { !isNewHabit && !destination.contains($0) })
            .map { ($0, $0.day, $0.sortIndex) }
        TaskActions.place(group, on: today, in: destination, at: index)
        toasts.show(isNewHabit ? "Habit „\(moved.title)“ hinzugefügt" : (sameDay ? "Umgeplant" : "Auf heute gelegt")) {
            reminders.setPlanOrder(previousOrder, for: today)
            if isNewHabit { context.delete(moved) }
            for (task, day, sortIndex) in previous {
                task.day = day
                task.sortIndex = sortIndex
            }
        }
        app.tray.finishDrag(reopen: false)
        return group
    }
}

#if os(macOS)
/// Bleibt über die gesamte Sitzung dieselbe NSView, auch wenn SwiftUI Zeilen aktualisiert.
struct TaskListDropSurface: NSViewRepresentable {
    let tray: PlannedTrayModel
    var headerHeight: CGFloat = 0
    var bottomInset: CGFloat = 0
    let hover: (CGFloat?) -> Void
    let rowFramesForDrag: (UUID) -> CGRect?
    let commit: (String, CGFloat) -> Bool

    func makeNSView(context: Context) -> DropView { DropView() }

    func updateNSView(_ view: DropView, context: Context) {
        view.tray = tray
        view.headerHeight = headerHeight
        view.bottomInset = bottomInset
        if tray.isDragging { view.startTracking() } else { view.stopScrolling() }
        view.hover = hover
        view.rowFramesForDrag = rowFramesForDrag
        view.commit = commit
    }

    final class DropView: NSView {
        weak var tray: PlannedTrayModel?
        var hover: ((CGFloat?) -> Void)?
        var rowFramesForDrag: ((UUID) -> CGRect?)?
        var commit: ((String, CGFloat) -> Bool)?

        var headerHeight: CGFloat = 0
        var bottomInset: CGFloat = 0
        private var scrollTimer: Timer?
        private var lastScrollTime: TimeInterval = 0
        private var tracksMouse = false
        private var pointer = CGPoint.zero
        private weak var scrollView: NSScrollView?

        // Die Ablagefläche liegt über der Liste, nicht in deren ScrollView.
        private func list(in view: NSView) -> NSScrollView? {
            guard !view.isHidden, view.bounds.contains(view.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: self)) else { return nil }
            if let scroll = view as? NSScrollView, let document = scroll.documentView,
               document.bounds.height > scroll.contentSize.height {
                return scroll
            }
            for child in view.subviews {
                if let found = list(in: child) { return found }
            }
            return nil
        }

        func startTracking() {
            guard !tracksMouse else { return }
            stopScrolling()
            tracksMouse = true
            lastScrollTime = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, self.tray?.isDragging == true else {
                        timer.invalidate()
                        return
                    }
                    self.pointer = self.convert(window.mouseLocationOutsideOfEventStream, from: nil)
                    if self.scrollView == nil, let root = window.contentView { self.scrollView = self.list(in: root) }
                    self.scrollStep()
                }
            }
            scrollTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func updateScroll(at point: CGPoint) {
            pointer = point
            if tracksMouse { return }
            if scrollView == nil, let root = window?.contentView { scrollView = list(in: root) }
            guard scrollView != nil, speed != 0 else { stopScrolling(); return }
            guard scrollTimer == nil else { return }
            // Auch bei ruhender Maus und während der nativen Drag-Schleife weiterlaufen.
            lastScrollTime = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self else { timer.invalidate(); return }
                    self.scrollStep()
                }
            }
            scrollTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func scrollStep() {
            guard tray?.isDragging == true, window != nil else { stopScrolling(); return }
            guard let scrollView else { return }
            // Verzögerte Timer-Ticks ausgleichen, ohne nach Pausen weit zu springen.
            let now = ProcessInfo.processInfo.systemUptime
            let seconds = min(now - lastScrollTime, 0.1)
            lastScrollTime = now
            let clip = scrollView.contentView
            var rect = clip.bounds
            rect.origin.y += speed * seconds
            clip.scroll(to: clip.constrainBoundsRect(rect).origin)
            scrollView.reflectScrolledClipView(clip)
            hover?(pointer.y)
        }

        private var speed: CGFloat {
            guard let scrollView else { return 0 }
            var viewport = convert(scrollView.bounds, from: scrollView).intersection(bounds)
            viewport.origin.y += headerHeight
            viewport.size.height -= headerHeight + bottomInset
            return TaskListAutoScroll.speed(at: pointer, in: viewport)
        }

        func stopScrolling() {
            scrollTimer?.invalidate()
            scrollTimer = nil
            tracksMouse = false
        }

        override var isFlipped: Bool { true }

        init() {
            super.init(frame: .zero)
            registerForDraggedTypes([.string])
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard tray?.isDragging == true,
                  bounds.contains(convert(point, from: superview)) else { return nil }
            return self
        }

        private func update(_ sender: any NSDraggingInfo) -> NSDragOperation {
            guard tray?.isDragging == true,
                  sender.draggingPasteboard.string(forType: .string) != nil else {
                stopScrolling()
                hover?(nil)
                return []
            }
            sender.animatesToDestination = false
            if let id = tray?.draggedTaskID, let frame = rowFramesForDrag?(id) {
                sender.enumerateDraggingItems(options: [], for: self, classes: [NSString.self], searchOptions: [:]) { item, _, _ in
                    let old = item.draggingFrame
                    item.draggingFrame = CGRect(x: old.midX - frame.width / 2,
                                                y: old.midY - frame.height / 2,
                                                width: frame.width, height: frame.height)
                }
            }
            let point = convert(sender.draggingLocation, from: nil)
            updateScroll(at: point)
            hover?(point.y)
            return .move
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
        override func draggingExited(_ sender: (any NSDraggingInfo)?) { if !tracksMouse { stopScrolling() }; hover?(nil) }
        override func draggingEnded(_ sender: any NSDraggingInfo) { stopScrolling(); hover?(nil) }

        override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            tray?.isDragging == true && sender.draggingPasteboard.string(forType: .string) != nil
        }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            stopScrolling()
            hover?(nil)
            guard tray?.isDragging == true,
                  let raw = sender.draggingPasteboard.string(forType: .string) else { return false }
            return commit?(raw, convert(sender.draggingLocation, from: nil).y) ?? false
        }
    }
}
#endif

private struct TodayListDropDelegate: DropDelegate {
    let tray: PlannedTrayModel
    let hover: (CGFloat?) -> Void
    let commit: (String, CGFloat) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover(info.location.y) }
    func dropExited(info: DropInfo) { hover(nil) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        hover(info.location.y)
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        // Lokale Drags direkt verarbeiten, bevor die Ablage ihre Habit-Referenz freigibt.
        let raw = tray.draggedReminder.map { ReminderDrag.prefix + $0.id }
            ?? (tray.draggedHabit != nil ? AblageTray.habitPayload
                : tray.draggedQuest != nil ? AblageTray.questPayload : tray.draggedTaskID?.uuidString)
        if let raw {
            commit(raw, info.location.y)
            return true
        }
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let y = info.location.y
        provider.loadObject(ofClass: NSString.self) { object, _ in
            Task { @MainActor in commit(object as? String ?? "", y) }
        }
        return true
    }
}

/// Überfällige Aufgabe: mit einem Klick auf heute, oder im Kalender einen der nächsten sieben Tage wählen
/// (weiter voraus zeigt der Plan nicht).
private struct RescheduleButtons: View {
    let task: TaskItem
    @Environment(ToastCenter.self) private var toasts
    @State private var picking = false

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            Button("Heute") { TaskActions.move(task, to: Day.today, toasts: toasts) }
            Button("Anderer Tag", systemImage: Icon.week) { picking = true }
                .labelStyle(.iconOnly)
                .popover(isPresented: $picking) {
                    TWDatePopover(selection: Binding(get: { Day.today }, set: { day in
                        TaskActions.move(task, to: day, toasts: toasts)
                    }), range: Day.today...Day.adding(7), onSomeday: {
                        TaskActions.move(task, to: nil, toasts: toasts)
                        picking = false
                    }) { picking = false }
                    .presentationCompactAdaptation(.popover)
                }
        }
        .font(.twMeta)
        .buttonStyle(.glass)
        .fixedSize()   // „Heute“ bleibt auch im schmalen Fenster lesbar.
    }
}

private extension View {
    @ViewBuilder func todayRowSpacing(_ gap: CGFloat) -> some View {
        #if os(iOS)
        if #available(iOS 27, *) {
            padding(.vertical, gap)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Zeile ohne Trenner und Hintergrund (Kopfzeile, Eingabe, Hinweise in der Liste).
    func plainRow() -> some View {
        todayRowSpacing(TW.Space.xxs)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: TW.Space.xxs, leading: TW.Space.m,
                                      bottom: TW.Space.xxs, trailing: TW.Space.m))
    }
}

/// Kennzahl-Kachel (solide), z. B. im Rückblick und in der Quests-Übersicht.
struct StatTile: View {
    let label: String
    let value: String
    var detail: String? = nil
    var valueColor: Color = .twTextPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(label).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            Text(value).font(.twNumber).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)   // iPhone: drei Kacheln nebeneinander
                .foregroundStyle(valueColor)
            if let detail {
                Text(detail).font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: TW.Size.statTileMinHeight, alignment: .leading)
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .twCardLift(TW.Radius.m)
        .accessibilityElement(children: .combine)
    }
}
