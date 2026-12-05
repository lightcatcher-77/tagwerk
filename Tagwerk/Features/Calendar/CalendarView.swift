import SwiftUI
import SwiftData

/// Kalender wie bei Quest: Raster über sieben Tage (anfangs gestern bis +5) mit Stundenachse und
/// erfassten Zeitblöcken, Tagessummen im Kopf, Quest-Zeit dieser Woche gegen das Ziel und „Arbeit erfassen“.
/// Mac: ‹ › blättert um sieben Tage. iPhone: wischbare Tagesleiste zum Antippen eines Tages,
/// darunter die Zeitleiste dieses einen Tages. Dort öffnen sich auch Logbuch und Rückblick
/// (am Mac ist der Rückblick ein eigener Tab). Die Monatsansicht zeigt die erfasste Zeit je Tag.
struct CalendarView: View {
    @Query private var entries: [TimeEntry]
    @Query private var timeboxes: [Timebox]
    @Query(filter: #Predicate<TaskItem> { $0.day != nil }, sort: \TaskItem.sortIndex) private var plannedTasks: [TaskItem]
    @State private var showPlanned = false
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Termine der Gerätekalender (nur lesend).
    private let deviceCalendars = DeviceCalendarStore.shared
    /// Aufgaben (erfasste Zeit) oder Quests (Timeboxen): bestimmt, was sich bearbeiten und neu anlegen lässt.
    @AppStorage(SettingKey.calendarMode) private var mode = CalendarMode.tasks
    @State private var selectedDay = Day.today
    /// Angezeigte sieben Tage: 0 = ab gestern, ±1 = sieben Tage später bzw. früher.
    @State private var page: Int? = 0
    @State private var showMonth = false
    @State private var showManual = false
    @State private var showLogbook = false
    @State private var showReview = false

    private var isCompact: Bool { sizeClass == .compact }

    /// Wischbereich der iPhone-Tagesleiste: rund fünf Jahre in beide Richtungen.
    private static let pages = -260...260

    private func days(ofPage page: Int) -> [Date] { (0..<7).map { Day.adding(page * 7 - 1 + $0) } }
    private var days: [Date] { days(ofPage: page ?? 0) }

    private func page(of day: Date) -> Int {
        let offset = Calendar.current.dateComponents([.day], from: Day.adding(-1), to: day).day ?? 0
        return Int((Double(offset) / 7).rounded(.down))
    }

    /// Springt zu einem Tag (aus der Monatsansicht oder „Heute“).
    private func jump(to day: Date) {
        selectedDay = day
        page = page(of: day)
        showMonth = false
    }

    private func entries(on day: Date) -> [TimeEntry] {
        let end = Day.adding(1, to: day)
        return entries.filter { $0.start >= day && $0.start < end }
    }
    private func timeboxes(on day: Date) -> [Timebox] {
        let end = Day.adding(1, to: day)
        return timeboxes.filter { $0.start >= day && $0.start < end }
    }
    private func total(_ list: [TimeEntry]) -> TimeInterval { list.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) } }

    private var weekQuestTime: TimeInterval {
        let start = Day.weekStart()
        return total(entries.filter { $0.start >= start && $0.task?.quest != nil })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isCompact {
                compactHeader
            } else {
                PageHeader(title: "Kalender") {
                    if !showMonth { pageSwitcher }
                    modePicker.fixedSize()
                    DeviceCalendarMenu(store: deviceCalendars)
                    viewPicker
                    Button(mode == .quests ? "Quest planen" : "Arbeit erfassen", systemImage: Icon.add) { showManual = true }
                        .buttonStyle(.glass)
                    weekTotal
                    #if os(iOS)
                    pageLinks
                    #endif
                }
                if !showMonth { dayHeaders; allDayRow }
            }
            if showMonth {
                MonthView(entries: entries, selectedDay: selectedDay, onSelect: jump(to:))
                    .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
                    .padding(.bottom, TW.Space.m)
            } else {
                if mode == .tasks { plannedPanel }
                timeline
            }
        }
        .padding(.horizontal, isCompact ? TW.Space.m : TW.Space.l)
        .background(Color.twBackground)
        .navigationTitle("Kalender")
        .sheet(isPresented: $showManual) { manualSheet }
        #if os(iOS)
        .navigationDestination(isPresented: $showLogbook) {
            LogbookView().navigationBarTitleDisplayMode(.inline)
                .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        }
        .navigationDestination(isPresented: $showReview) {
            ReviewView().navigationBarTitleDisplayMode(.inline)
                .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        }
        #endif
    }

    /// Aufgaben, die für den gewählten Tag geplant sind; ausklappbar, per Ziehen auf die Zeitleiste eintragbar.
    @ViewBuilder private var plannedPanel: some View {
        let tasks = plannedTasks.filter { $0.day.map { Calendar.current.isDate($0, inSameDayAs: selectedDay) } == true }
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: TW.Space.xs) {
                Button { withAnimation { showPlanned.toggle() } } label: {
                    HStack(spacing: TW.Space.xs) {
                        Image(systemName: showPlanned ? "chevron.down" : "chevron.right")
                        Text("Geplant am \(TWFormat.dayTitle(selectedDay)) · \(tasks.count)")
                        Spacer(minLength: 0)
                    }
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showPlanned {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: TW.Space.xs) {
                            ForEach(tasks) { task in
                                HStack(spacing: TW.Space.xs) {
                                    Circle().fill(task.quest?.color.color ?? Color.twTextSecondary).frame(width: 8, height: 8)
                                    Text(task.title).font(.twMeta).lineLimit(1)
                                        .strikethrough(task.isDone)
                                }
                                .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xs)
                                .background(Color.twSurface2, in: Capsule())
                                .opacity(task.isDone ? 0.6 : 1)
                                .draggable(task.uid.uuidString)
                            }
                        }
                    }
                    Text("Auf die Uhrzeit ziehen, um die Zeit einzutragen.")
                        .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                }
            }
            .padding(.bottom, TW.Space.s)
        }
    }

    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    HourLabels()
                    ForEach(isCompact ? [selectedDay] : days, id: \.self) { day in
                        DayTimeline(day: day, entries: entries(on: day), timeboxes: timeboxes(on: day),
                                    mode: mode, deviceEvents: deviceCalendars.events(on: day), onMoveToDay: jump(to:))
                            .frame(minWidth: TW.Size.calendarDayMinWidth, maxWidth: .infinity)
                            .background(Calendar.current.isDateInToday(day)
                                        ? Color.twAccent.opacity(TW.Size.accentTint / 2) : Color.clear)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(Color.twHairline).frame(width: 1)
                            }
                    }
                }
                .padding(.vertical, TW.Space.xs)
            }
            .onAppear { scrollToStart(proxy) }
            .onChange(of: selectedDay) { scrollToStart(proxy) }
            .onChange(of: page) { scrollToStart(proxy) }
        }
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .padding(.bottom, TW.Space.m)
    }

    /// Plus-Knopf: Im Quest-Modus eine Stunde Timebox ab der nächsten Viertelstunde, sonst die letzten 15 Minuten.
    @ViewBuilder private var manualSheet: some View {
        if mode == .quests {
            let quarter: TimeInterval = 15 * 60
            let start = Date(timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate / quarter).rounded(.up) * quarter)
            ManualEntrySheet(start: start, end: start.addingTimeInterval(3600), kind: .quest)
        } else {
            ManualEntrySheet()
        }
    }

    /// Schalter Aufgaben | Quests.
    private var modePicker: some View {
        Picker("Ebene", selection: $mode) {
            Text("Aufgaben").tag(CalendarMode.tasks)
            Text("Quests").tag(CalendarMode.quests)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    /// Wechsel zwischen Tages- bzw. Wochenraster und Monatsansicht.
    private var viewPicker: some View {
        Picker("Ansicht", selection: $showMonth) {
            Text("Woche").tag(false)
            Text("Monat").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    /// Mac: ‹ Heute › blättert um sieben Tage.
    private var pageSwitcher: some View {
        HStack(spacing: TW.Space.xs) {
            Button { page = (page ?? 0) - 1 } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Vorige sieben Tage")
            Button("Heute") { jump(to: Day.today) }
                .disabled(page == 0)
            Button { page = (page ?? 0) + 1 } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Nächste sieben Tage")
        }
        .buttonStyle(.borderless)
    }

    #if os(iOS)
    /// Logbuch und Rückblick (iPhone/iPad), am Mac stattdessen eigener Tab bzw. nicht vorhanden.
    @ViewBuilder private var pageLinks: some View {
        HeaderIconButton(title: "Logbuch", systemImage: Icon.logbook) { showLogbook = true }
        HeaderIconButton(title: "Rückblick", systemImage: Icon.review) { showReview = true }
    }
    #endif

    /// iPhone: Kopf mit Knöpfen, Quest-Zeit der Woche gegen das Ziel und eine antippbare Tagesleiste.
    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Kalender") {
                #if os(iOS)
                pageLinks
                #endif
                HeaderIconButton(title: showMonth ? "Tagesansicht" : "Monatsansicht",
                                 systemImage: showMonth ? Icon.calendar : Icon.month) { showMonth.toggle() }
                HeaderIconButton(title: mode == .quests ? "Quest planen" : "Arbeit erfassen",
                                 systemImage: Icon.add) { showManual = true }
            }
            modePicker.padding(.bottom, TW.Space.s)
            HStack(alignment: .bottom) {
                if !showMonth && selectedDay != Day.today {
                    Button("Heute") { jump(to: Day.today) }
                        .buttonStyle(.glass)
                }
                Spacer(minLength: TW.Space.s)
                DeviceCalendarMenu(store: deviceCalendars)
                weekTotal
            }
            .padding(.bottom, TW.Space.s)
            if !showMonth { weekStrip }
            if !showMonth { allDayRow.padding(.top, TW.Space.s) }
        }
        .padding(.bottom, TW.Space.s)
    }

    /// Sieben Tage je Seite, seitenweise wischbar in Vergangenheit und Zukunft; Tippen wählt den Tag.
    /// Beim Wischen wandert die Auswahl auf denselben Wochentag der neuen Seite.
    private var weekStrip: some View {
        // Eine unsichtbare Kachel gibt der Leiste ihre Höhe (auch bei großer Schrift); das Wischen liegt darüber.
        // Feste Zahlen schnitten die Kacheln ab, fixedSize ließ eine Lücke über dem Raster.
        dayButton(selectedDay).hidden().overlay { weekPager }
    }

    /// Seitenweises Wischen über ein TabView statt ScrollView + LazyHStack: Dort rutschten die Kacheln um ihre
    /// halbe Höhe nach oben aus dem Ausschnitt (Wochentag und Zahl abgeschnitten).
    @ViewBuilder private var weekPager: some View {
        #if os(iOS)
        TabView(selection: Binding(get: { page ?? 0 }, set: { page = $0 })) {
            ForEach(Self.pages, id: \.self) { page in
                HStack(spacing: TW.Space.xs) {
                    ForEach(days(ofPage: page), id: \.self) { dayButton($0) }
                }
                .tag(page)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .onChange(of: page) { old, new in
            guard let old, let new, !days(ofPage: new).contains(selectedDay) else { return }
            selectedDay = Day.adding((new - old) * 7, to: selectedDay)
        }
        #endif
    }

    private func dayButton(_ day: Date) -> some View {
        let isSelected = day == selectedDay
        let isToday = Calendar.current.isDateInToday(day)
        return Button { selectedDay = day } label: {
            VStack(spacing: TW.Space.xxs) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.twCaption)
                    .foregroundStyle(isSelected ? Color.twOnAccent : Color.twTextSecondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.twMeta.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(isSelected ? Color.twOnAccent : (isToday ? Color.twAccent : Color.twTextPrimary))
                Text(TWFormat.duration(total(entries(on: day))))
                    .font(.twCaption).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(isSelected ? Color.twOnAccent : Color.twTextSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TW.Space.s)
            .background(isSelected ? Color.twAccent : Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.s))
            .contentShape(RoundedRectangle.tw(TW.Radius.s))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue(TWFormat.duration(total(entries(on: day))))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// „2 h 36 Quest-Zeit“; mit Wochenpensum „2 h 36 / 20 h Quest-Zeit“ und Balken.
    private var weekTotal: some View {
        let pensum = Quest.weekPensum(of: quests, weekStart: Day.weekStart())
        return VStack(alignment: .trailing, spacing: TW.Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xxs) {
                Text(TWFormat.duration(weekQuestTime)).font(.twSection).monospacedDigit()
                Text(pensum.map { "/ \($0.goalHours) h Quest-Zeit" } ?? "Quest-Zeit")
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            if let pensum {
                ProgressBarTW(value: pensum.done / TimeInterval(pensum.goalHours * 3600), color: .twAccent)
                    .frame(width: TW.Size.weekBarWidth)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Ganztägige Gerätetermine über dem Raster; nur sichtbar, wenn es welche gibt.
    @ViewBuilder private var allDayRow: some View {
        let shown = isCompact ? [selectedDay] : days
        if shown.contains(where: { deviceCalendars.events(on: $0).contains(where: \.isAllDay) }) {
            AllDayRow(days: shown, events: { deviceCalendars.events(on: $0) })
        }
    }

    private var dayHeaders: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: TW.Size.hourLabelWidth, height: 1)
            ForEach(days, id: \.self) { day in
                let isToday = Calendar.current.isDateInToday(day)
                VStack(spacing: 2) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                        .font(.twMeta.weight(.semibold))
                        .foregroundStyle(isToday ? Color.twAccent : Color.twTextPrimary)
                    Text(TWFormat.duration(total(entries(on: day))))
                        .font(.twCaption).monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                }
                .frame(minWidth: TW.Size.calendarDayMinWidth, maxWidth: .infinity)
                .padding(.vertical, TW.Space.xs)
            }
        }
    }

    /// Heute: kurz vor die aktuelle Uhrzeit. Andere Tage: zum ersten Eintrag, sonst 8 Uhr.
    private func scrollToStart(_ proxy: ScrollViewProxy) {
        let shown = isCompact ? [selectedDay] : days
        let hour: Int
        if shown.contains(Day.today) {
            hour = Calendar.current.component(.hour, from: .now) - 3
        } else if let first = shown.flatMap(entries(on:)).map(\.start).min() {
            hour = Calendar.current.component(.hour, from: first) - 1
        } else {
            hour = 8
        }
        proxy.scrollTo(max(0, hour), anchor: .top)
    }
}
