import SwiftUI
import SwiftData

/// Start (6.1), aufgebaut wie Quests Start: Datum als Überschrift, rechts oben Zeit heute und
/// Wochenbalken, links die Aufgaben mit Eingabefeld oben (Oben/Unten, # für Quest),
/// Filter und Auge, Erledigtes als Stapel; rechts die Tages-Zeitleiste mit erfasster Zeit.
/// Abweichung von Quest: eine gemeinsame, frei sortierbare Liste statt „Quest-Aufgaben“ und „Sonstiges“,
/// darüber liegengebliebene Aufgaben der Vortage mit „Heute“ bzw. Wahl eines anderen Tages.
struct TodayView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Query private var entries: [TimeEntry]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showDone = false
    @State private var isWideWindow = true
    #if os(iOS)
    /// Lage der offenen Aufgaben in der Liste, für die Einfügelinie beim Ziehen.
    @State private var rowFrames: [UUID: CGRect] = [:]
    /// Oberkante der Liste im Fenster; Zeilenrahmen und Ablageposition werden darauf umgerechnet.
    @State private var listTop: CGFloat = 0
    /// Einfügeposition in `shownOpen` während des Ziehens.
    @State private var dropIndex: Int?
    #endif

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
    private var backlog: [TaskItem] {
        allTasks.filter { $0.day == nil && !$0.isDone && app.shows($0) }
            .sorted { $0.sortIndex < $1.sortIndex }
    }
    private var doneTasks: [TaskItem] {
        allTasks.filter { $0.isDone && Calendar.current.isDateInToday($0.doneAt ?? .distantPast) && app.shows($0) }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
    private var todayEntries: [TimeEntry] { entries.filter { $0.start >= today } }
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
        .onChange(of: app.section) { if app.section == .today { syncTray() } }
        .onDisappear { app.tray.release("Start") }
    }

    private func syncTray() {
        guard app.section == .today else { return }
        app.tray.configure(title: "Start", tracksHover: false, tasks: backlog)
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
            if !overdueTasks.isEmpty {
                Text("ÜBERFÄLLIG").font(.twCaption).tracking(1).foregroundStyle(Color.twWarning)
                    .plainRow()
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

            QuickInputBar(day: today, inline: true)
                .plainRow()

            if openTasks.isEmpty && doneTasks.isEmpty {
                EmptyStateView(symbol: Icon.today,
                               title: "Noch nichts für heute",
                               message: "Tippe oben eine Aufgabe ein oder hol dir welche aus dem Plan.")
                    .plainRow()
            } else if !openTasks.isEmpty && shownOpen.isEmpty {
                Text("Keine Aufgaben passen zu diesen Filtern.")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .plainRow()
            } else if openTasks.isEmpty {
                Text("Alles erledigt.")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .plainRow()
            }

            Section {
                ForEach(shownOpen) { task in
                    #if os(iOS)
                    TaskRow(task: task, showsPlannedTimebox: true)
                        .opacity(app.tray.draggedTaskID == task.uid ? 0 : 1)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                            rowFrames[task.uid] = $0
                        }
                        // Die Zeilen-Einstellungen aus TaskRow erneut, sonst greifen sie hinter den Messern nicht.
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                                  bottom: TW.Space.rowGap, trailing: TW.Space.m))
                    #else
                    TaskRow(task: task, showsPlannedTimebox: true)
                        .onDrop(of: [.plainText], delegate: TodayTaskDropDelegate { raw, y in
                            dropTask(raw, on: task, after: y >= 44)
                        })
                    #endif
                }
                    #if os(macOS)
                    .onMove(perform: move)
                    #endif
            }

            if !doneTasks.isEmpty {
                Section {
                    if showDone {
                        ForEach(doneTasks) { TaskRow(task: $0, showsPlannedTimebox: true) }
                    }
                } header: {
                    Button {
                        withAnimation(TW.Motion.standard) { showDone.toggle() }
                    } label: {
                        HStack {
                            Text("\(doneTasks.count) erledigt")
                            Spacer()
                            Text(showDone ? "Einklappen" : "Alle anzeigen")
                        }
                        .font(.twMeta)
                        .foregroundStyle(Color.twTextSecondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity)
        #if os(iOS)
        // iPhone/iPad: Die List nimmt selbst keine Ablage an (weder an Zeilen noch als Ganzes).
        // Darum liegt nur während des Ziehens eine durchsichtige Ablagefläche über der Liste;
        // die Position ergibt sich aus den Zeilenrahmen.
        // Zeilen in einer List melden ihre Lage nur zuverlässig im Fensterraum.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { listTop = $0 }
        .overlay(alignment: .topLeading) { dropLine }
        .overlay {
            if app.tray.isDragging {
                Color.clear
                    .contentShape(Rectangle())
                    .onDrop(of: [.plainText], delegate: TodayListDropDelegate(
                        hover: { y in updateDropIndex(y) },
                        commit: { raw, y in
                            let index = insertionIndex(at: y)
                            withAnimation(TW.Motion.standard) { dropIndex = nil }
                            if let index { dropTask(raw, at: index) } else { app.tray.finishDrag(reopen: false) }
                        }))
            }
        }
        .animation(TW.Motion.standard, value: dropIndex)
        .sensoryFeedback(.selection, trigger: dropIndex) { _, index in index != nil }
        .onChange(of: app.tray.isDragging) { _, dragging in if !dragging { dropIndex = nil } }
        #endif
    }

    #if os(iOS)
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
        let frames = openFrames
        guard frames.count == shownOpen.count, !frames.isEmpty else { return nil }
        if index == 0 { return frames[0].minY - TW.Space.rowGap }
        return frames[index - 1].maxY + TW.Space.rowGap
    }

    /// Einfügeposition aus der Fingerhöhe; außerhalb der offenen Aufgaben keine.
    private func insertionIndex(at y: CGFloat) -> Int? {
        let frames = openFrames
        guard frames.count == shownOpen.count, let first = frames.first, let last = frames.last,
              y >= first.minY - TW.Size.tapTarget, y <= last.maxY + TW.Size.tapTarget else { return nil }
        return frames.filter { $0.midY < y }.count
    }

    private func updateDropIndex(_ y: CGFloat?) {
        let next = y.flatMap(insertionIndex(at:))
        if next != dropIndex { dropIndex = next }
    }

    /// Legt die gezogene Aufgabe (auch überfällig oder aus der Ablage) an diese Stelle von heute.
    private func dropTask(_ raw: String, at index: Int) {
        defer { app.tray.finishDrag(reopen: false) }
        guard let uid = UUID(uuidString: raw),
              let moved = allTasks.first(where: { $0.uid == uid && !$0.isDone }) else { return }
        let target = index < shownOpen.count
            ? openTasks.firstIndex(of: shownOpen[index]) ?? openTasks.count
            : openTasks.count
        TaskActions.place([moved], on: today, in: openTasks, at: target)
    }
    #endif

    /// Tages-Zeitleiste wie bei Quest, scrollt beim Öffnen zur aktuellen Uhrzeit.
    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    HourLabels()
                    DayTimeline(day: today, entries: todayEntries)
                }
                .padding(TW.Space.s)
            }
            .onAppear {
                let hour = Calendar.current.component(.hour, from: .now)
                proxy.scrollTo(max(0, hour - 4), anchor: .top)
            }
        }
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .padding(.bottom, TW.Space.m)
    }

    /// Verschiebt innerhalb der sichtbaren Aufgaben; ausgefilterte behalten ihren Platz dahinter.
    private func move(from source: IndexSet, to destination: Int) {
        var tasks = shownOpen
        tasks.move(fromOffsets: source, toOffset: destination)
        let hidden = openTasks.filter { !app.shows($0) }
        for (index, task) in (tasks + hidden).enumerated() { task.sortIndex = index }
        app.tray.finishDrag(reopen: false)
    }

    private func dropTask(_ raw: String, on target: TaskItem, after: Bool) {
        defer { app.tray.finishDrag(reopen: false) }
        guard let uid = UUID(uuidString: raw),
              let moved = openTasks.first(where: { $0.uid == uid }),
              let targetIndex = openTasks.firstIndex(where: { $0.uid == target.uid }) else { return }
        TaskActions.place([moved], on: today, in: openTasks, at: targetIndex + (after ? 1 : 0))
    }
}

#if os(iOS)
private struct TodayListDropDelegate: DropDelegate {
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
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let y = info.location.y
        provider.loadObject(ofClass: NSString.self) { object, _ in
            Task { @MainActor in commit(object as? String ?? "", y) }
        }
        return true
    }
}
#endif

private struct TodayTaskDropDelegate: DropDelegate {
    let commit: (String, CGFloat) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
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
