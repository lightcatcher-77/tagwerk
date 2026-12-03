import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: jede Aufgabe steht an genau einem Tag
/// oder unter „Irgendwann“. Mac/iPad: eine Spalte pro Tag mit Ziehen & Ablegen,
/// iPhone: Liste mit einem Abschnitt pro Tag.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var weekStart = Day.weekStart()
    @State private var newTaskDay: Date?
    @State private var showNewTask = false

    private var usesBoard: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    private var backlog: [TaskItem] { allTasks.filter { $0.day == nil && !$0.isDone } }

    /// Vergangene Tage zeigen nur Erledigtes, heute und später nur Offenes (wie Quest).
    private func tasks(on day: Date) -> [TaskItem] {
        let isPast = day < Day.today
        return allTasks.filter { task in
            if isPast {
                return task.isDone && Calendar.current.isDate(task.doneAt ?? .distantPast, inSameDayAs: day)
            }
            return !task.isDone && task.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
        }
    }

    private func planned(_ tasks: [TaskItem]) -> String {
        TWFormat.duration(tasks.reduce(0) { $0 + TimeInterval($1.estimatedMinutes * 60) })
    }

    var body: some View {
        Group {
            if usesBoard { board } else { list }
        }
        .background(Color.twBackground)
        .navigationTitle("Woche planen")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Vorige Woche", systemImage: "chevron.left") { shiftWeek(-1) }
                Button("KW \(Day.weekNumber(weekStart))") { weekStart = Day.weekStart() }
                Button("Nächste Woche", systemImage: "chevron.right") { shiftWeek(1) }
            }
        }
        .sheet(isPresented: $showNewTask) { TaskEditSheet(day: newTaskDay) }
    }

    private func shiftWeek(_ delta: Int) {
        weekStart = Day.adding(7 * delta, to: weekStart)
    }

    private func addTask(on day: Date?) {
        newTaskDay = day
        showNewTask = true
    }

    // MARK: iPhone

    private var list: some View {
        List {
            section(title: "Irgendwann", day: nil, tasks: backlog)
            ForEach(Day.days(ofWeek: weekStart), id: \.self) { day in
                section(title: day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)),
                        day: day, tasks: tasks(on: day))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func section(title: String, day: Date?, tasks: [TaskItem]) -> some View {
        let isPast = day.map { $0 < Day.today } ?? false
        return Section {
            ForEach(tasks) { TaskRow(task: $0) }
                .onMove { source, destination in
                    var items = tasks
                    items.move(fromOffsets: source, toOffset: destination)
                    for (index, task) in items.enumerated() { task.sortIndex = index }
                }
                .opacity(isPast ? TW.Size.pastDayOpacity : 1)
        } header: {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: title, trailing: tasks.isEmpty ? nil : planned(tasks))
                if !isPast {
                    Button { addTask(on: day) } label: {
                        Image(systemName: Icon.add)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.twAccent)
                    .accessibilityLabel("Aufgabe für \(title) hinzufügen")
                }
            }
            .foregroundStyle(day.map { Calendar.current.isDateInToday($0) } == true ? Color.twAccent : Color.twTextPrimary)
        }
    }

    // MARK: Mac / iPad

    private var board: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: TW.Space.s) {
                DayColumn(title: "Irgendwann", day: nil, tasks: backlog, onAdd: { addTask(on: nil) })
                ForEach(Day.days(ofWeek: weekStart), id: \.self) { day in
                    DayColumn(title: day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)),
                              day: day, tasks: tasks(on: day), onAdd: { addTask(on: day) })
                }
            }
            .padding(TW.Space.l)
        }
    }
}

/// Eine Tagesspalte im Wochen-Board. Aufgaben lassen sich zwischen Spalten ziehen.
struct DayColumn: View {
    let title: String
    let day: Date?
    let tasks: [TaskItem]
    var onAdd: () -> Void
    @Environment(\.modelContext) private var context
    @State private var isTargeted = false

    private var isToday: Bool { day.map { Calendar.current.isDateInToday($0) } ?? false }
    private var isPast: Bool { day.map { $0 < Day.today } ?? false }
    private var plannedMinutes: Int { tasks.reduce(0) { $0 + $1.estimatedMinutes } }
    /// Tageskapazität (Design-System 6.2): 6 h.
    private let capacityMinutes = 6 * 60

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.twSection)
                    .foregroundStyle(isToday ? Color.twAccent : Color.twTextPrimary)
                Spacer()
                if plannedMinutes > 0 {
                    Text(TWFormat.duration(TimeInterval(plannedMinutes * 60)))
                        .font(.twMeta).monospacedDigit()
                        .foregroundStyle(plannedMinutes > capacityMinutes ? Color.twWarning : Color.twTextSecondary)
                }
                if !isPast {
                    Button(action: onAdd) { Image(systemName: Icon.add) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.twAccent)
                        .accessibilityLabel("Aufgabe für \(title) hinzufügen")
                }
            }
            ScrollView {
                LazyVStack(spacing: TW.Space.xs) {
                    ForEach(tasks) { task in
                        BoardCard(task: task)
                            .draggable(task.uid.uuidString)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(TW.Space.s)
        .frame(width: TW.Size.boardColumn)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(isTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : Color.twSurface2.opacity(isToday ? 0.6 : 0.3),
                    in: RoundedRectangle.tw(TW.Radius.card))
        .opacity(isPast ? TW.Size.pastDayOpacity : 1)
        .dropDestination(for: String.self) { items, _ in
            guard !isPast else { return false }
            for raw in items { moveTask(raw) }
            return true
        } isTargeted: { isTargeted = $0 }
    }

    private func moveTask(_ raw: String) {
        guard let uid = UUID(uuidString: raw) else { return }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })
        guard let task = try? context.fetch(descriptor).first else { return }
        task.day = day
        task.sortIndex = Int(Date.now.timeIntervalSince1970)
    }
}

/// Kompakte Karte im Wochen-Board: Farbpunkt, Titel, Kontextmenü, Tippen öffnet Details.
struct BoardCard: View {
    let task: TaskItem
    @Environment(TimerStore.self) private var timer
    @Environment(AppState.self) private var app
    @State private var editing = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TW.Space.xs) {
            Circle()
                .fill(task.quest?.color.color ?? Color.twTextSecondary)
                .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
            Text(task.title)
                .font(.subheadline.weight(.medium))
                .strikethrough(task.isDone, color: .twTextSecondary)
                .foregroundStyle(task.isDone ? Color.twTextSecondary : Color.twTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if timer.isCurrent(task) { LiveDot(color: timer.tint, pulsing: timer.isRunning) }
        }
        .padding(.horizontal, TW.Space.s)
        .padding(.vertical, TW.Space.xs)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.s))
        .overlay {
            if timer.isCurrent(task) {
                RoundedRectangle.tw(TW.Radius.s).strokeBorder(Color.twAccent, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.s))
        .onTapGesture { editing = true }
        .contextMenu { TaskMenu(task: task) }
        .onHover { inside in
            if inside { app.hoveredTask = task } else if app.hoveredTask === task { app.hoveredTask = nil }
        }
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $editing) { TaskEditSheet(task: task) }
    }
}
