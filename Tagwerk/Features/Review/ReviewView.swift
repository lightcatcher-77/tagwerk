import SwiftUI
import SwiftData
import Charts

/// Wochenrückblick (6.6) aufgebaut wie in Quest: Quest-Stunden gegen das Wochenziel,
/// Tagesdurchschnitt, Anteil Quest-Arbeit, Stunden pro Tag, Stunden nach Quest,
/// Quest-Arbeit gegen Sonstiges und der Verlauf der letzten Wochen.
/// Dazu (fehlt in Quest): die erledigten Aufgaben der Woche nach Tag (Plan und Kalender zeigen nur
/// gestern bis in sieben Tagen), Deliverables und die drei Reflexionsfragen.
struct ReviewView: View {
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var entries: [TimeEntry]
    @Query private var reflections: [WeekReflection]
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var weekStart = Day.weekStart()
    @State private var reflection: WeekReflection?
    @State private var isWideWindow = true

    private struct DayValue: Identifiable {
        let day: Date
        let hours: Double
        var id: Date { day }
    }
    private struct DoneDay: Identifiable {
        let day: Date
        let tasks: [TaskItem]
        var id: Date { day }
    }
    private struct QuestValue: Identifiable {
        let name: String
        let color: Color
        let seconds: TimeInterval
        var id: String { name }
    }

    private var weekEntries: [TimeEntry] {
        let end = Day.start(of: Day.adding(7, to: weekStart))
        return entries.filter { $0.start >= Day.start(of: weekStart) && $0.start < end }
    }
    private func questTime(of list: [TimeEntry]) -> TimeInterval {
        list.filter { $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }
    private var questSeconds: TimeInterval { questTime(of: weekEntries) }
    private var totalSeconds: TimeInterval { weekEntries.reduce(0) { $0 + $1.duration } }
    private var otherSeconds: TimeInterval { totalSeconds - questSeconds }

    /// Quest-Stunden pro Tag (wie Quest; Sonstiges zählt hier nicht).
    private var perDay: [DayValue] {
        Day.days(ofWeek: weekStart).map { day in
            let seconds = questTime(of: weekEntries.filter { Day.contains($0.start, in: day) })
            return DayValue(day: day, hours: seconds / 3600)
        }
    }
    private var perQuest: [QuestValue] {
        let questEntries = weekEntries.filter { $0.task?.quest != nil }
        let groups = Dictionary(grouping: questEntries) { $0.task?.quest?.persistentModelID }
        return groups.compactMap { _, list -> QuestValue? in
            guard let quest = list.first?.task?.quest else { return nil }
            return QuestValue(name: quest.name, color: quest.color.color, seconds: list.reduce(0) { $0 + $1.duration })
        }
        .sorted { $0.seconds > $1.seconds }
    }
    /// Quest-Stunden der letzten 8 Wochen bis zur gezeigten Woche.
    private var lastWeeks: [DayValue] {
        (0..<8).reversed().map { offset in
            let start = Day.adding(-7 * offset, to: weekStart)
            let end = Day.start(of: Day.adding(7, to: start))
            return DayValue(day: start, hours: questTime(of: entries.filter { $0.start >= Day.start(of: start) && $0.start < end }) / 3600)
        }
    }
    /// Erledigte Aufgaben der Woche, nach dem Tag des Erledigens; Tage ohne Aufgaben fehlen.
    private var donePerDay: [DoneDay] {
        Day.days(ofWeek: weekStart).compactMap { day in
            let list = doneTasks
                .filter { Day.contains($0.doneAt ?? .distantPast, in: day) }
                .sorted { ($0.doneAt ?? .distantPast) < ($1.doneAt ?? .distantPast) }
            return list.isEmpty ? nil : DoneDay(day: day, tasks: list)
        }
    }
    private var isWide: Bool {
        #if os(macOS)
        isWideWindow
        #else
        // iPad: erst ab 760 pt Breite (mini 6 hochkant: 744 pt → einspaltig wie ein schmales Mac-Fenster).
        sizeClass == .regular && isWideWindow
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.m) {
                PageHeader(title: "Rückblick", subtitle: "Wie viel deiner Woche deine Quests vorangebracht hat.", sidebarSpacing: nil) {
                    WeekSwitcher(weekStart: $weekStart)
                        .layoutPriority(1)   // Der Zeitraum bleibt einzeilig, eher bricht der Untertitel um.
                }
                tiles
                HabitReviewCard(isWide: isWide)
                if totalSeconds == 0 {
                    EmptyStateView(symbol: Icon.review, title: "Keine Zeit in dieser Woche",
                                   message: "Starte einen Timer oder erfasse Arbeit im Kalender.")
                } else {
                    let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: TW.Space.s))
                                        : AnyLayout(VStackLayout(spacing: TW.Space.s))
                    layout {
                        dayChart
                        VStack(spacing: TW.Space.s) {
                            questList
                            questVersusOther
                        }
                    }
                    weeksChart
                }
                doneList
                deliverables
                if let reflection {
                    ReflectionForm(reflection: reflection)
                }
                Button("Woche planen", systemImage: Icon.week) { app.section = .plan }
                    .buttonStyle(.glassProminent)
                    .tint(.twAccent)
                    .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, sizeClass == .compact ? TW.Space.m : TW.Space.l)
            .padding(.bottom, TW.Space.l)
            #if os(macOS)
            // Platz für Plus und Timer-Pille, die über dem Inhalt liegen.
            .padding(.bottom, TW.Size.addButton + TW.Space.m)
            #endif
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= TW.Size.wideLayoutMinWidth } action: {
            isWideWindow = $0
        }
        .background {
            Color.twBackground
            PageGlow(placement: .review)
        }
        .navigationTitle("Rückblick")
        .navigationDestination(for: HabitRoute.self) { route in
            switch route {
            case .overview: HabitsView()
            case .habit(let habit): HabitDetailView(habit: habit)
            case .month(let month): HabitMonthView(month: month)
            }
        }
        .task(id: weekStart) { loadReflection() }
    }

    private var tiles: some View {
        let questShare = totalSeconds > 0 ? questSeconds / totalSeconds : 0
        let daysSoFar = weekStart == Day.weekStart()
            ? Double((Calendar.current.dateComponents([.day], from: weekStart, to: Day.today).day ?? 0) + 1)
            : 7
        // Ziel-Kachel nur, wenn aktive Quests ein Wochenpensum haben.
        let goalTile = Quest.weekPensum(of: quests, weekStart: weekStart).map { pensum in
            StatTile(label: "Quest-Stunden", value: "\(TWFormat.duration(pensum.done)) / \(TWFormat.duration(minutes: pensum.goalHours * 60))",
                     detail: "\(TWFormat.percent(pensum.done / TimeInterval(pensum.goalHours * 3600))) des Ziels",
                     valueColor: .twAccentText)
        }
        let otherTiles = Group {
            StatTile(label: "Tagesdurchschnitt", value: TWFormat.duration(totalSeconds / daysSoFar))
            StatTile(label: "Quest-Arbeit", value: TWFormat.percent(questShare),
                     detail: "Sonstiges \(TWFormat.percent(totalSeconds > 0 ? 1 - questShare : 0))")
        }
        // Schmal (iPhone): Ziel-Kachel über die volle Breite, die anderen beiden darunter.
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: TW.Space.s) { goalTile; otherTiles }
            } else if isWide {
                HStack(spacing: TW.Space.s) { goalTile; otherTiles }
            } else {
                VStack(spacing: TW.Space.s) {
                    goalTile
                    HStack(spacing: TW.Space.s) { otherTiles }
                }
            }
        }
    }

    private var dayChart: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Quest-Stunden pro Tag")
            Chart(perDay) { value in
                BarMark(x: .value("Tag", value.day, unit: .day), y: .value("Stunden", value.hours))
                    .foregroundStyle(Calendar.current.isDateInToday(value.day) ? Color.twAccentText : Color.twTextSecondary)
                    .cornerRadius(TW.Radius.xs)
                    .annotation(position: .top) {
                        Text(TWFormat.duration(value.hours * 3600))
                            .font(.twCaption).monospacedDigit()
                            .foregroundStyle(Color.twTextSecondary)
                    }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            }
            .frame(height: TW.Size.chartHeight)
        }
        .reviewCard()
    }

    private var questList: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Stunden nach Quest")
            if perQuest.isEmpty {
                Text("Keine Quest-Zeit in dieser Woche.").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            let maxSeconds = perQuest.first?.seconds ?? 1
            ForEach(perQuest) { value in
                HStack(spacing: TW.Space.s) {
                    Circle().fill(value.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                    Text(value.name).font(.twMeta).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ProgressBarTW(value: value.seconds / maxSeconds, color: value.color)
                        .frame(width: TW.Size.weekBarWidth)
                    Text(TWFormat.duration(value.seconds)).font(.twMeta).monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                }
            }
        }
        .reviewCard()
    }

    private var questVersusOther: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Quest-Arbeit und Sonstiges")
            shareBar
            let legend = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xxs))
                                                      : AnyLayout(HStackLayout(spacing: TW.Space.m))
            legend {
                Label("Quest-Arbeit · \(TWFormat.duration(questSeconds))", systemImage: "circle.fill")
                    .foregroundStyle(Color.twAccentText)
                Label("Sonstiges · \(TWFormat.duration(otherSeconds))", systemImage: "circle.fill")
                    .foregroundStyle(Color.twTextSecondary)
            }
            .font(.twCaption)
        }
        .reviewCard()
    }

    /// Anteile von Quest-Arbeit und Sonstigem in den Farben der Legende.
    private var shareBar: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                if questSeconds > 0 {
                    Capsule().fill(Color.twAccentText).frame(width: geo.size.width * questSeconds / totalSeconds)
                }
                if otherSeconds > 0 { Capsule().fill(Color.twTextSecondary) }
            }
        }
        .frame(height: TW.Size.progressBar)
        .accessibilityHidden(true)
    }

    private var weeksChart: some View {
        let average = lastWeeks.map(\.hours).reduce(0, +) / Double(lastWeeks.count)
        return VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Quest-Stunden der letzten Wochen")
            VStack(alignment: .trailing, spacing: 0) {
                Text("Durchschnitt über \(lastWeeks.count) Wochen")
                    .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                Text("\(TWFormat.duration(average * 3600)) / Woche").font(.twTask).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            Chart {
                ForEach(lastWeeks) { value in
                    BarMark(x: .value("Woche", value.day.formatted(.dateTime.day().month(.abbreviated))), y: .value("Stunden", value.hours))
                        .foregroundStyle(value.day == weekStart ? Color.twAccentText : Color.twTextSecondary)
                        .cornerRadius(TW.Radius.xs)
                }
                RuleMark(y: .value("Durchschnitt", average))
                    .foregroundStyle(Color.twTextSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Ø \(TWFormat.duration(average * 3600))")
                            .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    }
            }
            .frame(height: TW.Size.chartHeight)
        }
        .reviewCard()
    }

    private var doneList: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Erledigt · \(donePerDay.reduce(0) { $0 + $1.tasks.count })")
            if donePerDay.isEmpty {
                Text("Keine erledigten Aufgaben in dieser Woche.").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            ForEach(donePerDay) { group in
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    Text(TWFormat.shortDay(group.day))
                        .font(.twMeta.weight(.semibold))
                    ForEach(group.tasks) { task in
                        HStack(spacing: TW.Space.xs) {
                            Circle().fill(task.quest?.color.color ?? Color.twTextSecondary)
                                .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                            Text(task.title).font(.twMeta).lineLimit(1)
                        }
                    }
                }
            }
        }
        .reviewCard()
    }

    @ViewBuilder private var deliverables: some View {
        let list = quests.flatMap(\.sortedDeliverables)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: TW.Space.s) {
                SectionHeader(title: "Deliverables")
                ForEach(list) { d in
                    VStack(alignment: .leading, spacing: TW.Space.xxs) {
                        HStack {
                            Text(d.name).font(.twTask).lineLimit(1)
                            Spacer()
                            Text("\(d.doneCount) von \(d.totalCount)")
                                .font(.twMeta).monospacedDigit()
                                .foregroundStyle(Color.twTextSecondary)
                        }
                        ProgressBarTW(value: d.progress, color: d.quest?.color.color ?? .twAccent)
                    }
                }
            }
            .padding(TW.Space.m)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
            .twCardLift(TW.Radius.m)
        }
    }

    /// Reflexion der gezeigten Woche; wird beim ersten Öffnen angelegt.
    private func loadReflection() {
        if let existing = reflections.first(where: { $0.weekStart == weekStart }) {
            reflection = existing
        } else {
            let new = WeekReflection(weekStart: weekStart)
            context.insert(new)
            reflection = new
        }
    }
}

/// Die drei Fragen der Wochenreflexion.
private struct ReflectionForm: View {
    @Bindable var reflection: WeekReflection

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            SectionHeader(title: "Reflexion")
            field("Was hat gut funktioniert?", text: $reflection.wentWell)
            field("Was hat dich aufgehalten?", text: $reflection.heldBack)
            field("Worauf konzentrierst du dich nächste Woche?", text: $reflection.nextFocus)
        }
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .twCardLift(TW.Radius.m)
    }

    private func field(_ question: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(question).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            TextField("Ein, zwei Sätze genügen.", text: text, axis: .vertical)
                .labelsHidden()
                .accessibilityLabel(question)
                .textFieldStyle(.plain)
                .lineLimit(3...8)
                .frame(minHeight: TW.Size.reflectionMinHeight, alignment: .top)
                .padding(TW.Space.s)
                .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
        }
    }
}

/// Kartenkopf, z. B. „Quest-Stunden pro Tag“.
private struct CardTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.twSection)
    }
}

private extension View {
    func reviewCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(TW.Space.m)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
            .twCardLift(TW.Radius.m)
    }
}
