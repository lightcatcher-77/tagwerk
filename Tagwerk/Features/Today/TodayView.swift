import SwiftUI
import SwiftData

/// Start (6.1), aufgebaut wie Quests Start: Datum als Überschrift, rechts oben Zeit heute und
/// Wochenbalken, links die Aufgaben mit Eingabefeld oben (Oben/Unten, # für Quest),
/// Filter und Auge, Erledigtes als Stapel; rechts die Tages-Zeitleiste mit erfasster und geplanter Zeit und Terminen.
/// Abweichung von Quest: eine gemeinsame, frei sortierbare Liste statt „Quest-Aufgaben“ und „Sonstiges“,
/// darüber liegengebliebene Aufgaben der Vortage mit „Heute“ bzw. Wahl eines anderen Tages.
struct TodayView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var entries: [TimeEntry]
    @Query private var timeboxes: [Timebox]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showDone = false
    @State private var isWideWindow = true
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

    private var today: Date { Day.today }

    /// Offene Aufgaben von heute.
    private var openTasks: [TaskItem] {
        allTasks.filter { !$0.isDone && $0.day.map(Calendar.current.isDateInToday) == true }
            .sorted { $0.sortIndex < $1.sortIndex }
    }
    /// Liegengebliebene Aufgaben der Vortage, älteste zuerst.
    private var overdueTasks: [TaskItem] {
        allTasks.filter { !$0.isDone && ($0.day ?? today) < today && app.shows($0) }
            .sorted { ($0.day ?? today) < ($1.day ?? today) }
    }
    private var shownOpen: [TaskItem] { openTasks.filter { app.shows($0) } }
    private var draggedOpenTask: TaskItem? {
        shownOpen.first { $0.uid == app.tray.draggedTaskID }
    }
    /// Die Lücke folgt dem Ziehen; die gespeicherte Reihenfolge bleibt bis zum Ablegen erhalten.
    private var previewOpen: [TaskItem] {
        guard let dragged = draggedOpenTask, let dropIndex else { return shownOpen }
        var tasks = shownOpen.filter { $0.uid != dragged.uid }
        tasks.insert(dragged, at: min(dropIndex, tasks.count))
        return tasks
    }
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
        let indexed = Dictionary(uniqueKeysWithValues: values.map { ($0.id, $0) })
        let saved = reminders.todayOrder.compactMap { indexed[$0] }
        let savedIDs = Set(saved.map(\.id))
        let positions = saved + values.filter { !savedIDs.contains($0.id) }
        var tasks = previewOpen.makeIterator()
        return positions.map { item in
            if case .task = item, let task = tasks.next() { return .task(task) }
            return item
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
        allTasks.filter { $0.isDone && Calendar.current.isDateInToday($0.doneAt ?? .distantPast) && app.shows($0) }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
    private var todayEntries: [TimeEntry] { entries.filter { $0.start >= today } }
    private var todayTimeboxes: [Timebox] {
        timeboxes.filter { $0.start < Day.adding(1, to: today) && $0.end > today }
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
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: TWFormat.dayTitle(.now)) {
                // Eine Zeile als Ganzes, damit der Kopf auf dem iPhone nie untereinander umbricht.
                HStack(spacing: TW.Space.s) {
                    dayStats
                    #if os(iOS)
                    // iPhone: Fokus und Einstellungen als Glas-Knöpfe im Kopf (Mac: Timer-Pille bzw. Menü).
                    if isCompact { Spacer(minLength: 0) }
                    HeaderIconButton(title: "Fokus", systemImage: Icon.focus) { app.showFocus = true }
                    HeaderIconButton(title: "Einstellungen", systemImage: Icon.settings) { app.showSettings = true }
                    #endif
                }
            }
            // iPhone: Rand 16 wie im Design-System; die Listenzeilen bringen ihren Rand selbst mit.
            .padding(.horizontal, isCompact ? TW.Space.m : 0)
            HStack(alignment: .top, spacing: TW.Space.l) {
                list
                if showsTimeline {
                    timeline.frame(width: TW.Size.timelineColumn)
                }
            }
        }
        .padding(.horizontal, isCompact ? 0 : TW.Space.l)
        .onGeometryChange(for: Bool.self) { $0.size.width >= TW.Size.wideLayoutMinWidth } action: {
            isWideWindow = $0
        }
        .background(Color.twBackground)
        .navigationTitle("Start")
        .onAppear(perform: syncTray)
        .onChange(of: backlog.map(\.uid)) { syncTray() }
        .onChange(of: reminders.reminders.map { "\($0.id):\($0.due.timeIntervalSince1970)" }) { syncTray() }
        .onChange(of: app.section) { if app.section == .today { syncTray() } }
        .onDisappear { app.tray.release("Start") }
    }

    private func syncTray() {
        guard app.section == .today else { return }
        app.tray.configure(title: "Start", tracksHover: false, tasks: backlog)
        // Erinnerungen haben immer ein Datum: heute stehen sie in der Liste, andere Tage gehören nicht in die Ablage.
        app.tray.reminders = []
        // Start verwendet das feste Stundenraster, unabhängig vom Zoom im Kalender-Tab.
        app.tray.hourHeight = TW.Size.hourHeight
    }

    /// Rechts oben wie bei Quest: „16 min heute“ und, falls Quests ein Wochenpensum haben, der Balken dagegen.
    private var dayStats: some View {
        HStack(alignment: .center, spacing: TW.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xxs) {
                Text(TWFormat.duration(trackedToday)).font(.twSection).monospacedDigit()
                Text("heute").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            .fixedSize()
            if let pensum {
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    ProgressBarTW(value: pensum.done / TimeInterval(pensum.goalHours * 3600), color: .twAccent)
                        .frame(width: TW.Size.weekBarWidth)
                    Text("\(TWFormat.duration(pensum.done)) / \(pensum.goalHours) h diese Woche")
                        .font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        // Feste Höhe: der Fortschrittsbalken (GeometryReader) darf die Kopfzeile nie in die Höhe ziehen.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var list: some View {
        List {
            if !overdueTasks.isEmpty || reminders.reminders.contains(where: { $0.due < today }) {
                Text("ÜBERFÄLLIG").font(.twCaption).tracking(1).foregroundStyle(Color.twWarning)
                    .plainRow()
                ForEach(reminders.sorted(reminders.reminders.filter { $0.due < today })) { reminder in
                    DeviceReminderRow(reminder: reminder).plainRow()
                }
                ForEach(overdueTasks) { task in
                    TaskRow(task: task, accessory: AnyView(RescheduleButtons(task: task)), showsPlannedTimebox: true)
                        .accessibilityAction(named: "Auf heute") {
                            TaskActions.move(task, to: today, toasts: toasts)
                        }
                }
            }

            HStack {
                Text("AUFGABEN").font(.twCaption).tracking(1).foregroundStyle(Color.twTextSecondary)
                Spacer()
                TaskFilterButtons()
            }
            .plainRow()

            QuickInputBar(day: today, inline: true,
                          presetQuest: quests.first { $0.persistentModelID == app.effectiveQuestFilter })
                .plainRow()

            if openTasks.isEmpty && doneTasks.isEmpty && reminders.completedToday.isEmpty && reminders.onDay(today).isEmpty {
                EmptyStateView(symbol: Icon.today,
                               title: "Noch nichts für heute",
                               message: "Tippe oben eine Aufgabe ein oder hol dir welche aus dem Plan.")
                    .plainRow()
            } else if !openTasks.isEmpty && shownOpen.isEmpty {
                Text("Keine Aufgaben passen zu diesen Filtern.")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .plainRow()
            } else if openTasks.isEmpty && reminders.onDay(today).isEmpty {
                Text("Alles erledigt.")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .plainRow()
            }

            Section {
                ForEach(todayItems) { item in
                    switch item {
                    case .reminder(let reminder):
                        DeviceReminderRow(reminder: reminder, allowsReordering: false)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                                reminderFrames[reminder.id] = $0
                            }
                            .plainRow()
                    case .task(let task):
                    TaskRow(task: task, showsPlannedTimebox: true)
                        #if os(iOS)
                        .opacity(app.tray.draggedTaskID == task.uid ? 0 : 1)
                        #else
                        // Eine vollständig transparente Quellansicht verliert in AppKit
                        // während der laufenden Drag-Sitzung ihr Hit-Testing.
                        .opacity(app.tray.draggedTaskID == task.uid ? 0.25 : 1)
                        #endif
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                            rowFrames[task.uid] = $0
                        }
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
                        ForEach(doneTasks) { TaskRow(task: $0, showsPlannedTimebox: true) }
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
                }
            }
        }
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: TW.Size.addButton + TW.Space.l) }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity)
        // Eine feste Ablagefläche verwendet dieselben Koordinaten wie die Einfügelinie.
        // Zeilen in einer List melden ihre Lage zuverlässig im Fensterraum.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            listTop = $0.minY
            listHeight = $0.height
        }
        .overlay(alignment: .topLeading) { dropLine }
        #if os(macOS)
        .overlay {
            TodayListDropSurface(tray: app.tray,
                hover: { updateDropIndex($0) },
                rowFramesForDrag: { rowFrames[$0] },
                commit: { raw, y in
                    let index = draggedOpenTask == nil ? insertionIndex(at: y) : dropIndex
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
                            let index = draggedOpenTask == nil ? insertionIndex(at: y) : dropIndex
                            if let index {
                                if app.tray.draggedReminder != nil { dropReminder(at: index) }
                                else { dropTask(raw, at: index) }
                            } else { app.tray.finishDrag(reopen: true) }
                            withAnimation(TW.Motion.standard) { dropIndex = nil }
                        }))
            }
        }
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

    /// Zeilenrahmen relativ zur Liste.
    private var openFrames: [CGRect] {
        shownOpen.compactMap { rowFrames[$0.uid]?.offsetBy(dx: 0, dy: -listTop) }
    }

    private func lineY(for index: Int) -> CGFloat? {
        if let dragged = app.tray.draggedReminder {
            let rows = visibleReminderDropRows(excluding: dragged.id)
            if rows.isEmpty { return reminderFrames[dragged.id].map { $0.minY - listTop - TW.Space.rowGap } }
            return TodayDropPosition.line(at: index, rows: rows, gap: TW.Space.rowGap)
        }
        if let dragged = draggedOpenTask, let frame = rowFrames[dragged.uid] {
            return frame.minY - listTop - TW.Space.rowGap
        }
        let frames = openFrames
        guard frames.count == shownOpen.count, !frames.isEmpty else { return nil }
        if index == 0 { return frames[0].minY - TW.Space.rowGap }
        return frames[index - 1].maxY + TW.Space.rowGap
    }

    /// Einfügeposition aus der Fingerhöhe; außerhalb der offenen Aufgaben keine.
    private func insertionIndex(at y: CGFloat) -> Int? {
        if let dragged = app.tray.draggedReminder {
            let items = todayItems.filter { $0.id != "reminder:" + dragged.id }
            if items.isEmpty { return 0 }
            return TodayDropPosition.insertion(at: y, rows: visibleReminderDropRows(excluding: dragged.id),
                                               margin: TW.Size.tapTarget)
        }
        if openTasks.isEmpty { return 0 }
        let frames = openFrames
        guard frames.count == shownOpen.count, let top = frames.map(\.minY).min(),
              let bottom = frames.map(\.maxY).max(),
              y >= top - TW.Size.tapTarget, y <= bottom + TW.Size.tapTarget else { return nil }
        return shownOpen.filter { $0.uid != draggedOpenTask?.uid }
            .compactMap { rowFrames[$0.uid]?.offsetBy(dx: 0, dy: -listTop) }
            .filter { $0.midY < y }.count
    }

    private func visibleReminderDropRows(excluding id: String) -> [TodayDropPosition.Row] {
        todayItems.filter { $0.id != "reminder:" + id }.enumerated().compactMap { index, item in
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
        if !Calendar.current.isDateInToday(reminder.due) {
            guard reminders.moveToDay(reminder, day: today) else {
                toasts.show(reminders.error ?? "Erinnerung konnte nicht verschoben werden")
                app.tray.finishDrag(reopen: true)
                return
            }
        }
        var ids = todayItems.map(\.id).filter { $0 != "reminder:" + reminder.id }
        ids.insert("reminder:" + reminder.id, at: min(index, ids.count))
        reminders.setTodayOrder(ids)
        app.tray.finishDrag(reopen: false)
    }

    /// Legt die gezogene Aufgabe (auch überfällig oder aus der Ablage) an diese Stelle von heute.
    private func dropTask(_ raw: String, at index: Int) {
        let candidates = shownOpen.filter { $0.uid != draggedOpenTask?.uid }
        let target = index < candidates.count
            ? openTasks.firstIndex(of: candidates[index]) ?? openTasks.count
            : openTasks.count
        placeInToday(raw, at: target)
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
                        DayTimeline(day: today, entries: todayEntries, timeboxes: todayTimeboxes,
                                    deviceEvents: events, tray: app.tray)
                    }
                    .padding(TW.Space.s)
                }
                .onAppear {
                    let hour = Calendar.current.component(.hour, from: .now)
                    proxy.scrollTo(max(0, hour - 4), anchor: .top)
                }
            }
        }
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .padding(.bottom, TW.Space.m)
    }

    /// Habits werden beim Ablegen zu Tagesaufgaben und teilen die Einfügeposition mit normalen Aufgaben.
    private func placeInToday(_ raw: String, at index: Int) {
        let destination = openTasks
        let moved: TaskItem
        let isNewHabit = raw == AblageTray.habitPayload
        if isNewHabit {
            guard let habit = app.tray.draggedHabit else {
                app.tray.finishDrag(reopen: true)
                return
            }
            guard !(habit.instances ?? []).contains(where: { $0.day.map(Calendar.current.isDateInToday) == true }) else {
                toasts.show("„\(habit.name)“ ist heute schon dran")
                app.tray.finishDrag(reopen: true)
                return
            }
            moved = TaskItem(title: habit.name, day: today, quest: habit.quest, deliverable: habit.deliverable)
            context.insert(moved)
            moved.habit = habit
        } else {
            guard let uid = UUID(uuidString: raw),
                  let task = allTasks.first(where: { $0.uid == uid && !$0.isDone }) else {
                app.tray.finishDrag(reopen: true)
                return
            }
            moved = task
        }
        let previous = (destination + (isNewHabit || destination.contains(moved) ? [] : [moved]))
            .map { ($0, $0.day, $0.sortIndex) }
        TaskActions.place([moved], on: today, in: destination, at: index)
        toasts.show(isNewHabit ? "Habit „\(moved.title)“ hinzugefügt" : "Auf heute gelegt") {
            if isNewHabit { context.delete(moved) }
            for (task, day, sortIndex) in previous {
                task.day = day
                task.sortIndex = sortIndex
            }
        }
        app.tray.finishDrag(reopen: false)
    }
}

#if os(macOS)
/// Bleibt über die gesamte Sitzung dieselbe NSView, auch wenn SwiftUI Zeilen aktualisiert.
struct TodayListDropSurface: NSViewRepresentable {
    let tray: PlannedTrayModel
    let hover: (CGFloat?) -> Void
    let rowFramesForDrag: (UUID) -> CGRect?
    let commit: (String, CGFloat) -> Bool

    func makeNSView(context: Context) -> DropView { DropView() }

    func updateNSView(_ view: DropView, context: Context) {
        view.tray = tray
        view.hover = hover
        view.rowFramesForDrag = rowFramesForDrag
        view.commit = commit
    }

    final class DropView: NSView {
        weak var tray: PlannedTrayModel?
        var hover: ((CGFloat?) -> Void)?
        var rowFramesForDrag: ((UUID) -> CGRect?)?
        var commit: ((String, CGFloat) -> Bool)?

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
                  sender.draggingPasteboard.string(forType: .string) != nil else { return [] }
            sender.animatesToDestination = false
            if let id = tray?.draggedTaskID, let frame = rowFramesForDrag?(id) {
                sender.enumerateDraggingItems(options: [], for: self, classes: [NSString.self], searchOptions: [:]) { item, _, _ in
                    let old = item.draggingFrame
                    item.draggingFrame = CGRect(x: old.midX - frame.width / 2,
                                                y: old.midY - frame.height / 2,
                                                width: frame.width, height: frame.height)
                }
            }
            hover?(convert(sender.draggingLocation, from: nil).y)
            return .move
        }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { update(sender) }
        override func draggingExited(_ sender: (any NSDraggingInfo)?) { hover?(nil) }
        override func draggingEnded(_ sender: any NSDraggingInfo) { hover?(nil) }

        override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            tray?.isDragging == true && sender.draggingPasteboard.string(forType: .string) != nil
        }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            guard let raw = sender.draggingPasteboard.string(forType: .string) else { return false }
            let y = convert(sender.draggingLocation, from: nil).y
            let accepted = commit?(raw, y) ?? false
            hover?(nil)
            return accepted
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
            ?? (tray.draggedHabit != nil ? AblageTray.habitPayload : tray.draggedTaskID?.uuidString)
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
                    }), range: Day.today...Day.adding(7)) { picking = false }
                    .presentationCompactAdaptation(.popover)
                }
        }
        .font(.twMeta)
        .buttonStyle(.glass)
    }
}

private extension View {
    /// Zeile ohne Trenner und Hintergrund (Kopfzeile, Eingabe, Hinweise in der Liste).
    func plainRow() -> some View {
        listRowSeparator(.hidden)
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
            Text(value).font(.system(.title, design: .rounded, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)   // iPhone: drei Kacheln nebeneinander
                .foregroundStyle(valueColor)
            if let detail {
                Text(detail).font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: TW.Size.statTileMinHeight, alignment: .leading)
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .accessibilityElement(children: .combine)
    }
}
