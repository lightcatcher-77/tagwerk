import SwiftUI
import SwiftData
import Charts

/// Rückblick (6.6) wie in Quest: Stunden gegen das Wochenziel, Tage, Stunden je Quest.
/// Dazu die drei Reflexionsfragen, die in Quest fehlen.
struct ReviewView: View {
    @Query private var entries: [TimeEntry]
    @Query private var reflections: [WeekReflection]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @AppStorage(SettingKey.weekGoalHours) private var weekGoal = SettingDefault.weekGoalHours
    @State private var weekStart = Day.weekStart()
    @State private var reflection: WeekReflection?

    private struct DayValue: Identifiable {
        let day: Date
        let hours: Double
        var id: Date { day }
    }
    private struct QuestValue: Identifiable {
        let name: String
        let color: Color
        let hours: Double
        var id: String { name }
    }

    private var weekEntries: [TimeEntry] {
        let end = Day.adding(7, to: weekStart)
        return entries.filter { $0.start >= weekStart && $0.start < end }
    }
    private var questSeconds: TimeInterval {
        weekEntries.filter { $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }
    private var totalSeconds: TimeInterval { weekEntries.reduce(0) { $0 + $1.duration } }

    private var perDay: [DayValue] {
        Day.days(ofWeek: weekStart).map { day in
            let end = Day.adding(1, to: day)
            let seconds = weekEntries.filter { $0.start >= day && $0.start < end }.reduce(0) { $0 + $1.duration }
            return DayValue(day: day, hours: seconds / 3600)
        }
    }
    private var perQuest: [QuestValue] {
        let groups = Dictionary(grouping: weekEntries) { $0.task?.quest?.persistentModelID }
        return groups.compactMap { _, list -> QuestValue? in
            let seconds = list.reduce(0) { $0 + $1.duration }
            guard let quest = list.first?.task?.quest else {
                return QuestValue(name: "Sonstiges", color: .twTextSecondary, hours: seconds / 3600)
            }
            return QuestValue(name: quest.name, color: quest.color.color, hours: seconds / 3600)
        }
        .sorted { $0.hours > $1.hours }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.l) {
                tiles
                if totalSeconds == 0 {
                    EmptyStateView(symbol: Icon.review, title: "Keine Zeit in dieser Woche",
                                   message: "Starte einen Timer oder trage Zeit im Logbuch nach.")
                } else {
                    dayChart
                    questChart
                }
                deliverables
                if let reflection {
                    ReflectionForm(reflection: reflection)
                }
                Button("Woche planen", systemImage: Icon.week) { app.section = .plan }
                    .buttonStyle(.glassProminent)
                    .frame(maxWidth: .infinity)
            }
            .padding(TW.Space.m)
            .frame(maxWidth: TW.Size.listMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Color.twBackground)
        .navigationTitle("Rückblick")
        .task(id: weekStart) { loadReflection() }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Vorige Woche", systemImage: "chevron.left") { weekStart = Day.adding(-7, to: weekStart) }
                Button("KW \(Day.weekNumber(weekStart))") { weekStart = Day.weekStart() }
                Button("Nächste Woche", systemImage: "chevron.right") { weekStart = Day.adding(7, to: weekStart) }
            }
        }
    }

    private var tiles: some View {
        let goal = TimeInterval(weekGoal * 3600)
        let questShare = totalSeconds > 0 ? questSeconds / totalSeconds : 0
        return HStack(spacing: TW.Space.s) {
            StatTile(label: "Quest-Zeit", value: TWFormat.duration(questSeconds),
                     detail: "\(TWFormat.percent(questSeconds / goal)) von \(weekGoal) h")
            StatTile(label: "Pro Tag", value: TWFormat.duration(totalSeconds / 7), detail: "im Schnitt")
            StatTile(label: "Quest-Anteil", value: TWFormat.percent(questShare),
                     detail: "Sonstiges \(TWFormat.percent(totalSeconds > 0 ? 1 - questShare : 0))")
        }
    }

    private var dayChart: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            SectionHeader(title: "Tage")
            Chart(perDay) { value in
                BarMark(x: .value("Tag", value.day, unit: .day), y: .value("Stunden", value.hours))
                    .foregroundStyle(Color.twAccent)
                    .cornerRadius(TW.Radius.xs)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            }
            .frame(height: TW.Size.chartHeight)
        }
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
    }

    private var questChart: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            SectionHeader(title: "Quests")
            Chart(perQuest) { value in
                BarMark(x: .value("Stunden", value.hours), y: .value("Quest", value.name))
                    .foregroundStyle(value.color)
                    .cornerRadius(TW.Radius.xs)
                    .annotation(position: .trailing) {
                        Text(TWFormat.duration(value.hours * 3600))
                            .font(.twCaption).monospacedDigit()
                            .foregroundStyle(Color.twTextSecondary)
                    }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(perQuest.count) * TW.Size.tapTarget)
        }
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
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
    }

    private func field(_ question: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            Text(question).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            TextField(question, text: text, axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .lineLimit(3...8)
                .frame(minHeight: TW.Size.reflectionMinHeight, alignment: .top)
                .padding(TW.Space.s)
                .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.s))
        }
    }
}
