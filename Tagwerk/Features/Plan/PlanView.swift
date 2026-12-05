import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum.
/// iPhone: Liste mit einem Kopf pro Tag; Halten und Ziehen sortiert um und verschiebt zwischen Tagen.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var newTaskDay: Date?
    @State private var showNewTask = false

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

    /// Eine Zeile der iPhone-Liste: Tageskopf oder Aufgabe. Köpfe und Aufgaben stehen in einem
    /// einzigen ForEach, damit .onMove (Halten und Ziehen wie auf Start) auch über Tage hinweg geht.
    private enum PlanRow: Identifiable {
        case header(Date?)
        case task(TaskItem, day: Date?)
        /// Unsichtbarer Ablageplatz unter einem leeren Tag: zwischen zwei Köpfen allein nimmt die Liste nichts an.
        case empty(Date?)

        var id: String {
            switch self {
            case .header(let day): "header-\(day?.timeIntervalSince1970 ?? -1)"
            case .task(let task, _): task.uid.uuidString
            case .empty(let day): "empty-\(day?.timeIntervalSince1970 ?? -1)"
            }
        }
    }

    private var rows: [PlanRow] {
        let days: [Date?] = Day.planDays + [nil]
        return days.flatMap { day -> [PlanRow] in
            let dayTasks = day.map { tasks(on: $0) } ?? backlog
            let isPast = day.map { $0 < Day.today } ?? false
            let content = dayTasks.isEmpty && !isPast
                ? [PlanRow.empty(day)]
                : dayTasks.map { PlanRow.task($0, day: day) }
            return [PlanRow.header(day)] + content
        }
    }

    private var list: some View {
        List {
            ForEach(rows) { row in
                switch row {
                case .header(let day):
                    header(day).moveDisabled(true)
                case .task(let task, let day):
                    let isPast = day.map { $0 < Day.today } ?? false
                    TaskRow(task: task)
                        .opacity(isPast ? TW.Size.pastDayOpacity : 1)
                        .moveDisabled(task.isDone)
                        // Liefert beim Ziehen die Aufgabe, damit das Feld leerer Tage sie annehmen kann.
                        .itemProvider { NSItemProvider(object: task.uid.uuidString as NSString) }
                case .empty:
                    // Unsichtbare, bewegliche Zeile als Ablageziel; das sichtbare Feld steht im Tageskopf
                    // und weicht beim Ziehen deshalb nicht aus.
                    Color.clear
                        .frame(height: 1)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    // Bewusst nicht moveDisabled: zwischen zwei unbeweglichen Zeilen lässt die Liste
                    // nichts ablegen. Den Platzhalter selbst zu ziehen bewirkt nichts (siehe move).
                }
            }
            .onMove(perform: move)
        }
        .environment(\.defaultMinListRowHeight, 0)   // sonst wäre die unsichtbare Zeile 44 pt hoch
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func header(_ day: Date?) -> some View {
        let title = day?.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) ?? "Irgendwann"
        let isPast = day.map { $0 < Day.today } ?? false
        let isEmpty = !isPast && (day.map { tasks(on: $0) } ?? backlog).isEmpty
        return VStack(spacing: TW.Space.xxs) {
            HStack(alignment: .firstTextBaseline) {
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
            // Leerer Tag: gestricheltes Feld, in das man eine Aufgabe hineinziehen kann.
            if isEmpty {
                EmptyDayDropField { ids in
                    let moved = ids.compactMap { id in allTasks.first { $0.uid.uuidString == id && !$0.isDone } }
                    TaskActions.place(moved, on: day, in: [], at: 0)
                    return !moved.isEmpty
                }
                .padding(.bottom, TW.Space.rowGap)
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
            case .empty:
                break
            }
        }
        flush()
        let movedTasks = source.compactMap { index -> TaskItem? in
            if case .task(let task, _) = rows[index] { task } else { nil }
        }
        guard !movedTasks.isEmpty else { return }   // nur der Platzhalter wurde gezogen
        let target = changes.first { movedTasks.contains($0.0) }?.1
        if let target, target < Day.today { return }
        for (task, newDay, position) in changes {
            if movedTasks.contains(task) { task.day = newDay }
            task.sortIndex = position
        }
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

/// Gestricheltes Feld unter einem leeren Tag im iPhone-Plan; leuchtet, solange eine Aufgabe darüber ist.
private struct EmptyDayDropField: View {
    let onDrop: ([String]) -> Bool
    @State private var isTargeted = false

    var body: some View {
        RoundedRectangle.tw(TW.Radius.card)
            .strokeBorder(isTargeted ? Color.twAccent : Color.twHairline,
                          style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: isTargeted ? [] : TW.Size.inputDash))
            .background(isTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : .clear,
                        in: RoundedRectangle.tw(TW.Radius.card))
            .frame(height: TW.Size.inputHeight)
            .animation(TW.Motion.quick, value: isTargeted)
            .dropDestination(for: String.self) { ids, _ in return onDrop(ids) } isTargeted: { isTargeted = $0 }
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
