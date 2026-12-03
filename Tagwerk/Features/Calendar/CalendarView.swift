import SwiftUI
import SwiftData

/// Kalender wie bei Quest: Wochenraster Mo–So mit Stundenachse und erfassten Zeitblöcken,
/// Tagessummen im Kopf, Wochensumme gegen das Ziel und „Arbeit erfassen“ für Nachträge.
struct CalendarView: View {
    @Query private var entries: [TimeEntry]
    @AppStorage(SettingKey.weekGoalHours) private var weekGoal = SettingDefault.weekGoalHours
    @State private var weekStart = Day.weekStart()
    @State private var showManual = false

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
            PageHeader(title: "Kalender") {
                WeekSwitcher(weekStart: $weekStart)
                Button("Arbeit erfassen", systemImage: Icon.add) { showManual = true }
                    .buttonStyle(.glass)
                weekTotal
            }
            dayHeaders
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        HourLabels()
                        ForEach(days, id: \.self) { day in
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
        .padding(.horizontal, TW.Space.l)
        .background(Color.twBackground)
        .navigationTitle("Kalender")
        .sheet(isPresented: $showManual) { ManualEntrySheet() }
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
