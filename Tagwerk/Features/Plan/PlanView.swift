import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum.
/// iPhone: Liste mit einem Kopf pro Tag; kurz halten und ziehen sortiert um und verschiebt zwischen Tagen,
/// dabei erscheint an jedem Tag ein Ablagefeld.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var newTaskDay: Date?
    @State private var showNewTask = false
    // Ziehen im iPhone-Plan
    @State private var dragged: TaskItem?
    @State private var dragPoint: CGPoint = .zero
    @State private var rowFrames: [String: CGRect] = [:]
    @State private var listHeight: CGFloat = 0
    @State private var scrollTask: Task<Void, Never>?
    @GestureState private var isPressing = false
    private static let listSpace = "planList"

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
    }

    // MARK: iPhone

    /// Eine Zeile der iPhone-Liste: Tageskopf, Aufgabe oder (nur beim Ziehen) Ablagefeld am Ende eines Tages.
    private enum PlanRow: Identifiable {
        case header(Date?)
        case task(TaskItem, day: Date?)
        case dropZone(Date?)

        var id: String {
            switch self {
            case .header(let day): "header-\(day?.timeIntervalSince1970 ?? -1)"
            case .task(let task, _): task.uid.uuidString
            case .dropZone(let day): "drop-\(day?.timeIntervalSince1970 ?? -1)"
            }
        }
    }

    private func dayTasks(_ day: Date?) -> [TaskItem] { day.map { tasks(on: $0) } ?? backlog }
    private func isPast(_ day: Date?) -> Bool { day.map { $0 < Day.today } ?? false }

    private var rows: [PlanRow] {
        let days: [Date?] = Day.planDays + [nil]
        return days.flatMap { day -> [PlanRow] in
            let zone = dragged != nil && !isPast(day) ? [PlanRow.dropZone(day)] : []
            return [PlanRow.header(day)] + dayTasks(day).map { PlanRow.task($0, day: day) } + zone
        }
    }

    /// Eigene Geste statt .onMove, weil sich dort die Haltezeit nicht einstellen lässt:
    /// kurz halten und bewegen hebt die Aufgabe an, stilles Halten öffnet das Kontextmenü.
    private var list: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(rows) { row in
                    rowView(row)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.listSpace)) } action: {
                            rowFrames[row.id] = $0
                        }
                        .onDisappear { rowFrames[row.id] = nil }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .coordinateSpace(.named(Self.listSpace))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            .overlay(alignment: .topLeading) { dragPreview }
            .onChange(of: dragPoint) { autoScroll(proxy) }
            .sensoryFeedback(.impact, trigger: dragged?.uid)
            // Abgebrochene Geste (z. B. weil das Kontextmenü aufgeht) ruft kein onEnded auf.
            .onChange(of: isPressing) { _, pressing in if !pressing { endDrag() } }
        }
    }

    @ViewBuilder private func rowView(_ row: PlanRow) -> some View {
        switch row {
        case .header(let day):
            header(day)
        case .task(let task, let day):
            TaskRow(task: task)
                .opacity(dragged === task ? 0.3 : isPast(day) ? TW.Size.pastDayOpacity : 1)
                .gesture(dragGesture(task), isEnabled: !task.isDone && !isPast(day))
        case .dropZone(let day):
            let isTarget = target(at: dragPoint)?.day == day
            RoundedRectangle.tw(TW.Radius.card)
                .strokeBorder(isTarget ? Color.twAccent : Color.twHairline,
                              style: StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
                .background(isTarget ? Color.twAccent.opacity(TW.Size.accentTint) : .clear,
                            in: RoundedRectangle.tw(TW.Radius.card))
                .overlay { Text("Hier ablegen").font(.twMeta).foregroundStyle(Color.twTextSecondary) }
                .frame(height: TW.Size.dropZoneHeight)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                          bottom: TW.Space.rowGap, trailing: TW.Space.m))
        }
    }

    private func dragGesture(_ task: TaskItem) -> some Gesture {
        LongPressGesture(minimumDuration: TW.Size.dragHold)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.listSpace)))
            .updating($isPressing) { _, pressing, _ in pressing = true }
            .onChanged { value in
                guard case .second(true, let drag?) = value else { return }
                // Erst ab etwas Weg anheben, sonst kommt stilles Halten nicht mehr beim Menü an.
                if dragged == nil && hypot(drag.translation.width, drag.translation.height) < TW.Size.dragStartDistance {
                    return
                }
                if dragged == nil { withAnimation(TW.Motion.quick) { dragged = task } }
                dragPoint = drag.location
            }
            .onEnded { value in
                if case .second(true, let drag?) = value,
                   hypot(drag.translation.width, drag.translation.height) >= TW.Size.dragStartDistance,
                   let target = target(at: drag.location) {
                    withAnimation(TW.Motion.standard) {
                        TaskActions.place([task], on: target.day, in: dayTasks(target.day), at: target.index)
                    }
                }
                endDrag()
            }
    }

    private func endDrag() {
        scrollTask?.cancel()
        withAnimation(TW.Motion.quick) { dragged = nil }
    }

    /// Ablageort unter dem Finger: der Tag der nächsten sichtbaren Zeile darüber, und dort die Position.
    private func target(at point: CGPoint) -> (day: Date?, index: Int)? {
        var result: (day: Date?, index: Int)?
        for row in rows {
            guard let frame = rowFrames[row.id] else { continue }
            if frame.minY > point.y { break }
            switch row {
            case .header(let day):
                result = (day, 0)
            case .task(let task, let day):
                guard task !== dragged else { continue }
                let index = dayTasks(day).firstIndex(of: task) ?? 0
                result = (day, frame.midY < point.y ? index + 1 : index)
            case .dropZone(let day):
                result = (day, dayTasks(day).count)
            }
        }
        guard let result, !isPast(result.day) else { return nil }
        return result
    }

    /// Die gezogene Karte folgt dem Finger.
    @ViewBuilder private var dragPreview: some View {
        if let dragged {
            TaskCard(task: dragged)
                .padding(.horizontal, TW.Space.m)
                .shadow(radius: 12, y: 4)
                .offset(y: dragPoint.y - TW.Size.tapTarget / 2)
                .allowsHitTesting(false)
        }
    }

    /// Am oberen oder unteren Rand Zeile für Zeile weiterscrollen, solange der Finger dort bleibt.
    private func autoScroll(_ proxy: ScrollViewProxy) {
        guard dragged != nil else { return }
        let direction = dragPoint.y < TW.Size.dragScrollEdge ? -1
            : dragPoint.y > listHeight - TW.Size.dragScrollEdge ? 1 : 0
        guard direction != 0 else { scrollTask?.cancel(); scrollTask = nil; return }
        guard scrollTask == nil else { return }
        scrollTask = Task {
            while !Task.isCancelled, dragged != nil {
                let visible = rows.indices.filter { rowFrames[rows[$0].id] != nil }
                let next = direction > 0 ? (visible.last ?? 0) + 1 : (visible.first ?? 0) - 1
                guard rows.indices.contains(next) else { break }
                withAnimation(TW.Motion.quick) { proxy.scrollTo(rows[next].id) }
                try? await Task.sleep(for: .milliseconds(150))
            }
            scrollTask = nil
        }
    }

    private func header(_ day: Date?) -> some View {
        let title = day?.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) ?? "Irgendwann"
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

    // MARK: Mac / iPad

    private var board: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: TW.Space.s) {
                    ForEach(Day.planDays, id: \.self) { day in
                        DayColumn(day: day, tasks: tasks(on: day)).id(day)
                    }
                    DayColumn(day: nil, tasks: backlog)
                }
                .padding(.horizontal, TW.Space.l)
                .padding(.bottom, TW.Space.l)
            }
            // Heute in den Blick holen, wie Quest beim Öffnen des Plans.
            .onAppear { proxy.scrollTo(Day.today, anchor: .center) }
        }
    }
}

/// Eine Tagesspalte im Wochen-Board wie bei Quest: Kopf „Mi 2“ (heute mit Akzent-Linie),
/// Eingabefeld, Karten. Aufgaben lassen sich zwischen Spalten ziehen und innerhalb einer Spalte
/// umsortieren: Ablegen auf einer Karte setzt davor, Ablegen auf freier Fläche hängt hinten an.
struct DayColumn: View {
    let day: Date?
    let tasks: [TaskItem]
    @Environment(\.modelContext) private var context
    @State private var isTargeted = false

    private var isToday: Bool { day.map { Calendar.current.isDateInToday($0) } ?? false }
    private var isPast: Bool { day.map { $0 < Day.today } ?? false }
    private var plannedMinutes: Int { tasks.filter { !$0.isDone }.reduce(0) { $0 + $1.estimatedMinutes } }
    /// Tageskapazität (Design-System 6.2): 6 h.
    private let capacityMinutes = 6 * 60

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            header
            if !isPast {
                QuickInputBar(day: day, inline: true)
            }
            ScrollView {
                LazyVStack(spacing: TW.Space.xs) {
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                        TaskRow(task: task)
                            .draggable(task.uid.uuidString)
                            .dropDestination(for: String.self) { items, _ in
                                _ = place(items, at: index)
                            }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(TW.Space.s)
        .frame(width: TW.Size.boardColumn)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(isTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : Color.twSurface2.opacity(0.3),
                    in: RoundedRectangle.tw(TW.Radius.card))
        .opacity(isPast ? TW.Size.pastDayOpacity : 1)
        .dropDestination(for: String.self) { items, _ in
            place(items, at: tasks.count)
        } isTargeted: { isTargeted = $0 }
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
