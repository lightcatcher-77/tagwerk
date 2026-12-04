import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Wochentag mit eigenem
/// Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum.
/// iPhone: Liste mit einem Abschnitt pro Tag.
struct PlanView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Environment(AppState.self) private var app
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
                    Text(weekStart.formatted(.dateTime.month(.wide).year()))
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                }
                WeekSwitcher(weekStart: $weekStart, compact: !usesBoard)
            }
            .padding(.horizontal, usesBoard ? TW.Space.l : TW.Space.m)
            if usesBoard { board } else { list }
        }
        .background(Color.twBackground)
        .navigationTitle("Woche planen")
        .sheet(isPresented: $showNewTask) { TaskEditSheet(day: newTaskDay) }
    }

    // MARK: iPhone

    private var list: some View {
        List {
            ForEach(Day.days(ofWeek: weekStart), id: \.self) { day in
                section(title: day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)),
                        day: day, tasks: tasks(on: day))
            }
            section(title: "Irgendwann", day: nil, tasks: backlog)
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
        }
    }

    // MARK: Mac / iPad

    private var board: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: TW.Space.s) {
                    ForEach(Day.days(ofWeek: weekStart), id: \.self) { day in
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
/// Eingabefeld, Karten. Aufgaben lassen sich zwischen Spalten ziehen.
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
                    ForEach(tasks) { task in
                        TaskRow(task: task)
                            .draggable(task.uid.uuidString)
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
            guard !isPast else { return false }
            for raw in items { moveTask(raw) }
            return true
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

    private func moveTask(_ raw: String) {
        guard let uid = UUID(uuidString: raw) else { return }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })
        guard let task = try? context.fetch(descriptor).first else { return }
        task.day = day
        task.sortIndex = Int(Date.now.timeIntervalSince1970)
    }
}
