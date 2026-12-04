import SwiftUI
import SwiftData

/// Kalender wie bei Quest: Wochenraster Mo–So mit Stundenachse und erfassten Zeitblöcken,
/// Tagessummen im Kopf, Wochensumme gegen das Ziel und „Arbeit erfassen“ für Nachträge.
/// iPhone: Wochenleiste zum Antippen eines Tages, darunter die Zeitleiste dieses einen Tages.
/// Dort öffnen sich auch Logbuch und Rückblick (am Mac ist der Rückblick ein eigener Tab).
struct CalendarView: View {
    @Query private var entries: [TimeEntry]
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(SettingKey.weekGoalHours) private var weekGoal = SettingDefault.weekGoalHours
    @State private var weekStart = Day.weekStart()
    @State private var selectedDay = Day.today
    @State private var showManual = false
    @State private var showLogbook = false
    @State private var showReview = false

    private var isCompact: Bool { sizeClass == .compact }

    private var days: [Date] { Day.days(ofWeek: weekStart) }

    private func entries(on day: Date) -> [TimeEntry] {
        let end = Day.adding(1, to: day)
        return entries.filter { $0.start >= day && $0.start < end }
    }
    private func total(_ list: [TimeEntry]) -> TimeInterval { list.reduce(0) { $0 + $1.duration } }

    private var weekQuestTime: TimeInterval {
        let end = Day.adding(7, to: weekStart)
        return total(entries.filter { $0.start >= weekStart && $0.start < end && $0.task?.quest != nil })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isCompact {
                compactHeader
            } else {
                PageHeader(title: "Kalender") {
                    WeekSwitcher(weekStart: $weekStart)
                    Button("Arbeit erfassen", systemImage: Icon.add) { showManual = true }
                        .buttonStyle(.glass)
                    weekTotal
                    #if os(iOS)
                    pageLinks
                    #endif
                }
                dayHeaders
            }
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        HourLabels()
                        ForEach(isCompact ? [selectedDay] : days, id: \.self) { day in
                            DayTimeline(day: day, entries: entries(on: day))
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
                .onAppear { scrollToNow(proxy) }
                .onChange(of: weekStart) { scrollToNow(proxy) }
            }
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
            .padding(.bottom, TW.Space.m)
        }
        .padding(.horizontal, isCompact ? TW.Space.m : TW.Space.l)
        .background(Color.twBackground)
        .navigationTitle("Kalender")
        .sheet(isPresented: $showManual) { ManualEntrySheet() }
        .onChange(of: weekStart) {
            // Wochenwechsel: denselben Wochentag zeigen, in der aktuellen Woche heute.
            let offset = Calendar.current.dateComponents([.day], from: Day.weekStart(selectedDay), to: selectedDay).day ?? 0
            selectedDay = weekStart == Day.weekStart() ? Day.today : Day.adding(offset, to: weekStart)
        }
        #if os(iOS)
        .navigationDestination(isPresented: $showLogbook) {
            LogbookView().navigationBarTitleDisplayMode(.inline)
        }
        .navigationDestination(isPresented: $showReview) {
            ReviewView().navigationBarTitleDisplayMode(.inline)
        }
        #endif
    }

    #if os(iOS)
    /// Logbuch und Rückblick (iPhone/iPad), am Mac stattdessen eigener Tab bzw. nicht vorhanden.
    @ViewBuilder private var pageLinks: some View {
        HeaderIconButton(title: "Logbuch", systemImage: Icon.logbook) { showLogbook = true }
        HeaderIconButton(title: "Rückblick", systemImage: Icon.review) { showReview = true }
    }
    #endif

    /// iPhone: Kopf mit Knöpfen, Woche mit Summe gegen das Ziel und eine antippbare Wochenleiste.
    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Kalender") {
                #if os(iOS)
                pageLinks
                #endif
                HeaderIconButton(title: "Arbeit erfassen", systemImage: Icon.add) { showManual = true }
            }
            HStack(alignment: .center) {
                WeekSwitcher(weekStart: $weekStart, compact: true)
                Spacer(minLength: TW.Space.xs)
                weekTotal
            }
            .padding(.bottom, TW.Space.s)
            weekStrip
        }
        .padding(.bottom, TW.Space.s)
    }

    /// Sieben Tage mit Summe; Tippen wählt den Tag.
    private var weekStrip: some View {
        HStack(spacing: TW.Space.xxs) {
            ForEach(days, id: \.self) { day in
                let isSelected = day == selectedDay
                let isToday = Calendar.current.isDateInToday(day)
                Button { selectedDay = day } label: {
                    VStack(spacing: 2) {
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
                    .padding(.vertical, TW.Space.xs)
                    .background(isSelected ? Color.twAccent : Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.s))
                    .contentShape(RoundedRectangle.tw(TW.Radius.s))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TWFormat.dayTitle(day))
                .accessibilityValue(TWFormat.duration(total(entries(on: day))))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    /// „2 h 36 / 20 h Quest-Zeit“ mit Balken.
    private var weekTotal: some View {
        let goal = TimeInterval(weekGoal * 3600)
        return VStack(alignment: .trailing, spacing: TW.Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: TW.Space.xxs) {
                Text(TWFormat.duration(weekQuestTime)).font(.twSection).monospacedDigit()
                Text("/ \(weekGoal) h Quest-Zeit").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            ProgressBarTW(value: weekQuestTime / goal, color: .twAccent)
                .frame(width: TW.Size.weekBarWidth)
        }
        .accessibilityElement(children: .combine)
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

    private func scrollToNow(_ proxy: ScrollViewProxy) {
        let hour = Calendar.current.component(.hour, from: .now)
        proxy.scrollTo(max(0, hour - 3), anchor: .top)
    }
}
