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
        let seconds: TimeInterval
        var hours: Double { seconds / 3600 }
        var id: Date { day }
    }
    private struct DoneDay: Identifiable {
        let day: Date
        let tasks: [TaskItem]
        var id: Date { day }
    }
    private struct QuestValue: Identifiable {
        let quest: Quest
        let seconds: TimeInterval
        var id: PersistentIdentifier { quest.persistentModelID }
    }

    private func entries(from day: Date, days: Int) -> [TimeEntry] {
        let start = Day.start(of: day)
        let end = Day.start(of: Day.adding(days, to: day))
        return entries.filter { $0.start >= start && $0.start < end }
    }
    private var weekEntries: [TimeEntry] { entries(from: weekStart, days: 7) }
    private func questTime(of list: [TimeEntry]) -> TimeInterval {
        list.filter { $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }
    private var questSeconds: TimeInterval { questTime(of: weekEntries) }
    private var totalSeconds: TimeInterval { weekEntries.reduce(0) { $0 + $1.duration } }
    private var otherSeconds: TimeInterval { totalSeconds - questSeconds }

    /// Quest-Stunden pro Tag (wie Quest; Sonstiges zählt hier nicht).
    private var perDay: [DayValue] {
        let list = weekEntries
        return Day.days(ofWeek: weekStart).map { day in
            let seconds = questTime(of: list.filter { Day.contains($0.start, in: day) })
            return DayValue(day: day, seconds: seconds)
        }
    }
    private func perQuest(in entries: [TimeEntry]) -> [QuestValue] {
        let questEntries = entries.filter { $0.task?.quest != nil }
        let groups = Dictionary(grouping: questEntries) { $0.task?.quest?.persistentModelID }
        return groups.compactMap { _, list -> QuestValue? in
            guard let quest = list.first?.task?.quest else { return nil }
            return QuestValue(quest: quest, seconds: list.reduce(0) { $0 + $1.duration })
        }
        .sorted { $0.seconds > $1.seconds }
    }
    /// Quest-Stunden der letzten 8 Wochen bis zur gezeigten Woche.
    private var lastWeeks: [DayValue] {
        (0..<8).reversed().map { offset in
            let start = Day.adding(-7 * offset, to: weekStart)
            return DayValue(day: start, seconds: questTime(of: entries(from: start, days: 7)))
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
                PageHeader(title: "Rückblick", subtitle: "Wie viel deiner Woche deine Visionen vorangebracht hat.", sidebarSpacing: nil) {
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

    private var daysSoFar: Int {
        weekStart == Day.weekStart()
            ? (Calendar.current.dateComponents([.day], from: weekStart, to: Day.today).day ?? 0) + 1
            : 7
    }

    private var tiles: some View {
        let questShare = totalSeconds > 0 ? questSeconds / totalSeconds : 0
        // Ziel-Kachel nur, wenn aktive Quests ein Wochenpensum haben.
        let goalTile = Quest.weekPensum(of: quests, weekStart: weekStart).map { pensum in
            StatTile(label: "Visionsstunden", value: "\(TWFormat.duration(pensum.done)) / \(TWFormat.duration(minutes: pensum.goalHours * 60))",
                     detail: "\(TWFormat.percent(pensum.done / TimeInterval(pensum.goalHours * 3600))) des Ziels",
                     valueColor: .twAccentText)
                .reviewDetail("Wochenziel pro Vision") {
                    let end = Day.start(of: Day.adding(7, to: weekStart))
                    ForEach(quests) { quest in
                        if let hours = quest.weeklyHours, hours > 0 {
                            let done = quest.trackedTime(since: Day.start(of: weekStart), until: end)
                            LabeledContent(quest.name, value: "\(TWFormat.duration(done)) / \(TWFormat.duration(minutes: hours * 60))")
                        }
                    }
                }
        }
        let otherTiles = Group {
            StatTile(label: "Tagesdurchschnitt", value: TWFormat.duration(totalSeconds / Double(daysSoFar)))
                .reviewDetail("Erfasste Zeit pro Tag") {
                    let list = weekEntries
                    ForEach(Day.days(ofWeek: weekStart).prefix(daysSoFar), id: \.self) { day in
                        let daily = list.filter { Day.contains($0.start, in: day) }
                        LabeledContent(TWFormat.shortDay(day), value: TWFormat.duration(daily.reduce(0) { $0 + $1.duration }))
                    }
                    Divider()
                    LabeledContent("Gesamt", value: TWFormat.duration(totalSeconds))
                }
            StatTile(label: "Visionsarbeit", value: TWFormat.percent(questShare),
                     detail: "Sonstiges \(TWFormat.percent(totalSeconds > 0 ? 1 - questShare : 0))")
                .reviewDetail("Anteil an der Wochenzeit") {
                    let total = totalSeconds
                    ForEach(perQuest(in: weekEntries)) { value in
                        LabeledContent(value.quest.name, value: share(value.seconds, of: total))
                    }
                    LabeledContent("Sonstiges", value: share(otherSeconds, of: total))
                    Divider()
                    LabeledContent("Gesamt", value: TWFormat.duration(total))
                }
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

    private func weekRange(_ start: Date) -> String {
        "\(TWFormat.dayMonth(start)) – \(TWFormat.dayMonth(Day.adding(6, to: start)))"
    }

    /// Die Tippflächen folgen den Spalten der Zeichenfläche, ohne die Achsen mitzuzählen.
    private func barButtons(_ values: [DayValue], weekly: Bool, proxy: ChartProxy) -> some View {
        GeometryReader { geo in
            if let anchor = proxy.plotFrame {
                let plot = geo[anchor]
                HStack(spacing: 0) {
                    ForEach(values) { value in
                        let title = weekly ? weekRange(value.day) : TWFormat.shortDay(value.day)
                        Color.clear
                            .reviewDetail(title) {
                                let list = entries(from: value.day, days: weekly ? 7 : 1)
                                let times = perQuest(in: list)
                                if times.isEmpty {
                                    Text("Keine Visionszeit erfasst.").foregroundStyle(Color.twTextSecondary)
                                }
                                ForEach(times) { time in
                                    LabeledContent {
                                        Text(TWFormat.duration(time.seconds))
                                    } label: {
                                        HStack(spacing: TW.Space.xs) {
                                            Circle().fill(time.quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                                            Text(time.quest.name)
                                        }
                                    }
                                }
                            }
                            .accessibilityLabel(title)
                            .accessibilityValue(TWFormat.duration(value.seconds))
                    }
                }
                .frame(width: plot.width, height: plot.height)
                .position(x: plot.midX, y: plot.midY)
            }
        }
    }

    @ViewBuilder private func taskTimes(in list: [TimeEntry]) -> some View {
        let groups = Dictionary(grouping: list) { $0.task?.persistentModelID }
        let times = groups.map { id, entries in
            (id: id, title: entries.first?.task?.title ?? "Ohne Aufgabe", seconds: entries.reduce(0) { $0 + $1.duration })
        }.sorted { $0.seconds > $1.seconds }
        if times.isEmpty {
            Text("Keine Zeit erfasst.").foregroundStyle(Color.twTextSecondary)
        }
        ForEach(times, id: \.id) { time in
            LabeledContent(time.title, value: TWFormat.duration(time.seconds))
        }
    }

    private func share(_ seconds: TimeInterval, of total: TimeInterval) -> String {
        "\(TWFormat.duration(seconds)) · \(TWFormat.percent(total > 0 ? seconds / total : 0))"
    }

    private var dayChart: some View {
        let days = perDay
        return VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Visionsstunden pro Tag")
            Chart(days) { value in
                BarMark(x: .value("Tag", value.day, unit: .day), y: .value("Stunden", value.hours))
                    .foregroundStyle(Calendar.current.isDateInToday(value.day) ? Color.twAccentText : Color.twTextSecondary)
                    .cornerRadius(TW.Radius.xs)
                    .annotation(position: .top) {
                        Text(TWFormat.duration(value.seconds))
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
            .chartOverlay { barButtons(days, weekly: false, proxy: $0) }
            .frame(height: TW.Size.chartHeight)
        }
        .reviewCard()
    }

    private var questList: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Stunden nach Vision")
            let times = perQuest(in: weekEntries)
            if times.isEmpty {
                Text("Keine Visionszeit in dieser Woche.").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            let maxSeconds = max(times.first?.seconds ?? 0, 1)
            ForEach(times) { value in
                HStack(spacing: TW.Space.s) {
                    Circle().fill(value.quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                    Text(value.quest.compactName).font(.twMeta).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ProgressBarTW(value: value.seconds / maxSeconds, color: value.quest.color.color)
                        .frame(width: TW.Size.weekBarWidth)
                    Text(TWFormat.duration(value.seconds)).font(.twMeta).monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                }
                .reviewDetail(value.quest.name) {
                    taskTimes(in: weekEntries.filter { $0.task?.quest?.persistentModelID == value.id })
                }
            }
        }
        .reviewCard()
    }

    private var questVersusOther: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Visionsarbeit und Sonstiges")
            shareBar
            let legend = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xxs))
                                                      : AnyLayout(HStackLayout(spacing: TW.Space.m))
            legend {
                Label("Visionsarbeit · \(TWFormat.duration(questSeconds))", systemImage: "circle.fill")
                    .foregroundStyle(Color.twAccentText)
                    .reviewDetail("Aufgaben mit Vision") {
                        taskTimes(in: weekEntries.filter { $0.task?.quest != nil })
                    }
                Label("Sonstiges · \(TWFormat.duration(otherSeconds))", systemImage: "circle.fill")
                    .foregroundStyle(Color.twTextSecondary)
                    .reviewDetail("Aufgaben ohne Vision") {
                        taskTimes(in: weekEntries.filter { $0.task?.quest == nil })
                    }
            }
            .font(.twCaption)
        }
        .reviewCard()
    }

    /// Anteile von Quest-Arbeit und Sonstigem in den Farben der Legende.
    private var shareBar: some View {
        GeometryReader { geo in
            HStack(spacing: TW.Space.xxs) {
                if questSeconds > 0 {
                    Capsule().fill(Color.twAccentText)
                        .frame(width: geo.size.width * questSeconds / totalSeconds)
                        .reviewDetail("Aufgaben mit Vision") {
                            taskTimes(in: weekEntries.filter { $0.task?.quest != nil })
                        }
                }
                if otherSeconds > 0 {
                    Capsule().fill(Color.twTextSecondary)
                        .reviewDetail("Aufgaben ohne Vision") {
                            taskTimes(in: weekEntries.filter { $0.task?.quest == nil })
                        }
                }
            }
        }
        .frame(height: TW.Size.progressBar)
        .accessibilityHidden(true)
    }

    private var weeksChart: some View {
        let weeks = lastWeeks
        let average = weeks.map(\.hours).reduce(0, +) / Double(weeks.count)
        return VStack(alignment: .leading, spacing: TW.Space.s) {
            CardTitle("Visionsstunden der letzten Wochen")
            VStack(alignment: .trailing, spacing: 0) {
                Text("Durchschnitt über \(weeks.count) Wochen")
                    .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                Text("\(TWFormat.duration(average * 3600)) / Woche").font(.twTask).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .reviewDetail("Visionszeit pro Woche") {
                ForEach(weeks) { week in
                    LabeledContent(weekRange(week.day), value: TWFormat.duration(week.seconds))
                }
            }
            Chart {
                ForEach(weeks) { value in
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
            .chartOverlay { barButtons(weeks, weekly: true, proxy: $0) }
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
                SectionHeader(title: "Missionen")
                ForEach(list) { d in
                    HStack(spacing: TW.Space.s) {
                        DeliverableCheck(deliverable: d)
                        VStack(alignment: .leading, spacing: TW.Space.xxs) {
                            HStack {
                                Text(d.name).font(.twTask).lineLimit(1)
                                    .foregroundStyle(d.completedAt == nil ? Color.twTextPrimary : Color.twTextSecondary)
                                    .strikethrough(d.completedAt != nil, color: .twTextSecondary)
                                Spacer()
                                Text("\(d.doneCount) von \(d.totalCount)")
                                    .font(.twMeta).monospacedDigit()
                                    .foregroundStyle(Color.twTextSecondary)
                            }
                            ProgressBarTW(value: d.progress, color: d.quest?.color.color ?? .twAccent)
                        }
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
    #if os(iOS)
    @FocusState private var focusedQuestion: String?
    #endif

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
        #if os(iOS)
        .toolbar {
            if focusedQuestion != nil {
                KeyboardDoneToolbar { focusedQuestion = nil }
            }
        }
        #endif
    }

    private func field(_ question: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(question).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            TextField("Ein, zwei Sätze genügen.", text: text, axis: .vertical)
                #if os(iOS)
                .focused($focusedQuestion, equals: question)
                #endif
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

private struct ReviewDetail<Details: View>: ViewModifier {
    let title: String
    @ViewBuilder let details: () -> Details
    @State private var presented = false

    func body(content: Content) -> some View {
        Button { presented = true } label: {
            content.contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .accessibilityHint("Details anzeigen")
        .popover(isPresented: $presented) {
            let rows = VStack(alignment: .leading, spacing: TW.Space.xs) {
                Text(title).font(.twTask.weight(.semibold))
                details()
            }
            .font(.twMeta).monospacedDigit()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(TW.Space.m)
            ViewThatFits(in: .vertical) {
                rows.fixedSize(horizontal: false, vertical: true)
                ScrollView { rows }
            }
            .frame(width: TW.Size.questGridMin)
            .frame(maxHeight: TW.Size.questGridMin)
            .presentationCompactAdaptation(.popover)
        }
    }
}

private extension View {
    func reviewDetail<Details: View>(_ title: String, @ViewBuilder details: @escaping () -> Details) -> some View {
        modifier(ReviewDetail(title: title, details: details))
    }

    func reviewCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(TW.Space.m)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
            .twCardLift(TW.Radius.m)
    }
}
