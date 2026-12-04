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
/// Ein erfasster Block lässt sich wie in Apples Kalender bearbeiten: lange drücken (oder antippen),
/// dann Anfang und Ende an den Griffen in 15-Minuten-Schritten ziehen.
struct DayTimeline: View {
    let day: Date
    let entries: [TimeEntry]
    @Environment(TimerStore.self) private var timer
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    /// Eintrag mit sichtbaren Griffen.
    @State private var editing: TimeEntry?
    /// Vorschau während des Ziehens, wird beim Loslassen gespeichert.
    @State private var draft: DateInterval?

    private static let step: TimeInterval = 15 * 60
    private var dayStart: Date { Calendar.current.startOfDay(for: day) }
    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            ZStack(alignment: .topLeading) {
                grid
                    .contentShape(Rectangle())
                    .onTapGesture { editing = nil }
                ForEach(entries) { entry in
                    entryBlock(entry)
                }
                if let start = timer.segmentStart, let task = timer.task,
                   Calendar.current.isDate(start, inSameDayAs: day) {
                    block(title: task.title, color: task.quest?.color.color ?? Color.twAccent,
                          start: start, end: timeline.date, done: false)
                        .offset(y: y(start))
                }
                if isToday { nowLine(at: timeline.date) }
            }
            .coordinateSpace(.named(Self.space))
        }
        .frame(height: TW.Size.hourHeight * 24, alignment: .top)
        .onChange(of: day) { editing = nil }
        .sensoryFeedback(.selection, trigger: draft)
        .sensoryFeedback(.impact, trigger: editing) { _, new in new != nil }
    }

    private static let space = "dayTimeline"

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

    private func entryBlock(_ entry: TimeEntry) -> some View {
        let isEditing = editing == entry
        let start = isEditing ? draft?.start ?? entry.start : entry.start
        let end = isEditing ? draft?.end ?? entry.end : entry.end
        let color = entry.task?.quest?.color.color ?? Color.twTextSecondary
        let title = entry.task?.title ?? "Gelöschte Aufgabe"
        return block(title: title, color: color, start: start, end: end,
                     done: entry.task?.isDone == true, editing: isEditing)
            .contentShape(Rectangle())
            .onTapGesture { editing = entry }
            .onLongPressGesture(minimumDuration: 0.3) { editing = entry }
            .overlay(alignment: .top) {
                if isEditing {
                    handle(color: color, alignment: .trailing)
                        .offset(y: -TW.Size.timeHandleHit / 2)
                        .highPriorityGesture(dragGesture(entry, movesStart: true))
                }
            }
            .overlay(alignment: .bottom) {
                if isEditing {
                    handle(color: color, alignment: .leading)
                        .offset(y: TW.Size.timeHandleHit / 2)
                        .highPriorityGesture(dragGesture(entry, movesStart: false))
                }
            }
            #if os(iOS)
            .overlay(alignment: .bottomTrailing) {
                // Langes Drücken zeigt hier die Griffe, deshalb „Löschen“ als Knopf statt Kontextmenü.
                if isEditing && y(end) - y(start) >= TW.Size.timeBlockTitleMinHeight * 2 {
                    Button(role: .destructive) { delete(entry) } label: {
                        Image(systemName: Icon.delete).font(.twCaption).padding(TW.Space.xs)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Eintrag löschen")
                }
            }
            #endif
            #if os(macOS)
            .contextMenu {
                Button("Eintrag löschen", systemImage: Icon.delete, role: .destructive) { delete(entry) }
            }
            #endif
            .accessibilityAction(named: "Eintrag löschen") { delete(entry) }
            .offset(y: y(start))
    }

    /// Griff zum Ziehen: oben rechts für den Anfang, unten links für das Ende, wie in Apples Kalender.
    private func handle(color: Color, alignment: Alignment) -> some View {
        Circle()
            .fill(Color.twSurface1)
            .stroke(color, lineWidth: 2)
            .frame(width: TW.Size.timeHandleDot, height: TW.Size.timeHandleDot)
            .frame(width: TW.Size.timeHandleHit, height: TW.Size.timeHandleHit)
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity, alignment: alignment)
            .accessibilityHidden(true)
    }

    /// Zieht Anfang oder Ende in 15-Minuten-Schritten; mindestens 15 Minuten bleiben stehen.
    private func dragGesture(_ entry: TimeEntry, movesStart: Bool) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let delta = TimeInterval(value.translation.height / TW.Size.hourHeight * 3600)
                if movesStart {
                    let start = min(max(snapped(entry.start + delta), dayStart), entry.end - Self.step)
                    draft = DateInterval(start: start, end: entry.end)
                } else {
                    let end = max(min(snapped(entry.end + delta), Day.adding(1, to: day)), entry.start + Self.step)
                    draft = DateInterval(start: entry.start, end: end)
                }
            }
            .onEnded { _ in
                if let draft {
                    entry.start = draft.start
                    entry.end = draft.end
                }
                draft = nil
            }
    }

    private func snapped(_ date: Date) -> Date {
        let steps = (date.timeIntervalSince(dayStart) / Self.step).rounded()
        return dayStart.addingTimeInterval(steps * Self.step)
    }

    private func block(title: String, color: Color, start: Date, end: Date, done: Bool,
                       editing: Bool = false) -> some View {
        let height = max(TW.Size.timeBlockMinHeight, y(end) - y(start))
        let roomy = height >= TW.Size.timeBlockTitleMinHeight * 2
        return HStack(alignment: .top, spacing: TW.Space.xxs) {
            Rectangle().fill(color).frame(width: 3)
            if height >= TW.Size.timeBlockTitleMinHeight {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.twCaption).lineLimit(roomy && !editing ? 2 : 1)
                        .foregroundStyle(Color.twTextPrimary)
                    if editing && roomy {
                        Text("\(TWFormat.clock(start)) – \(TWFormat.clock(end))")
                            .font(.twCaption).monospacedDigit()
                            .foregroundStyle(Color.twTextSecondary)
                    }
                }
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
        .overlay {
            if editing { RoundedRectangle.tw(TW.Radius.xs).stroke(color, lineWidth: 1.5) }
        }
        .clipShape(RoundedRectangle.tw(TW.Radius.xs))
        .padding(.horizontal, 2)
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
        if editing == entry { editing = nil }
        context.delete(entry)
        toasts.show("Zeit für „\(title)“ gelöscht")
    }
}
