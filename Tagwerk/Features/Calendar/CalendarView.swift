import SwiftUI
import SwiftData

/// Kalender wie bei Quest: Raster über sieben Tage (anfangs ab gestern, unbegrenzt blätterbar) mit Stundenachse und
/// erfassten Zeitblöcken, Tagessummen im Kopf, Quest-Zeit dieser Woche gegen das Ziel und „Arbeit erfassen“.
/// Mac: ‹ › blättert um sieben Tage. iPhone: Toolbar, Ebenen-Schalter, wischbare Tagesleiste zum Antippen eines Tages,
/// Kopfkarte des Tages (erfasst, Ganztägig, Geplant, Wochensumme), darunter die Zeitleiste dieses einen Tages.
/// Logbuch und Rückblick öffnen sich dort über das Menü „…“ (am Mac ist der Rückblick ein eigener Tab).
/// Die Monatsansicht zeigt die erfasste Zeit je Tag.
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
    @ScaledMetric private var dayCircle: CGFloat = 36
    @Environment(\.dynamicTypeSize) private var typeSize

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
                regularHeader
                if !showMonth { dayHeaders; allDayRow }
            }
            if showMonth {
                MonthView(entries: entries, selectedDay: selectedDay, onSelect: jump(to:))
                    .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
                    .padding(.bottom, isCompact ? TW.Space.s : TW.Space.m)
                if isCompact { weekCard.padding(.bottom, TW.Space.m) }
            } else {
                if mode == .tasks && !isCompact { plannedPanel }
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

    /// Mac/iPad: Titel mit ‹ Heute ›, Ebenen-Schalter, Gerätekalender und Wochensumme links, Woche|Monat und
    /// „Arbeit erfassen“ rechts. Wird es zu eng, laufen die Elemente in einer waagerechten Zeile unter dem Titel.
    private var regularHeader: some View {
        let title = Text("Kalender").font(.twLargeTitle).lineLimit(1).fixedSize()
        let left = HStack(spacing: TW.Space.m) {
            if !showMonth { pageSwitcher }
            modePicker.fixedSize()
            DeviceCalendarMenu(store: deviceCalendars)
            weekTotal
        }
        let right = HStack(spacing: TW.Space.m) {
            viewPicker
            Button(mode == .quests ? "Quest planen" : "Arbeit erfassen", systemImage: Icon.add) { showManual = true }
                .buttonStyle(.glass)
                .lineLimit(1).fixedSize()
            #if os(iOS)
            pageLinks
            #endif
        }
        #if os(iOS)
        // iPad: immer zwei feste Zeilen (Titel + rechte Knöpfe, darunter links). Kein ViewThatFits/ScrollView, damit die Kopfhöhe
        // deterministisch bleibt und die Zeitleiste den Rest bekommt.
        return VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack(alignment: .center, spacing: TW.Space.m) { title; Spacer(minLength: TW.Space.s); right }
            left
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, TW.Space.l)
        .padding(.bottom, TW.Space.m)
        #else
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: TW.Space.m) { title; left; Spacer(minLength: TW.Space.s); right }
            VStack(alignment: .leading, spacing: TW.Space.s) {
                title
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: TW.Space.m) { left; right } }
                    // Sonst teilt sich die waagerechte ScrollView den Platz mit der Zeitleiste und bläht sich auf (Lücke unter der Toolbar).
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, TW.Space.l)
        .padding(.bottom, TW.Space.m)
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
            }
            // Die Kapseln klappen nach oben über die Tageszeile auf und schieben die Zeitleiste nicht nach unten.
            .overlay(alignment: .topLeading) {
                if showPlanned {
                    VStack(alignment: .leading, spacing: TW.Space.xs) { plannedCapsules(tasks) }
                        .padding(TW.Space.s)
                        .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.m))
                        .alignmentGuide(.top) { $0[.bottom] }
                }
            }
            .padding(.bottom, TW.Space.xs)
            .zIndex(1)
        }
    }

    private var plannedForSelectedDay: [TaskItem] {
        plannedTasks.filter { $0.day.map { Calendar.current.isDate($0, inSameDayAs: selectedDay) } == true }
    }

    /// Kapseln der geplanten Aufgaben (ziehbar auf die Uhrzeit) mit Hinweis.
    @ViewBuilder private func plannedCapsules(_ tasks: [TaskItem]) -> some View {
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

    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    HourLabels(hidesNearNow: isCompact && selectedDay == Day.today)
                    ForEach(isCompact ? [selectedDay] : days, id: \.self) { day in
                        DayTimeline(day: day, entries: entries(on: day), timeboxes: timeboxes(on: day),
                                    mode: mode, deviceEvents: deviceCalendars.events(on: day), onMoveToDay: jump(to:),
                                    nowLabelInGutter: isCompact)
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
        // iPhone: Zeitachse direkt auf dem Hintergrund, unten weich ausgeblendet (Tab-Leiste und Plus liegen darüber).
        // Mac/iPad: gerahmte Karte um die Spalten.
        .background(isCompact ? Color.clear : Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .mask {
            VStack(spacing: 0) {
                Color.black
                if isCompact {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 40)
                }
            }
        }
        .padding(.bottom, isCompact ? 0 : TW.Space.m)
        .frame(maxHeight: .infinity)
        .layoutPriority(1)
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
                .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xxs)
                .background(Color.twSurface2, in: Capsule())
            Button { page = (page ?? 0) + 1 } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Nächste sieben Tage")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xxs)
        .twGlass()
    }

    #if os(iOS)
    /// Logbuch und Rückblick (iPhone/iPad), am Mac stattdessen eigener Tab bzw. nicht vorhanden.
    @ViewBuilder private var pageLinks: some View {
        HeaderIconButton(title: "Logbuch", systemImage: Icon.logbook) { showLogbook = true }
        HeaderIconButton(title: "Rückblick", systemImage: Icon.review) { showReview = true }
    }
    #endif

    /// iPhone: Toolbar, Ebenen-Schalter, Monatszeile, Wochenleiste und Kopfkarte des Tages.
    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            toolbar.padding(.top, TW.Space.s)
            Text("Kalender").font(.twLargeTitle).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, TW.Space.xs).padding(.bottom, TW.Space.s)
            modePicker.padding(.bottom, TW.Space.xs)
            if !showMonth {
                monthRow.padding(.top, TW.Space.s)
                weekStrip
                dayHeaderCard
            }
        }
        .padding(.bottom, TW.Space.s)
    }

    /// „Zeit erfassen“ bzw. „Quest planen“ (nicht getöntes Glas, damit es nicht mit dem schwebenden Plus verwechselt wird),
    /// daneben Monat/Tag-Umschalter und Menü mit Logbuch und Rückblick.
    private var toolbar: some View {
        HStack(spacing: TW.Space.xs) {
            Spacer(minLength: 0)
            Button { showManual = true } label: {
                // Bei sehr großer Schrift nur das Symbol.
                if typeSize >= .accessibility1 {
                    Image(systemName: Icon.add).frame(minWidth: TW.Size.tapTarget, minHeight: TW.Size.tapTarget)
                } else {
                    Label(mode == .quests ? "Quest planen" : "Zeit erfassen", systemImage: Icon.add)
                        .font(.twTask.weight(.semibold)).lineLimit(1)
                        .padding(.horizontal, TW.Space.m).frame(minHeight: TW.Size.tapTarget)
                }
            }
            .buttonStyle(.glass)
            .accessibilityLabel(mode == .quests ? "Quest planen" : "Zeit erfassen")
            HStack(spacing: 0) {
                Button { withAnimation(TW.Motion.standard) { showMonth.toggle() } } label: {
                    Image(systemName: showMonth ? Icon.calendar : Icon.month)
                        .frame(width: 64, height: TW.Size.tapTarget)
                }
                .accessibilityLabel(showMonth ? "Tagesansicht" : "Monatsansicht")
                Menu {
                    Button("Logbuch", systemImage: Icon.logbook) { showLogbook = true }
                    Button("Rückblick", systemImage: Icon.review) { showReview = true }
                } label: {
                    Image(systemName: Icon.more).frame(width: 64, height: TW.Size.tapTarget)
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("Mehr")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.twTextPrimary)
            .twGlass(interactive: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// Monat und Kalenderwoche links, „Heute“ (nur wenn der Tag ≠ heute, nicht im Monat) und Gerätekalender rechts.
    private var monthRow: some View {
        HStack(spacing: TW.Space.xs) {
            if !showMonth {
                Text(selectedDay.formatted(.dateTime.month(.wide).year())).font(.twMeta)
                Text("KW \(Calendar.current.component(.weekOfYear, from: selectedDay))")
                    .font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
            Spacer(minLength: TW.Space.s)
            if !showMonth && selectedDay != Day.today {
                Button { jump(to: Day.today) } label: {
                    Text("Heute").font(.twMeta.weight(.semibold)).foregroundStyle(Color.twAccent)
                        .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xs)
                        .background(Color.twAccent.opacity(TW.Size.toastActionTint), in: Capsule())
                        .frame(minHeight: TW.Size.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if !showMonth { weekSumLabel }
            DeviceCalendarMenu(store: deviceCalendars)
        }
        .padding(.bottom, TW.Space.xs)
    }

    /// Kopfkarte (schlank): Datum samt Meta, „Geplant · n“ als Knopf rechts (nur Aufgaben-Ebene), Ganztägig.
    /// Die Geplant-Liste klappt als Tray nach oben über die Wochenleiste auf, die Zeitleiste behält ihren Platz.
    /// Die Wochensumme steht schmal in der Monatszeile.
    private var dayHeaderCard: some View {
        let tasks = plannedForSelectedDay
        let tracked = total(entries(on: selectedDay))
        let allDay = deviceCalendars.events(on: selectedDay).filter(\.isAllDay)
        let meta = mode == .tasks
            ? "\(TWFormat.hmm(tracked)) erfasst"
            : "\(TWFormat.hmm(tracked)) erfasst · \(timeboxes(on: selectedDay).count) \(timeboxes(on: selectedDay).count == 1 ? "Timebox" : "Timeboxen")"
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: TW.Space.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(TWFormat.dayTitle(selectedDay)).font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(1)
                    Text(meta).font(.twMeta).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if mode == .tasks && !tasks.isEmpty {
                    Button { withAnimation(TW.Motion.standard) { showPlanned.toggle() } } label: {
                        HStack(spacing: TW.Space.xxs) {
                            Text("Geplant · \(tasks.count)").font(.twMeta.weight(.semibold))
                            Image(systemName: "chevron.up").font(.footnote)
                                .rotationEffect(.degrees(showPlanned ? 180 : 0))
                        }
                        .foregroundStyle(Color.twTextSecondary)
                        .padding(.horizontal, TW.Space.s)
                        .frame(minHeight: TW.Size.tapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if !allDay.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TW.Space.xs) { ForEach(allDay) { DeviceEventLabel(event: $0) } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, TW.Space.xs).padding(.horizontal, TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.headerCard))
        .padding(.top, TW.Space.xs)
        .overlay(alignment: .topLeading) {
            if showPlanned && mode == .tasks && !tasks.isEmpty {
                VStack(alignment: .leading, spacing: TW.Space.xs) { plannedCapsules(tasks) }
                    .padding(TW.Space.s)
                    .background(Color.twSurface2, in: RoundedRectangle.tw(TW.Radius.headerCard))
                    .alignmentGuide(.top) { $0[.bottom] }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .zIndex(1)
    }

    /// Wochensumme über die ganze Breite: „Woche 02:36 / 20 h Quest-Zeit“ mit Balken (ohne Ziel nur der Text).
    private var weekRow: some View {
        let pensum = Quest.weekPensum(of: quests, weekStart: Day.weekStart())
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("Woche")
                Text(TWFormat.hm(weekQuestTime)).bold().monospacedDigit()
                Text(pensum.map { "/ \($0.goalHours) h Quest-Zeit" } ?? "Quest-Zeit")
            }
            .font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1).minimumScaleFactor(0.8)
            if let pensum {
                ProgressBarTW(value: pensum.done / TimeInterval(pensum.goalHours * 3600), color: .twAccent, height: 5)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// iPhone: Wochensumme als kurze Zeile „Woche 2:36 / 20 h“.
    private var weekSumLabel: some View {
        let pensum = Quest.weekPensum(of: quests, weekStart: Day.weekStart())
        return Text("Woche \(TWFormat.hm(weekQuestTime))" + (pensum.map { " / \($0.goalHours) h" } ?? ""))
            .font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary).lineLimit(1)
    }

    /// Im Monat: nur die Wochensumme als schmale Karte.
    private var weekCard: some View {
        weekRow
            .padding(.vertical, 11).padding(.horizontal, TW.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.headerCard))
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
            ForEach(Self.pages, id: \.self) { index in
                // Nur die Nachbarseiten bauen Kacheln: 521 Seiten mit je sieben Abfragen lasteten die App beim Antippen aus.
                Group {
                    if abs(index - (page ?? 0)) <= 1 {
                        HStack(spacing: TW.Space.xs) {
                            ForEach(days(ofPage: index), id: \.self) { dayButton($0) }
                        }
                    } else {
                        Color.clear
                    }
                }
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .onChange(of: page) { old, new in
            guard let old, let new, !days(ofPage: new).contains(selectedDay) else { return }
            selectedDay = Day.adding((new - old) * 7, to: selectedDay)
        }
        #endif
    }

    /// Wochentag, Zahl im Kreis, darunter Plan-Punkt (geplante Aufgaben) und erfasste Zeit (nur wenn > 0).
    private func dayButton(_ day: Date) -> some View {
        let isSelected = day == selectedDay
        let isToday = Calendar.current.isDateInToday(day)
        let tracked = total(entries(on: day))
        let planned = plannedTasks.contains { $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }
        return Button { selectedDay = day } label: {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.twCaption)
                    .fontWeight(isSelected ? .bold : .medium)
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? Color.twAccent : Color.twTextSecondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(.body, design: .rounded, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(isSelected ? Color.twOnAccent : (isToday ? Color.twAccent : Color.twTextPrimary))
                    .frame(width: dayCircle, height: dayCircle)
                    .background(Circle().fill(isSelected ? Color.twAccent : Color.clear))
                HStack(spacing: 3) {
                    if planned { Circle().fill(Color.twAccent).frame(width: 5, height: 5) }
                    if tracked > 0 {
                        Text(TWFormat.hmm(tracked))
                            .font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(Color.twTextSecondary)
                    }
                }
                .frame(height: 14)
            }
            .frame(maxWidth: .infinity, minHeight: TW.Size.weekStripHeight - 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue((tracked > 0 ? "\(TWFormat.duration(tracked)) erfasst" : "Keine Zeit erfasst") + (planned ? ", Aufgaben geplant" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Mac: „Woche 2 h 36 / 20 h Quest-Zeit“ als eine Zeile mit schmalem Balken.
    private var weekTotal: some View {
        weekRow.frame(width: TW.Size.weekSumWidth)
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
                let tracked = total(entries(on: day))
                HStack(spacing: TW.Space.xxs) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                        .font(.twMeta.weight(.semibold))
                        .foregroundStyle(isToday ? Color.twAccent : Color.twTextPrimary)
                    Spacer(minLength: 0)
                    if tracked > 0 {
                        Text(TWFormat.hmm(tracked))
                            .font(.twCaption).monospacedDigit()
                            .foregroundStyle(isToday ? Color.twAccent : Color.twTextSecondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, TW.Space.xs)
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
