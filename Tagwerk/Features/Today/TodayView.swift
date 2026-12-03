import SwiftUI
import SwiftData

/// Heute (6.1), aufgebaut wie Quests Start: eine gemeinsame, frei sortierbare Liste aus
/// Quest-Aufgaben und sonstigen Aufgaben, Quest-Zeit heute und diese Woche, Erledigtes unten.
struct TodayView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Query private var entries: [TimeEntry]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(SettingKey.weekGoalHours) private var weekGoal = SettingDefault.weekGoalHours
    @State private var showDone = false

    private var today: Date { Day.today }

    /// Offene Aufgaben von heute und liegengebliebene Aufgaben der Vortage.
    private var openTasks: [TaskItem] {
        allTasks.filter { task in
            guard !task.isDone, let day = task.day else { return false }
            return day <= today
        }
    }
    private var doneTasks: [TaskItem] {
        allTasks.filter { $0.isDone && Calendar.current.isDateInToday($0.doneAt ?? .distantPast) }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
    private func questTime(since start: Date) -> TimeInterval {
        entries.filter { $0.start >= start && $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }
    private var trackedToday: TimeInterval {
        entries.filter { $0.start >= today }.reduce(0) { $0 + $1.duration }
    }
    private var planned: TimeInterval {
        (openTasks + doneTasks).reduce(0) { $0 + TimeInterval($1.estimatedMinutes * 60) }
    }
    private var showsStatsColumn: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            list
            if showsStatsColumn {
                stats
                    .frame(width: TW.Size.statsColumn)
                    .padding(.trailing, TW.Space.l)
            }
        }
        .background(Color.twBackground)
        .navigationTitle("Heute")
        #if os(macOS)
        .safeAreaInset(edge: .bottom) {
            QuickInputBar(day: today)
                .padding(.horizontal, TW.Space.l)
                .padding(.bottom, TW.Space.s)
                .frame(maxWidth: TW.Size.listMaxWidth)
        }
        #endif
    }

    private var list: some View {
        List {
            VStack(alignment: .leading, spacing: TW.Space.xxs) {
                Text(TWFormat.dayTitle(.now))
                Text(TWFormat.daySummary(planned: planned, tracked: trackedToday)).monospacedDigit()
                if !showsStatsColumn {
                    Text("Quest-Zeit heute \(TWFormat.duration(questTime(since: today))) · Woche \(TWFormat.duration(questTime(since: Day.weekStart()))) von \(weekGoal) h")
                        .monospacedDigit()
                }
            }
            .font(.twMeta)
            .foregroundStyle(Color.twTextSecondary)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if openTasks.isEmpty && doneTasks.isEmpty {
                EmptyStateView(symbol: Icon.today,
                               title: "Noch nichts für heute",
                               message: "Plane aus der Woche oder lege mit + etwas an.",
                               actionTitle: "Aufgabe anlegen") { app.showQuickInput = true }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if openTasks.isEmpty {
                Text("Alles erledigt.")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(openTasks) { TaskRow(task: $0) }
                    .onMove(perform: move)
            }

            if !doneTasks.isEmpty {
                Section {
                    if showDone {
                        ForEach(doneTasks) { TaskRow(task: $0) }
                    }
                } header: {
                    Button {
                        withAnimation(TW.Motion.standard) { showDone.toggle() }
                    } label: {
                        HStack {
                            Text("\(doneTasks.count) erledigt")
                            Spacer()
                            Text(showDone ? "Ausblenden" : "Alle anzeigen")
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
        .frame(maxWidth: TW.Size.listMaxWidth)
        .frame(maxWidth: .infinity)
    }

    /// Rechte Spalte (Mac/iPad): Quest-Zeit heute und Woche gegen das Ziel, Deliverables.
    private var stats: some View {
        let week = questTime(since: Day.weekStart())
        let goal = TimeInterval(weekGoal * 3600)
        return ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                StatTile(label: "Quest-Zeit heute", value: TWFormat.duration(questTime(since: today)))
                HStack(spacing: TW.Space.s) {
                    StatTile(label: "Diese Woche", value: TWFormat.duration(week),
                             detail: "von \(weekGoal) h · \(TWFormat.percent(min(1, week / goal)))")
                    ProgressRingTW(value: week / goal, color: .twAccent, size: TW.Size.ringMedium)
                }
                let deliverables = quests.flatMap(\.sortedDeliverables).filter { $0.progress < 1 }
                if !deliverables.isEmpty {
                    SectionHeader(title: "Deliverables")
                        .padding(.top, TW.Space.s)
                    ForEach(deliverables) { d in
                        HStack(spacing: TW.Space.s) {
                            ProgressRingTW(value: d.progress, color: d.quest?.color.color ?? .twAccent,
                                           size: TW.Size.ringSmall)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).font(.subheadline.weight(.medium)).lineLimit(2)
                                Text("\(d.doneCount) von \(d.totalCount)").font(.twMeta).monospacedDigit()
                                    .foregroundStyle(Color.twTextSecondary)
                            }
                        }
                    }
                }
            }
            .padding(.top, TW.Space.m)
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var tasks = openTasks
        tasks.move(fromOffsets: source, toOffset: destination)
        for (index, task) in tasks.enumerated() { task.sortIndex = index }
    }
}

/// Kennzahl-Kachel (solide), z. B. im Rückblick und in der Heute-Spalte.
struct StatTile: View {
    let label: String
    let value: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(label).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            Text(value).font(.system(.title, design: .rounded, weight: .semibold)).monospacedDigit()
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
