import SwiftUI
import SwiftData

/// Woche planen (6.2), aufgebaut wie Quests Plan: eine Spalte pro Tag (gestern bis in sieben Tagen)
/// mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, Filter und Auge im Kopf.
/// Ältere Tage zeigt der Rückblick.
/// Zusätzlich (fehlt in Quest): die Spalte „Irgendwann“ für Aufgaben ohne Datum.
/// iPhone: Liste mit einem Abschnitt pro Tag.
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

    private var list: some View {
        List {
            ForEach(Day.planDays, id: \.self) { day in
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
            // Ziehen statt .onMove: .onMove ordnet nur innerhalb eines Abschnitts um,
            // zwischen Tagen kam deshalb nie etwas an.
            ForEach(tasks) { TaskRow(task: $0).draggable($0.uid.uuidString) }
                .dropDestination(for: String.self) { ids, index in
                    drop(ids, on: day, into: tasks, at: index)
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
            // Leere Tage haben keine Zeile als Ziel: Ablegen auf der Überschrift hängt hinten an.
            .dropDestination(for: String.self) { ids, _ in
                drop(ids, on: day, into: tasks, at: tasks.count)
                return !isPast
            }
        }
    }

    /// Legt gezogene Aufgaben an Position `index` des Tages ab und nummeriert den Tag neu.
    private func drop(_ ids: [String], on day: Date?, into tasks: [TaskItem], at index: Int) {
        guard !(day.map { $0 < Day.today } ?? false) else { return }
        let moved = ids.compactMap { id in allTasks.first { $0.uid.uuidString == id && !$0.isDone } }
        TaskActions.place(moved, on: day, in: tasks, at: index)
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
                                place(items, at: index)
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
