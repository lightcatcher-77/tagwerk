import SwiftUI
import SwiftData
import EventKit
#if os(macOS)
import AppKit
#endif

/// Kalender mit Tagesraster (iPad/Mac ab heute, unbegrenzt blätterbar), Stundenachse und
/// erfassten Zeitblöcken, Tagessummen im Kopf, Quest-Zeit dieser Woche gegen das Ziel und „Arbeit erfassen“.
/// Mac/iPad: ‹ › blättert wochenweise. iPhone: Toolbar, Ebenen-Schalter, wischbare Tagesleiste zum Antippen eines Tages,
/// Kopfkarte des Tages (erfasst, Ganztägig, Geplant, Wochensumme), darunter die Zeitleiste dieses einen Tages.
/// Logbuch und Rückblick öffnen sich dort über das Menü „…“ (am Mac ist der Rückblick ein eigener Tab).
/// Die Monatsansicht zeigt die erfasste Zeit je Tag.
struct CalendarView: View {
    var phoneLandscape: Bool = false
    init(phoneLandscape: Bool = false) { self.phoneLandscape = phoneLandscape }
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var allEntries: [TimeEntry]
    @Query private var allTimeboxes: [Timebox]
    @Query(filter: #Predicate<TaskItem> { $0.day != nil }, sort: \TaskItem.sortIndex) private var allPlannedTasks: [TaskItem]
    @Query(filter: #Predicate<TaskItem> { $0.day == nil }, sort: \TaskItem.sortIndex) private var allUnscheduledTasks: [TaskItem]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(AppState.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scrollPos = ScrollPosition()
    @State private var timelineOffset: CGFloat = 0
    @State private var timelineViewport: CGFloat = 0
    /// Stundenhöhe der Zeitachse, per Pinch stufenlos änderbar und gespeichert.
    @AppStorage(SettingKey.calendarHourHeight) private var storedHourHeight = Double(TW.Size.hourHeight)
    @State private var liveHourHeight: CGFloat?
    private var hourHeight: CGFloat { liveHourHeight ?? CGFloat(storedHourHeight) }
    @State private var pinchBase: (height: CGFloat, offset: CGFloat)?
    /// Solange gesetzt, steht der Inhalt unabhängig von der Scrollposition an dieser Stelle.
    @State private var pinnedOffset: CGFloat?
    @State private var timelineBottomInset: CGFloat = 0
    /// Setzt sich auch zurück, wenn das System die Geste abbricht.
    @GestureState private var isPinching = false
    private static let hourHeightRange: ClosedRange<CGFloat> = 28...200
    /// Termine der Gerätekalender (nur lesend).
    private let deviceCalendars = DeviceCalendarStore.shared
    private let reminders = DeviceReminderStore.shared
    /// Aufgaben (erfasste Zeit) oder Quests (Timeboxen): bestimmt, was sich bearbeiten und neu anlegen lässt.
    @AppStorage(SettingKey.calendarMode) private var mode = CalendarMode.tasks
    @State private var selectedDay = Day.today
    /// iPhone-Wochenleiste: 0 = ab gestern, ±1 = sieben Tage später bzw. früher.
    @State private var page: Int? = 0
    @State private var firstVisibleDay = Day.today
    @State private var fitsWeek = true
    @AppStorage(SettingKey.calendarDayCount) private var chosenDayCount: Int?
    @State private var editingDays: Set<Date> = []
    /// iPhone: Versatz der Wochenleiste während des Wischens.
    @State private var weekDrag: CGFloat = 0
    /// Richtung der letzten Kalendergeste: +1 vorwärts, -1 rückwärts.
    @State private var swipeDirection = 1
    @State private var showMonth = false
    @State private var showManual = false
    @State private var showLogbook = false
    @State private var showWeekRingDetails = false
    @State private var dayBarDetails: Date?
    @ScaledMetric private var dayCircle: CGFloat = 36

    private var isCompact: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone && !phoneLandscape
        #else
        false
        #endif
    }

    private func days(ofPage page: Int) -> [Date] { (0..<7).map { Day.adding(page * 7 - 1 + $0) } }
    private var visibleDayCount: Int { phoneLandscape ? 5 : (chosenDayCount ?? (fitsWeek ? 7 : 2)) }
    private var days: [Date] {
        isCompact ? days(ofPage: page ?? 0) : (0..<visibleDayCount).map { Day.adding($0, to: firstVisibleDay) }
    }

    private func page(of day: Date) -> Int {
        let offset = Calendar.current.dateComponents([.day], from: Day.adding(-1), to: day).day ?? 0
        return Int((Double(offset) / 7).rounded(.down))
    }

    /// Springt zu einem Tag (aus der Monatsansicht oder „Heute“).
    private func jump(to day: Date) {
        selectedDay = day
        if !isCompact { firstVisibleDay = day }
        page = page(of: day)
        showMonth = false
    }

    // Der Fokusfilter des Systems gilt für alle Tagwerk-Einträge im Raster; die Wochensumme zählt weiter alles.
    private let focusFilter = SystemFocusFilter.shared
    private var entries: [TimeEntry] { allEntries.filter { focusFilter.shows($0.task?.quest) } }
    private var timeboxes: [Timebox] { allTimeboxes.filter { focusFilter.shows($0.quest ?? $0.task?.quest) } }
    private var plannedTasks: [TaskItem] { allPlannedTasks.filter { focusFilter.shows($0.quest) } }
    private var unscheduledTasks: [TaskItem] { allUnscheduledTasks.filter { focusFilter.shows($0.quest) } }

    private func entries(on day: Date) -> [TimeEntry] {
        return entries.filter { Day.contains($0.start, in: day) }
    }
    private func timeboxes(on day: Date) -> [Timebox] {
        return timeboxes.filter { Day.contains($0.start, in: day) }
    }
    private func total(_ list: [TimeEntry]) -> TimeInterval { list.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) } }

    private var weekQuestTime: TimeInterval {
        let start = Day.start(of: Day.weekStart())
        return total(allEntries.filter { $0.start >= start && $0.task?.quest != nil })
    }

    var body: some View {
        GeometryReader { _ in calendarContent }
            .onGeometryChange(for: Bool.self) {
                let size = $0.size
                let enoughWidth = size.width >= 7 * TW.Size.calendarDayWidth + TW.Size.hourLabelWidth + TW.Space.m + 2 * TW.Space.l
                #if os(iOS)
                return enoughWidth && size.width > size.height
                #else
                return enoughWidth
                #endif
            } action: { fitsWeek = $0 }
    }

    private var calendarContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if phoneLandscape {
                Group { dayHeaders; allDayRow }.padding(.leading, TW.Space.m)
            } else if isCompact {
                compactHeader
            } else {
                regularHeader
                if !showMonth { Group { dayHeaders; allDayRow }.padding(.leading, TW.Space.m) }
            }
            if showMonth {
                MonthView(entries: entries, selectedDay: selectedDay, onSelect: jump(to:))
                    .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
                    .twCardLift(TW.Radius.m)
                    .padding(.bottom, isCompact ? TW.Space.s : TW.Space.m)
            } else {
                timeline
            }
        }
        .padding(.horizontal, phoneLandscape ? 0 : (isCompact ? TW.Space.m : TW.Space.l))
        .background(Color.twBackground)
        .navigationTitle("Kalender")
        .onAppear(perform: syncTray)
        .onChange(of: phoneLandscape) { _, landscape in
            if landscape {
                firstVisibleDay = selectedDay
                showMonth = false
            }
        }
        .onChange(of: trayTasks.map(\.uid)) { syncTray() }
        .onChange(of: app.section) { syncTray() }
        .onChange(of: selectedDay) { syncTray() }
        .onChange(of: reminders.reminders.map { "\($0.id):\($0.due.timeIntervalSince1970)" }) { syncTray() }
        .onDisappear { app.tray.release("Geplant") }
        .sheet(isPresented: $showManual) { manualSheet }
        #if os(iOS)
        .navigationDestination(isPresented: $showLogbook) {
            LogbookPage()
        }
        #endif
    }

    #if os(iOS)
    /// Hülle ohne eigene Werte: Direkt als Ziel entstünde `LogbookView` samt Abfrage bei jedem Durchlauf neu,
    /// gälte als geändert und zeichnete sich endlos neu (Kalender friert ein).
    private struct LogbookPage: View {
        var body: some View {
            LogbookView().navigationBarTitleDisplayMode(.inline)
                .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        }
    }
    #endif

    /// Mac/iPad: Titel mit ‹ Heute ›, Ebenen-Schalter, Gerätekalender und Wochensumme links, Woche|Monat und
    /// „Arbeit erfassen“ rechts. Wird es zu eng, laufen die Elemente in einer waagerechten Zeile unter dem Titel.
    private var regularHeader: some View {
        let title = Text("Kalender").font(.twLargeTitle).lineLimit(1).fixedSize()
        let controls = HStack(spacing: TW.Space.m) {
            if !showMonth {
                pageSwitcher
                dayCountPicker
            }
            modePicker.fixedSize()
            DeviceCalendarMenu(store: deviceCalendars)
            SystemFocusChip()
        }
        let right = HStack(spacing: TW.Space.m) {
            viewPicker
            Button(mode == .quests ? "Vision planen" : "Arbeit erfassen", systemImage: Icon.add) { showManual = true }
                .buttonStyle(.glass)
                .lineLimit(1).fixedSize()
            #if os(iOS)
            pageLinks
            #endif
        }
        #if os(iOS)
        // Neben der iPad-Ablage können Titel und Aktionen eine eigene Zeile benötigen.
        return VStack(alignment: .leading, spacing: TW.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: TW.Space.m) { title; Spacer(minLength: TW.Space.s); right }
                VStack(alignment: .leading, spacing: TW.Space.xs) {
                    title
                    ScrollView(.horizontal) { right }
                }
            }
            .padding(.leading, sizeClass == .regular ? TW.Size.headerButton + TW.Space.l : 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: TW.Space.s) {
                    controls.fixedSize()
                    weekRow.frame(maxWidth: TW.Size.weekSumWidth)
                }
                VStack(alignment: .leading, spacing: TW.Space.xs) {
                    ScrollView(.horizontal) { controls }
                    weekRow
                }
            }
        }
        .contentMargins(.bottom, 0, for: .scrollContent)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, TW.Space.s)
        .padding(.bottom, TW.Space.m)
        #else
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: TW.Space.m) { title; controls; weekTotal; Spacer(minLength: TW.Space.s); right }
            VStack(alignment: .leading, spacing: TW.Space.s) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: TW.Space.m) { title; Spacer(minLength: TW.Space.s); right }
                    VStack(alignment: .leading, spacing: TW.Space.s) {
                        title
                        ScrollView(.horizontal, showsIndicators: true) { right }
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: TW.Space.m) { controls; weekTotal }
                    VStack(alignment: .leading, spacing: TW.Space.s) {
                        ScrollView(.horizontal, showsIndicators: true) { controls }
                            .fixedSize(horizontal: false, vertical: true)
                        weekTotal
                    }
                }
            }
        }
        .padding(.top, TW.Space.l)
        .padding(.bottom, TW.Space.m)
        #endif
    }

    /// Stufenloses Zoomen der Zeitachse (iPhone: Pinch, Mac: Trackpad). Die Uhrzeit unter den Fingern bleibt stehen.
    private var pinchZoom: some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, state, _ in state = true }
            .onChanged { value in
                let base = pinchBase ?? (height: hourHeight, offset: timelineOffset)
                pinchBase = base
                let new = min(max(base.height * value.magnification, Self.hourHeightRange.lowerBound),
                              Self.hourHeightRange.upperBound)
                let anchorY = value.startLocation.y
                let contentY = base.offset + anchorY - PlannedTrayModel.topInset
                let contentHeight = new * 24 + 2 * PlannedTrayModel.topInset
                let target = min(max(0, PlannedTrayModel.topInset + contentY * new / base.height - anchorY),
                                 max(0, contentHeight + timelineBottomInset - timelineViewport))
                var transaction = Transaction()
                transaction.animation = nil
                withTransaction(transaction) {
                    liveHourHeight = new
                    timelineOffset = target
                    pinnedOffset = target
                }
            }
    }

    private func finishPinch() {
        if let liveHourHeight {
            storedHourHeight = Double(liveHourHeight)
            app.tray.hourHeight = liveHourHeight
            app.tray.scrollOffset = timelineOffset
        }
        // Erst jetzt scrollen; die Scrollposition meldet sich und löst den Inhalt.
        if let pinchBase, abs(pinchBase.offset - timelineOffset) > 0.5 {
            scrollPos.scrollTo(y: timelineOffset)
        } else {
            pinnedOffset = nil
        }
        liveHourHeight = nil
        pinchBase = nil
    }

    /// Standard-Stundenhöhe: Heute rückt die aktuelle Uhrzeit in die Mitte, sonst bleibt die Uhrzeit in der Mitte stehen.
    private func resetZoom() {
        let showsToday = isCompact ? selectedDay == Day.today : days.contains(Day.today)
        let middle = timelineViewport / 2
        let hours = showsToday
            ? CGFloat(Date.now.timeIntervalSince(Day.start(of: Day.today)) / 3600)
            : (timelineOffset + middle - PlannedTrayModel.topInset) / hourHeight
        let contentHeight = TW.Size.hourHeight * 24 + 2 * PlannedTrayModel.topInset
        let target = min(max(0, PlannedTrayModel.topInset + hours * TW.Size.hourHeight - middle),
                         max(0, contentHeight - timelineViewport))
        // Genau am unteren Ende hält SwiftUI das Ziel für erreicht, solange der Inhalt noch klein ist. Ein Punkt Abstand genügt.
        if hourHeight < TW.Size.hourHeight { scrollPos.scrollTo(y: max(0, timelineOffset - 1)) }
        Task {
            withAnimation(reduceMotion ? nil : .snappy) {
                storedHourHeight = Double(TW.Size.hourHeight)
                scrollPos.scrollTo(y: target)
            }
        }
        app.tray.hourHeight = TW.Size.hourHeight
    }

    /// Horizontaler Wisch auf der Zeitachse blättert um einen Kalendertag.
    private var daySwipe: some Gesture {
        DragGesture(minimumDistance: 36)
            .onEnded { value in
                guard !app.tray.isDragging, editingDays.isEmpty, abs(value.translation.width) > 60,
                      abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                let offset = value.translation.width < 0 ? 1 : -1
                swipeDirection = offset
                withAnimation(TW.Motion.quick) {
                    jump(to: Day.adding(offset, to: isCompact ? selectedDay : firstVisibleDay))
                }
            }
    }

    private var timeline: some View {
        let showsToday = isCompact ? selectedDay == Day.today : days.contains(Day.today)
        return ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    HourLabels(hidesNearNow: isCompact && showsToday, hasGlow: showsToday)
                    ForEach(isCompact ? [selectedDay] : days, id: \.self) { day in
                        DayTimeline(day: day, entries: entries(on: day), timeboxes: timeboxes(on: day),
                                    mode: mode, deviceEvents: deviceCalendars.events(on: day), onMoveToDay: jump(to:),
                                    onEditingChange: { day, editing in
                                        if editing { editingDays.insert(day) } else { editingDays.remove(day) }
                                    }, nowLabelInGutter: isCompact, tray: app.tray,
                                    trailingReserve: isCompact ? TW.Size.addButtonReserve : 0)
                            .transition(calendarSwipeTransition)
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .background(Calendar.current.isDate(day, inSameDayAs: Day.today)
                                        ? Color.twAccent.opacity(TW.Size.accentTint / 2) : Color.clear)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(Color.twTextSecondary.opacity(0.45)).frame(width: 1)
                            }
                    }
                }
                .padding(.vertical, TW.Space.xs)
                // Uhrzeiten nicht an den Kartenrand kleben; Tagesköpfe und Ganztägiges rücken gleich weit ein.
                .padding(.leading, TW.Space.m)
                .padding(.trailing, isCompact ? TW.Space.m : 0)
                .background {
                    if showsToday {
                        TimelineView(.everyMinute) { clock in
                            let minutes = CGFloat(clock.date.timeIntervalSince(Day.start(of: Day.today)) / 60)
                            PageGlow(placement: .calendar(TW.Space.m + TW.Size.hourLabelWidth / 2,
                                                          minutes / 60 * hourHeight + TW.Space.xs))
                        }
                    }
                }
                // Beim Zoomen gleich hoch und selbst verschoben: Eine Scrollposition eilt der neuen Stundenhöhe voraus oder
                // wird von der alten Inhaltshöhe begrenzt, und die Ansicht springt.
                .frame(height: pinnedOffset == nil ? nil : Self.hourHeightRange.upperBound * 24 + 2 * PlannedTrayModel.topInset,
                       alignment: .top)
                .visualEffect { [pinnedOffset] content, geometry in
                    content.offset(y: pinnedOffset.map { -$0 - geometry.frame(in: .scrollView).minY } ?? 0)
                }
            }
            .environment(\.hourHeight, hourHeight)
            .scrollEdgeEffectHidden(isCompact, for: .bottom)
            .simultaneousGesture(pinchZoom)
            // Sonst scrollen die zwei Finger nebenher mit, und die Ansicht springt beim Loslassen zurück.
            .scrollDisabled(isPinching)
            .onChange(of: isPinching) { if !isPinching { finishPinch() } }
            .simultaneousGesture(daySwipe)
            .scrollPosition($scrollPos)
            .onScrollGeometryChange(for: CGPoint.self) {
                CGPoint(x: $0.containerSize.height, y: $0.contentOffset.y)
            } action: { _, new in
                if pinchBase == nil { pinnedOffset = nil }
                timelineOffset = new.y
                timelineViewport = new.x
                if app.tray.state == .dragging {
                    app.tray.viewportHeight = new.x
                    app.tray.scrollOffset = new.y
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { timelineBottomInset = $1 }
            .task(id: app.tray.state == .dragging) { await autoScroll() }
            .onAppear { scrollToStart(proxy) }
            .onChange(of: selectedDay) { if isCompact { scrollToStart(proxy) } }
            .onChange(of: page) { if isCompact { scrollToStart(proxy) } }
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
        .overlay(alignment: .topTrailing) { if !phoneLandscape { resetZoomButton } }
        .padding(.bottom, phoneLandscape || isCompact ? 0 : Self.gridBottomSpace)
        .frame(maxHeight: .infinity)
        .padding(.horizontal, isCompact ? -TW.Space.m : 0)
        .layoutPriority(1)
        #if os(macOS)
        .background {
            CalendarHorizontalScroll { direction in
                guard app.section == .calendar, !showMonth, !app.tray.isDragging, editingDays.isEmpty else { return }
                withAnimation(TW.Motion.quick) { jump(to: Day.adding(direction, to: firstVisibleDay)) }
            }
        }
        #endif
        .onAppear { app.tray.hourHeight = hourHeight }
    }

    /// iPad: Das Raster endet über dem schwebenden Plus. Am Mac liegt das Plus ohnehin darunter.
    private static var gridBottomSpace: CGFloat {
        #if os(iOS)
        TW.Size.addButtonReserve
        #else
        TW.Space.m
        #endif
    }

    /// Erscheint nur, wenn gezoomt wurde: stellt die Standard-Stundenhöhe wieder her.
    @ViewBuilder private var resetZoomButton: some View {
        if abs(hourHeight - TW.Size.hourHeight) > 1 {
            Button(action: resetZoom) {
                Label("Standardgröße", systemImage: Icon.resetZoom).labelStyle(.iconOnly)
            }
            .buttonStyle(.glass)
            .help("Zoom zurücksetzen")
            .padding(TW.Space.s)
            .transition(.opacity)
        }
    }

    /// Plus-Knopf: Im Quest-Modus eine Stunde Timebox ab der nächsten Viertelstunde, sonst die letzten 15 Minuten.
    @ViewBuilder private var manualSheet: some View {
        if mode == .quests {
            let quarter: TimeInterval = 15 * 60
            let start = Date(timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate / quarter).rounded(.up) * quarter)
            ManualEntrySheet(start: start, end: start.addingTimeInterval(3600), kind: .quest,
                             limitsTasksToStartDay: true)
        } else {
            ManualEntrySheet(limitsTasksToStartDay: true)
        }
    }

    /// Schalter Aufgaben | Quests.
    private var modePicker: some View {
        Picker("Ebene", selection: $mode) {
            Text("Aufgaben").tag(CalendarMode.tasks)
            Text("Visionen").tag(CalendarMode.quests)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    /// Wechsel zwischen Tages- bzw. Wochenraster und Monatsansicht.
    private var viewPicker: some View {
        Picker("Ansicht", selection: $showMonth) {
            Text(visibleDayCount == 7 ? "Woche" : (visibleDayCount == 1 ? "Tag" : "Tage")).tag(false)
            Text("Monat").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var dayCountPicker: some View {
        Picker("Sichtbare Tage", selection: Binding(get: { visibleDayCount }, set: { chosenDayCount = $0 })) {
            ForEach(1...7, id: \.self) { count in
                Text(count == 1 ? "1 Tag" : "\(count) Tage").tag(count)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }

    /// iPad/Mac: ‹ Heute › blättert zwischen Kalenderwochen.
    private var pageSwitcher: some View {
        HStack(spacing: TW.Space.xs) {
            Button { jump(to: Day.monday(of: Day.adding(-1, to: firstVisibleDay))) } label: {
                Image(systemName: "chevron.left")
                    .frame(width: TW.Size.chipLarge, height: TW.Size.chipLarge)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Vorherige Woche")
            Button { jump(to: Day.today) } label: {
                Text("Heute")
                    .foregroundStyle(firstVisibleDay == Day.today ? Color.twTextSecondary : Color.twAccentText)
                    .padding(.horizontal, TW.Space.s)
                    .frame(height: TW.Size.chipLarge)
                    .background(Color.twSurface2, in: Capsule())
                    .contentShape(Capsule())
            }
            .disabled(firstVisibleDay == Day.today)
            Button { jump(to: Day.adding(7, to: Day.monday(of: firstVisibleDay))) } label: {
                Image(systemName: "chevron.right")
                    .frame(width: TW.Size.chipLarge, height: TW.Size.chipLarge)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Nächste Woche")
        }
        .twPlainButtonStyle(in: Capsule())
        .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xxs)
        .twGlass()
    }

    #if os(iOS)
    /// Logbuch und Rückblick (iPhone/iPad), am Mac stattdessen eigener Tab bzw. nicht vorhanden.
    @ViewBuilder private var pageLinks: some View {
        HeaderIconButton(title: "Logbuch", systemImage: Icon.logbook) { showLogbook = true }
        HeaderIconButton(title: "Rückblick", systemImage: Icon.review) { app.section = .review }
    }
    #endif

    /// iPhone: Titel mit Glas-Kapsel (Monat, Menü), darunter Datum mit Wochenring und Ebenen-Schalter, Wochenleiste mit
    /// Tagesbalken und ganztägige Termine. Keine Kopfkarte: Kennzahlen stehen als Balken und Ring ohne Text.
    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow.padding(.top, TW.Space.s)
            if showMonth {
                modePicker.padding(.top, TW.Space.s).padding(.bottom, TW.Space.xs)
            } else {
                dateRow.padding(.top, TW.Space.xs)
                weekStrip.padding(.top, TW.Space.xs)
                compactAllDay
            }
        }
        // Der Platz fürs Plus gilt nur dem Raster, in den waagerechten Leisten wäre er eine Lücke.
        .contentMargins(.bottom, 0, for: .scrollContent)
        .padding(.bottom, TW.Space.s)
    }

    /// „Kalender“ ganz oben, rechts Gerätekalender sowie eine Glas-Kapsel mit Monatsansicht und Menü „…“.
    private var titleRow: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xs))
                                                  : AnyLayout(HStackLayout(alignment: .center, spacing: TW.Space.xs))
        return layout {
            Text("Kalender").font(.twLargeTitle).lineLimit(1).minimumScaleFactor(0.7)
            if !typeSize.isAccessibilitySize { Spacer(minLength: TW.Space.s) }
            titleActions
        }
    }

    private var titleActions: some View {
        HStack(spacing: TW.Space.xs) {
            SystemFocusChip()
            DeviceCalendarMenu(store: deviceCalendars)
            HStack(spacing: 0) {
                if selectedDay != Day.today {
                    Button { withAnimation(TW.Motion.quick) { jump(to: Day.today) } } label: {
                        Image(systemName: Icon.todayCalendar).frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    }
                    .accessibilityLabel("Zu heute springen")
                }
                Button { withAnimation(reduceMotion ? nil : TW.Motion.standard) { showMonth.toggle() } } label: {
                    Image(systemName: showMonth ? Icon.calendar : Icon.month)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(showMonth ? "Tagesansicht" : "Monatsansicht")
                Menu { moreMenu } label: {
                    Image(systemName: Icon.more).frame(width: 44, height: 44)
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("Mehr")
            }
            .twPlainButtonStyle()
            .foregroundStyle(Color.twTextPrimary)
            .twGlass(interactive: true)
        }
    }

    /// Weitere Aktionen: Zeit erfassen bzw. Quest planen, Logbuch und Rückblick.
    @ViewBuilder private var moreMenu: some View {
        Button(mode == .quests ? "Vision planen" : "Arbeit erfassen", systemImage: Icon.add) { showManual = true }
        Button("Logbuch", systemImage: Icon.logbook) { showLogbook = true }
        Button("Rückblick", systemImage: Icon.review) { app.section = .review }
    }

    /// „So. 6. Dez.“, daneben der Wochenring; rechts der Schalter Aufgaben | Quests.
    private var dateRow: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xs))
                             : AnyLayout(HStackLayout(spacing: TW.Space.xs))
        return layout {
            Text(TWFormat.shortDay(selectedDay))
                .font(.twTask.weight(.semibold)).monospacedDigit()
                .lineLimit(1)
            weekRing
            if !isLarge { Spacer(minLength: TW.Space.s) }
            modePicker.frame(width: isLarge ? nil : 174)
        }
    }

    /// Ganztägige Gerätetermine des gewählten Tages als Kapseln, nur wenn es welche gibt.
    @ViewBuilder private var compactAllDay: some View {
        let allDay = deviceCalendars.events(on: selectedDay).filter(\.isAllDay)
        let due = reminders.onDay(selectedDay).filter { !$0.hasTime }
        if !allDay.isEmpty || !due.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TW.Space.xs) {
                    ForEach(allDay) { DeviceEventLabel(event: $0) }
                    ForEach(due) { DeviceReminderRow(reminder: $0, calendarHeight: TW.Size.tapTarget).fixedSize() }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, TW.Space.xxs)
        }
    }

    /// Ring neben dem Datum: erfasste Quest-Zeit der Woche, anschließend noch geplante, Ziel = Wochenpensum der offenen Quests.
    /// Ohne Pensum entfällt der Ring.
    @ViewBuilder private var weekRing: some View {
        if let pensum = Quest.weekPensum(of: quests, weekStart: Day.weekStart()) {
            let goal = TimeInterval(pensum.goalHours * 3600)
            let planned = plannedQuestSeconds(inWeekOf: Day.weekStart())
            WeekRing(done: pensum.done / goal, planned: planned / goal)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Woche: \(TWFormat.duration(pensum.done)) von \(TWFormat.duration(minutes: pensum.goalHours * 60)) Visionszeit, \(TWFormat.duration(planned)) geplant")
                .onLongPressGesture { showWeekRingDetails = true }
                .popover(isPresented: $showWeekRingDetails) {
                    VStack(alignment: .leading, spacing: TW.Space.xs) {
                        Text("Visionszeit diese Woche").font(.twMeta.weight(.semibold))
                        Text("\(TWFormat.duration(pensum.done)) erfasst")
                        Text("\(TWFormat.duration(planned)) geplant")
                        Text("Ziel: \(TWFormat.duration(minutes: pensum.goalHours * 60))").foregroundStyle(Color.twTextSecondary)
                    }
                    .font(.twBody).padding(TW.Space.m).presentationCompactAdaptation(.popover)
                }
        }
    }

    /// Noch bevorstehende geplante Zeit mit Quest (Quest-Timeboxen und Plan-Blöcke) in der Woche ab `weekStart`.
    private func plannedQuestSeconds(inWeekOf weekStart: Date) -> TimeInterval {
        let end = Day.start(of: Day.adding(7, to: weekStart))
        return allTimeboxes.filter { $0.quest != nil && $0.end > .now && $0.start >= Day.start(of: weekStart) && $0.start < end }
            .reduce(0) { $0 + TWFormat.span(from: max($1.start, .now), to: $1.end) }
    }

    /// Geplante Zeit eines Tages: noch nicht verpasste Plan-Blöcke plus Schätzungen offener Aufgaben ohne Uhrzeit.
    private func plannedSeconds(on day: Date) -> TimeInterval {
        let plans = timeboxes(on: day).filter { $0.task != nil && $0.end > .now }
        let withBlock = Set(plans.compactMap { $0.task?.persistentModelID })
        let blocks = plans.reduce(0) { $0 + $1.duration }
        let loose = plannedTasks
            .filter { !$0.isDone && !withBlock.contains($0.persistentModelID)
                && $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }
            .reduce(0) { $0 + TimeInterval($1.estimatedMinutes * 60) }
        return blocks + loose
    }

    /// Tageskapazität für den Tagesbalken (Standard 6 h).
    private static let dayCapacity: TimeInterval = 6 * 3600

    /// Wochensumme über die ganze Breite: „Woche 2:36 / 20:00 Quest-Zeit“ mit Balken (ohne Ziel nur der Text).
    private var weekRow: some View {
        let pensum = Quest.weekPensum(of: quests, weekStart: Day.weekStart())
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("Woche")
                Text(TWFormat.duration(weekQuestTime)).bold().monospacedDigit()
                Text(pensum.map { "/ \(TWFormat.duration(minutes: $0.goalHours * 60)) Visionszeit" } ?? "Visionszeit")
            }
            .font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1).minimumScaleFactor(0.8)
            if let pensum {
                ProgressBarTW(value: pensum.done / TimeInterval(pensum.goalHours * 3600), color: .twAccent, height: 5)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Sieben Tage je Seite, seitenweise wischbar in Vergangenheit und Zukunft; Tippen wählt den Tag.
    /// Beim Wischen wandert die Auswahl auf denselben Wochentag der neuen Seite.
    @ViewBuilder private var weekStrip: some View {
        // Eine unsichtbare Kachel gibt der Leiste ihre Höhe (auch bei großer Schrift); das Wischen liegt darüber.
        // Feste Zahlen schnitten die Kacheln ab, fixedSize ließ eine Lücke über dem Raster.
        if typeSize.isAccessibilitySize {
            // Sehr große Schrift: Die Kacheln brauchen mehr als ein Siebtel der Breite, die Woche lässt sich schieben.
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TW.Space.xs) {
                        ForEach(days, id: \.self) { dayButton($0).fixedSize().id($0) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { proxy.scrollTo(selectedDay, anchor: .center) }
                .onChange(of: selectedDay) { proxy.scrollTo(selectedDay, anchor: .center) }
            }
        } else {
            dayButton(selectedDay).hidden().overlay { weekPager }
        }
    }

    /// Sieben Kacheln der aktuellen Woche; Wischen nach links/rechts blättert um sieben Tage und verschiebt die Auswahl
    /// auf denselben Wochentag. Bewusst ohne TabView mit hunderten Seiten: Nur diese eine Woche existiert als View.
    @ViewBuilder private var weekPager: some View {
        #if os(iOS)
        HStack(spacing: TW.Space.xs) {
            ForEach(days, id: \.self) { dayButton($0) }
        }
        .offset(x: weekDrag)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { weekDrag = $0.translation.width / 3 }
                .onEnded { value in
                    let step = value.translation.width < -50 ? 1 : (value.translation.width > 50 ? -1 : 0)
                    guard step != 0 else {
                        withAnimation(TW.Motion.quick) { weekDrag = 0 }
                        return
                    }
                    swipeDirection = step
                    withAnimation(TW.Motion.quick) {
                        page = (page ?? 0) + step
                        selectedDay = Day.adding(step * 7, to: selectedDay)
                        weekDrag = 0
                    }
                }
        )
        #endif
    }

    /// Wochentag, Zahl im Kreis, darunter Plan-Punkt (geplante Aufgaben) und erfasste Zeit (nur wenn > 0).
    private func dayButton(_ day: Date) -> some View {
        let isSelected = day == selectedDay
        let isToday = Calendar.current.isDate(day, inSameDayAs: Day.today)
        let tracked = total(entries(on: day))
        let planned = plannedSeconds(on: day)
        return Button { selectedDay = day } label: {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.twCaption)
                    .fontWeight(isSelected ? .bold : .medium)
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? Color.twAccentText : Color.twTextSecondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.twTask.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(isSelected ? Color.twOnAccent : (isToday ? Color.twAccentText : Color.twTextPrimary))
                    .frame(width: dayCircle, height: dayCircle)
                    .background(Circle().fill(isSelected ? Color.twAccent : Color.clear))
                DayBar(tracked: tracked / Self.dayCapacity, planned: planned / Self.dayCapacity)
                    .frame(width: 32, height: 14)
            }
            .frame(maxWidth: .infinity, minHeight: TW.Size.weekStripHeight - 4)
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .transition(calendarSwipeTransition)
        .accessibilityLabel(TWFormat.dayTitle(day))
        .accessibilityValue((tracked > 0 ? "\(TWFormat.duration(tracked)) erfasst" : "Keine Zeit erfasst")
                            + (planned > 0 ? ", \(TWFormat.duration(planned)) geplant" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onLongPressGesture { dayBarDetails = day }
        .popover(isPresented: Binding(get: { dayBarDetails == day }, set: { if !$0 { dayBarDetails = nil } })) {
            VStack(alignment: .leading, spacing: TW.Space.xs) {
                Text(TWFormat.dayTitle(day)).font(.twMeta.weight(.semibold))
                Text("\(TWFormat.duration(tracked)) erfasst")
                Text("\(TWFormat.duration(planned)) geplant")
            }
            .font(.twBody).padding(TW.Space.m).presentationCompactAdaptation(.popover)
        }
    }

    private var calendarSwipeTransition: AnyTransition {
        // „Bewegung reduzieren“: nur überblenden, nichts schieben.
        if reduceMotion { return .asymmetric(insertion: .opacity, removal: .identity) }
        // Auf dem iPhone wird die Zeitachse beim Tageswechsel neu positioniert. Alte
        // Karten herauszuschieben ließ sie während dieses Scrolls kurz als Geister stehen.
        // Die neue Seite gleitet weiterhin sichtbar herein, die alte wird direkt ersetzt.
        if isCompact {
            return .asymmetric(
                insertion: .move(edge: swipeDirection > 0 ? .trailing : .leading).combined(with: .opacity),
                removal: .identity
            )
        }
        return .asymmetric(
            insertion: .move(edge: swipeDirection > 0 ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: swipeDirection > 0 ? .leading : .trailing).combined(with: .opacity)
        )
    }

    /// Mac: „Woche 2:36 / 20:00 Quest-Zeit“ als eine Zeile mit schmalem Balken.
    private var weekTotal: some View {
        weekRow.frame(width: TW.Size.weekSumWidth)
    }

    /// Ganztägige Gerätetermine über dem Raster; nur sichtbar, wenn es welche gibt.
    @ViewBuilder private var allDayRow: some View {
        let shown = isCompact ? [selectedDay] : days
        if shown.contains(where: { deviceCalendars.events(on: $0).contains(where: \.isAllDay) }) {
            AllDayRow(days: shown, events: { deviceCalendars.events(on: $0) })
        }
        if shown.contains(where: { reminders.onDay($0).contains { !$0.hasTime } }) {
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: TW.Size.hourLabelWidth, height: 1)
                ForEach(shown, id: \.self) { day in
                    VStack(alignment: .leading, spacing: TW.Space.xxs) {
                        ForEach(reminders.onDay(day).filter { !$0.hasTime }) { DeviceReminderRow(reminder: $0, calendarHeight: TW.Size.tapTarget) }
                    }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var dayHeaders: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: TW.Size.hourLabelWidth, height: 1)
            ForEach(days, id: \.self) { day in
                let isToday = Calendar.current.isDate(day, inSameDayAs: Day.today)
                let tracked = total(entries(on: day))
                HStack(spacing: TW.Space.xxs) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                        .font(.twMeta.weight(.semibold))
                        .foregroundStyle(isToday ? Color.twAccentText : Color.twTextPrimary)
                    Spacer(minLength: 0)
                    if tracked > 0 && !phoneLandscape {
                        ViewThatFits(in: .horizontal) {
                            Text(TWFormat.duration(tracked))
                                .font(.twCaption).monospacedDigit()
                                .foregroundStyle(isToday ? Color.twAccentText : Color.twTextSecondary)
                            Color.clear.frame(width: 0, height: 0)
                        }
                        .layoutPriority(-1)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, TW.Space.xs)
                .frame(minWidth: 0, maxWidth: .infinity)
                .padding(.vertical, TW.Space.xs)
            }
        }
    }

    /// Aufgaben des gewählten Tages plus Aufgaben ohne Datum; Erinnerungen stehen schon im Tag und bleiben draußen.
    private var trayTasks: [TaskItem] {
        let day = plannedTasks.filter { !$0.isDone && $0.day.map { Calendar.current.isDate($0, inSameDayAs: selectedDay) } == true }
        return day + unscheduledTasks.filter { !$0.isDone }
    }

    /// Ablage mit den Aufgaben des gewählten Tages füttern (in beiden Ebenen; Habits und Quests liefert sie selbst).
    private func syncTray() {
        // Verdeckte Tabs leben weiter; nur die sichtbare Ansicht darf die gemeinsame Ablage füllen.
        guard app.section == .calendar else { return }
        app.tray.configure(title: "Geplant", tracksHover: true, tasks: trayTasks)
        // Erinnerungen haben immer ein Datum und stehen schon im Tag; sie gehören nicht in die Ablage.
        app.tray.reminders = []
    }

    /// Beim Ziehen aus der Ablage: Zonen von 56 pt am oberen und unteren Rand der Zeitachse scrollen, Tempo steigt zum Rand.
    private func autoScroll() async {
        let tray = app.tray
        guard tray.state == .dragging else { return }
        let zone: CGFloat = 56
        let contentHeight = hourHeight * 24 + 2 * PlannedTrayModel.topInset
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            guard let y = tray.hoverScreenY, tray.viewportHeight > 0 else { continue }
            var delta: CGFloat = 0
            if y < zone { delta = -min(1, (zone - y) / zone) * 14 }
            else if y > tray.viewportHeight - zone { delta = min(1, (y - (tray.viewportHeight - zone)) / zone) * 14 }
            guard delta != 0 else { continue }
            let target = min(max(0, tray.scrollOffset + delta), max(0, contentHeight - tray.viewportHeight))
            guard target != tray.scrollOffset else { continue }
            tray.scrollOffset = target
            scrollPos.scrollTo(y: target)
            tray.refreshHover()
        }
    }

    /// Heute: kurz vor die aktuelle Uhrzeit. Andere Tage: zum ersten Eintrag, sonst 8 Uhr.
    private func scrollToStart(_ proxy: ScrollViewProxy) {
        let shown = isCompact ? [selectedDay] : days
        let hour: Int
        if shown.contains(Day.today) {
            hour = Int(Date.now.timeIntervalSince(Day.start(of: Day.today)) / 3600) - 3
        } else if let first = shown.flatMap(entries(on:)).map(\.start).min() {
            hour = Int(first.timeIntervalSince(Day.start(of: Day.label(for: first))) / 3600) - 1
        } else {
            hour = max(0, (8 * 60 - Day.startMinutes) / 60)
        }
        timelineOffset = max(0, CGFloat(hour) * hourHeight)
        proxy.scrollTo(max(0, hour), anchor: .top)
    }
}

/// Tagesbalken unter einem Tag: gefüllt = erfasste Zeit, Umriss anschließend = geplante Zeit (Anteile der Tageskapazität).
/// Über 100 % wird der Balken nicht länger, der Umriss-Teil färbt sich in der Warnfarbe.
struct DayBar: View {
    let tracked: Double
    let planned: Double

    var body: some View {
        let filled = min(max(tracked, 0), 1)
        let total = min(max(tracked + planned, 0), 1)
        let over = tracked + planned > 1
        let outline = over ? Color.twWarning : Color.twAccent
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.twSurface2)
                if total > filled {
                    Capsule().fill(outline.opacity(0.12))
                        .overlay(Capsule().strokeBorder(outline, lineWidth: 1.2))
                        .frame(width: geo.size.width * total)
                }
                if filled > 0 {
                    Capsule().fill(Color.twAccent).frame(width: geo.size.width * filled)
                }
            }
            .frame(height: 6)
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// Wochenring (20 pt, Strich 3,5): voller Bogen = erfasste Quest-Zeit, heller Bogen danach = noch geplante, Rest = Spur.
struct WeekRing: View {
    let done: Double
    let planned: Double

    var body: some View {
        ZStack {
            Circle().stroke(Color.twSurface2, lineWidth: 3.5)
            Circle().trim(from: 0, to: min(max(done + planned, 0), 1))
                .stroke(Color.twAccent.opacity(0.35), style: StrokeStyle(lineWidth: 3.5, lineCap: .butt))
            Circle().trim(from: 0, to: min(max(done, 0), 1))
                .stroke(Color.twAccent, style: StrokeStyle(lineWidth: 3.5, lineCap: .butt))
        }
        .rotationEffect(.degrees(-90))
        .padding(1.75)
        .frame(width: 20, height: 20)
    }
}

#if os(macOS)
/// Horizontale Trackpad-Bewegungen blättern den sichtbaren Zeitraum, vertikales Scrollen bleibt erhalten.
private struct CalendarHorizontalScroll: NSViewRepresentable {
    var onSwipe: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak coordinator = context.coordinator] event in
            guard let coordinator, let view = coordinator.view, let window = view.window,
                  event.window === window, view.bounds.contains(view.convert(event.locationInWindow, from: nil)),
                  event.momentumPhase.isEmpty else { return event }
            if event.phase == .began { coordinator.delta = 0 }
            if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
                coordinator.delta += event.scrollingDeltaX
            }
            if event.phase == .ended || (!event.hasPreciseScrollingDeltas && event.phase.isEmpty) {
                if abs(coordinator.delta) > 25 { coordinator.onSwipe(coordinator.delta < 0 ? 1 : -1) }
                coordinator.delta = 0
            }
            return event
        }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { context.coordinator.onSwipe = onSwipe }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
    final class Coordinator {
        weak var view: NSView?
        var monitor: Any?
        var delta: CGFloat = 0
        var onSwipe: (Int) -> Void = { _ in }
    }
}
#endif
