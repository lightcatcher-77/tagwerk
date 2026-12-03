import SwiftUI
import SwiftData

/// Uhrzeit-Spalte links neben Zeitleiste und Kalender (00:00 … 23:00).
/// Jede Stunde trägt ihre Zahl als id, damit ScrollViewReader zur aktuellen Uhrzeit springen kann.
struct HourLabels: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(String(format: "%02d:00", hour))
                    .font(.twCaption).monospacedDigit()
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(width: TW.Size.hourLabelWidth, height: TW.Size.hourHeight, alignment: .topLeading)
                    .id(hour)
            }
        }
    }
}

/// Ein Tag als Stundenraster mit erfassten Zeitblöcken in Quest-Farbe, wie Quests Zeitleiste
/// auf Start und die Spalten im Kalender. Heute läuft eine Jetzt-Linie mit, ein laufender
/// Timer erscheint als wachsender Block.
struct DayTimeline: View {
    let day: Date
    let entries: [TimeEntry]
    @Environment(TimerStore.self) private var timer
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts

    private var dayStart: Date { Calendar.current.startOfDay(for: day) }
    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            ZStack(alignment: .topLeading) {
                grid
                ForEach(entries) { entry in
                    block(title: entry.task?.title ?? "Gelöschte Aufgabe",
                          color: entry.task?.quest?.color.color ?? Color.twTextSecondary,
                          start: entry.start, end: entry.end, done: entry.task?.isDone == true)
                        .contextMenu {
                            Button("Eintrag löschen", systemImage: Icon.delete, role: .destructive) {
                                delete(entry)
                            }
                        }
                }
                if let start = timer.segmentStart, let task = timer.task,
                   Calendar.current.isDate(start, inSameDayAs: day) {
                    block(title: task.title, color: task.quest?.color.color ?? Color.twAccent,
                          start: start, end: timeline.date, done: false)
                }
                if isToday { nowLine(at: timeline.date) }
            }
        }
        .frame(height: TW.Size.hourHeight * 24, alignment: .top)
    }

    private var grid: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { _ in
                Rectangle().fill(Color.twHairline).frame(height: 1)
                    .frame(maxWidth: .infinity, minHeight: TW.Size.hourHeight,
                           maxHeight: TW.Size.hourHeight, alignment: .top)
            }
        }
    }

    private func y(_ date: Date) -> CGFloat {
        let seconds = date.timeIntervalSince(dayStart).clamped(to: 0...86_400)
        return CGFloat(seconds / 3600) * TW.Size.hourHeight
    }

    private func block(title: String, color: Color, start: Date, end: Date, done: Bool) -> some View {
        let top = y(start)
        let height = max(TW.Size.timeBlockMinHeight, y(end) - top)
        return HStack(alignment: .top, spacing: TW.Space.xxs) {
            Rectangle().fill(color).frame(width: 3)
            if height >= TW.Size.timeBlockTitleMinHeight {
                Text(title).font(.twCaption).lineLimit(height >= TW.Size.timeBlockTitleMinHeight * 2 ? 2 : 1)
                    .foregroundStyle(Color.twTextPrimary)
                    .padding(.vertical, 2)
                Spacer(minLength: 0)
                if done {
                    Image(systemName: Icon.done).font(.twCaption).foregroundStyle(color).padding(2)
                }
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .top)
        .background(color.opacity(TW.Size.questTint))
        .clipShape(RoundedRectangle.tw(TW.Radius.xs))
        .padding(.horizontal, 2)
        .offset(y: top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(TWFormat.clock(start)) bis \(TWFormat.clock(end))")
    }

    private func nowLine(at date: Date) -> some View {
        HStack(spacing: 0) {
            Circle().fill(Color.twAccent).frame(width: TW.Size.nowDot, height: TW.Size.nowDot)
            Rectangle().fill(Color.twAccent).frame(height: 1.5)
        }
        .offset(y: y(date) - TW.Size.nowDot / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func delete(_ entry: TimeEntry) {
        let title = entry.task?.title ?? "Eintrag"
        context.delete(entry)
        toasts.show("Zeit für „\(title)“ gelöscht")
    }
}
