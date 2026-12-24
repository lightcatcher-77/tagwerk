import SwiftUI
import SwiftData

/// Habit-Übersicht (Unterseite des Rückblicks): „Heute“ mit einer Karte je Habit, „Kalender“ mit dem ganzen Jahr.
struct HabitsView: View {
    private enum Page { case today, calendar }

    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var page = Page.today
    @State private var year = Calendar.current.component(.year, from: Day.today)
    @State private var showNew = false

    private var currentYear: Int { Calendar.current.component(.year, from: Day.today) }

    var body: some View {
        let log = HabitLog(doneTasks)
        let shown = habits.filter(app.habitFilter.shows)
        HabitPage(title: page == .today ? "Habits" : String(year), subtitle: subtitle(shown, log)) {
            if page == .calendar { yearSwitcher }
            if sizeClass != .compact {
                Picker("Ansicht", selection: $page) {
                    Text("Heute").tag(Page.today)
                    Text("Kalender").tag(Page.calendar)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            #if os(macOS)
            newButton.buttonStyle(.glass).labelStyle(.iconOnly).buttonBorderShape(.circle)
            #endif
        } content: { _ in
            HabitFilterChips(habits: habits)
            if habits.isEmpty {
                EmptyStateView(symbol: Icon.habit, title: "Noch keine Habits",
                               message: "Lege einen Habit an und hake ihn jeden Tag ab.",
                               actionTitle: "Neuer Habit") { showNew = true }
            } else if page == .today {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: TW.Size.habitCardMin), spacing: TW.Space.s)],
                          spacing: TW.Space.s) {
                    ForEach(shown) { HabitCard(habit: $0, log: log) }
                }
            } else {
                months(shown, log)
            }
        }
        #if os(iOS)
        .toolbar { ToolbarItem(placement: .primaryAction) { newButton } }
        .safeAreaBar(edge: .bottom) {
            if sizeClass == .compact { pageSwitcher }
        }
        #endif
        .sheet(isPresented: $showNew) { HabitEditSheet(habit: nil) }
    }

    private func subtitle(_ shown: [Habit], _ log: HabitLog) -> String? {
        guard page == .today else { return nil }
        let done = shown.filter { log.isDone($0, on: Day.today) }.count
        return "\(TWFormat.dayTitle(Day.today)) · \(done) von \(shown.count) erledigt"
    }

    private var newButton: some View {
        Button("Neuer Habit", systemImage: Icon.add) { showNew = true }
    }

    private var yearSwitcher: some View {
        HStack(spacing: TW.Space.m) {
            Button("Voriges Jahr", systemImage: Icon.back) { year -= 1 }
            Button("Nächstes Jahr", systemImage: "chevron.right") { year += 1 }
                .disabled(year >= currentYear)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, TW.Space.m).padding(.vertical, TW.Space.xs)
        .twGlass()
    }

    private func months(_ shown: [Habit], _ log: HabitLog) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: TW.Space.m, alignment: .top),
                            count: sizeClass == .compact ? 3 : 4)
        return LazyVGrid(columns: columns, spacing: TW.Space.m) {
            ForEach(1...12, id: \.self) { number in
                let month = Calendar.current.date(from: DateComponents(year: year, month: number)) ?? Day.today
                NavigationLink(value: HabitRoute.month(month)) {
                    VStack(alignment: .leading, spacing: TW.Space.xs) {
                        Text(month.formatted(.dateTime.month(.abbreviated))).font(.twPillTitle)
                            .foregroundStyle(Color.twTextPrimary)
                        HabitMiniMonth(month: month, habits: shown, log: log)
                    }
                    .contentShape(Rectangle())
                }
                .twPlainButtonStyle()
                .disabled(month > Day.today)
                .opacity(month > Day.today ? TW.Size.dragHandleOpacity : 1)
                .accessibilityLabel(month.formatted(.dateTime.month(.wide).year()))
            }
        }
    }

    #if os(iOS)
    /// iPhone: ersetzt hier die Tab-Leiste.
    private var pageSwitcher: some View {
        HStack(spacing: 0) {
            pageButton("Heute", systemImage: Icon.select, .today)
            pageButton("Kalender", systemImage: Icon.month, .calendar)
        }
        .padding(TW.Space.xxs)
        .twGlass(interactive: true)
    }

    private func pageButton(_ title: String, systemImage: String, _ target: Page) -> some View {
        Button { page = target } label: {
            VStack(spacing: TW.Space.xxs) {
                Image(systemName: systemImage).font(.twSection)
                Text(title).font(.twCaption)
            }
            .foregroundStyle(page == target ? Color.twAccentText : Color.twTextPrimary)
            .frame(width: TW.Size.habitSwitcherItem, height: TW.Size.quickInputHeight)
            .background(page == target ? Color.twTextPrimary.opacity(TW.Size.pillButtonTint) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .twPlainButtonStyle(in: Capsule())
        .accessibilityAddTraits(page == target ? .isSelected : [])
    }
    #endif
}

/// Alle (gefilterten) Habits eines Monats: Tag antippen trägt nach, darunter die Auswertung.
struct HabitMonthView: View {
    @State var month: Date
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]
    @Environment(AppState.self) private var app

    var body: some View {
        let log = HabitLog(doneTasks)
        let shown = habits.filter(app.habitFilter.shows)
        HabitPage(title: "Alle Habits") {} content: { isWide in
            HabitFilterChips(habits: habits)
            HabitColumns(isWide: isWide) {
                HabitCalendar(habits: shown, log: log, month: $month).habitCard()
            } stats: {
                HabitStatsCards(habits: shown, log: log, month: month)
            }
        }
    }
}

/// Ein Habit: Tage im Kalender antippen, um sie nachzutragen, darunter die Auswertung.
struct HabitDetailView: View {
    let habit: Habit
    @Query(filter: #Predicate<TaskItem> { $0.isDone }) private var doneTasks: [TaskItem]
    @State private var month = HabitStats.monthStart(Day.today)
    @State private var showEdit = false

    var body: some View {
        let log = HabitLog(doneTasks)
        let streak = log.stats(habit).streak
        HabitPage(title: habit.name,
                  subtitle: "\(habit.quest?.name ?? "Ohne Quest") · \(streak) \(streak == 1 ? "Tag" : "Tage") in Folge",
                  symbol: habit.symbol, tint: habit.tint) {
            #if os(macOS)
            editButton.buttonStyle(.glass).labelStyle(.iconOnly).buttonBorderShape(.circle)
            #endif
        } content: { isWide in
            HabitColumns(isWide: isWide) {
                HabitCalendar(habits: [habit], log: log, single: habit, month: $month).habitCard()
            } stats: {
                HabitStatsCards(habits: [habit], log: log, month: month, single: true)
            }
        }
        #if os(iOS)
        .toolbar { ToolbarItem(placement: .primaryAction) { editButton } }
        #endif
        .sheet(isPresented: $showEdit) { HabitEditSheet(habit: habit) }
    }

    private var editButton: some View {
        Button("Habit bearbeiten", systemImage: Icon.edit) { showEdit = true }
    }
}

/// Gerüst der Habit-Unterseiten: Kopf, Inhalt, Hintergrund wie im Rückblick.
private struct HabitPage<Trailing: View, Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var tint = Color.twTextPrimary
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: (_ isWide: Bool) -> Content
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var isWide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.m) {
                HStack(spacing: TW.Space.s) {
                    if let symbol {
                        Image(systemName: symbol).font(.twLargeTitle).foregroundStyle(tint)
                            .accessibilityHidden(true)
                    }
                    PageHeader(title: title, subtitle: subtitle, sidebarSpacing: nil) { trailing }
                }
                content(isWide)
            }
            .padding(.horizontal, sizeClass == .compact ? TW.Space.m : TW.Space.l)
            .padding(.bottom, TW.Space.l)
            #if os(macOS)
            // Platz für die Timer-Pille, die über dem Inhalt liegt.
            .padding(.bottom, TW.Size.addButton + TW.Space.m)
            #endif
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= TW.Size.wideLayoutMinWidth } action: { isWide = $0 }
        .background { PageGlow(placement: .review) }
        .background(Color.twBackground)
        // Die Seite hat kein Textfeld; die Tastatur des Formulars darüber darf sie nicht stauchen.
        .ignoresSafeArea(.keyboard)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Kalender und Auswertung: breit nebeneinander, sonst untereinander.
private struct HabitColumns<Month: View, Stats: View>: View {
    let isWide: Bool
    @ViewBuilder var calendar: Month
    @ViewBuilder var stats: Stats

    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: TW.Space.l))
                            : AnyLayout(VStackLayout(spacing: TW.Space.l))
        layout {
            calendar
            stats
        }
    }
}

/// Quest-Filter: ein Tipp zeigt nur die Habits einer Quest, ein zweiter wieder alle.
private struct HabitFilterChips: View {
    let habits: [Habit]
    @Environment(AppState.self) private var app

    private var quests: [Quest] {
        // Name als zweites Kriterium, sonst tauschen Quests mit gleichem sortIndex bei jedem Neuzeichnen den Platz.
        Set(habits.compactMap(\.quest)).sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }

    var body: some View {
        if !quests.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: TW.Space.xs) {
                    chip("Alle", color: .twAccentText, dot: false, .all)
                    ForEach(quests) { quest in
                        chip(quest.name, color: quest.color.color, .quest(quest.persistentModelID))
                    }
                    if habits.contains(where: { $0.quest == nil }) {
                        chip("Ohne Quest", color: .twTextSecondary, .noQuest)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func chip(_ title: String, color: Color, dot: Bool = true, _ filter: HabitFilter) -> some View {
        let on = app.habitFilter == filter
        return Button {
            withAnimation(TW.Motion.quick) { app.habitFilter = on ? .all : filter }
        } label: {
            HStack(spacing: TW.Space.dot) {
                if dot { Circle().fill(color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot) }
                Text(title).font(.twPillTitle).lineLimit(1).foregroundStyle(Color.twTextPrimary)
            }
            .padding(.horizontal, TW.Space.m)
            .frame(minHeight: TW.Size.tapTarget)
            .background(on ? color.opacity(TW.Size.questTintReduced) : Color.twSurface1, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? color : Color.twHairline) }
            .contentShape(Capsule())
        }
        .twPlainButtonStyle(in: Capsule())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Karte eines Habits: Serie, Name, laufende Woche; der Kreis hakt heute ab, ein Tipp öffnet den Habit.
private struct HabitCard: View {
    let habit: Habit
    let log: HabitLog

    var body: some View {
        let streak = log.stats(habit).streak
        let shape = RoundedRectangle.tw(TW.Radius.headerCard)
        NavigationLink(value: HabitRoute.habit(habit)) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(streak)").font(.twLargeTitle).monospacedDigit()
                Text(streak == 1 ? "Tag" : "Tage").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                HStack(spacing: TW.Space.dot) {
                    // Feste Höhe: Hohe Symbole wie „Laufen“ machen die Karte sonst höher als ihre Nachbarn.
                    Image(systemName: habit.symbol).foregroundStyle(habit.tint).frame(height: TW.Space.m)
                    Text(habit.name).lineLimit(1)
                }
                .font(.twPillTitle)
                .padding(.top, TW.Space.s).padding(.bottom, TW.Space.xs)
                week
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(TW.Space.s)
            .background(habit.tint.opacity(TW.Size.tileTint), in: shape)
            .background(Color.twSurface1, in: shape)
            .contentShape(shape)
        }
        .twPlainButtonStyle(in: shape)
        .twCardLift(TW.Radius.headerCard)
        .accessibilityLabel("\(habit.name), \(streak) \(streak == 1 ? "Tag" : "Tage") in Folge")
        .overlay(alignment: .topTrailing) {
            HabitCheck(habit: habit, isDone: log.isDone(habit, on: Day.today)).padding(TW.Space.xxs)
        }
    }

    private var week: some View {
        HStack(spacing: TW.Space.xxs) {
            ForEach(Day.days(ofWeek: Day.weekStart()), id: \.self) { day in
                let done = log.isDone(habit, on: day)
                let shape = RoundedRectangle.tw(TW.Radius.xs)
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.twCaption).minimumScaleFactor(0.7)
                    .foregroundStyle(done ? habit.onTint : day > Day.today ? Color.twTextSecondary : Color.twTextPrimary)
                    .frame(maxWidth: .infinity, minHeight: TW.Space.m + TW.Space.xxs)
                    .background(done ? habit.tint : day > Day.today ? .clear : habit.tint.opacity(TW.Size.questTintReduced),
                                in: shape)
                    .overlay {
                        if day >= Day.today {
                            shape.strokeBorder(habit.tint.opacity(day == Day.today ? 1 : TW.Size.questTintReduced))
                        }
                    }
            }
        }
    }
}
