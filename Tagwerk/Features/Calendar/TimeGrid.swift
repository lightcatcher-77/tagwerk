import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// Höhe einer Stunde; der Kalender überschreibt sie beim Zoomen per Pinch.
private struct HourHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = TW.Size.hourHeight
}
extension EnvironmentValues {
    var hourHeight: CGFloat {
        get { self[HourHeightKey.self] }
        set { self[HourHeightKey.self] = newValue }
    }
}

/// Uhrzeit-Spalte links neben Zeitleiste und Kalender (00:00 … 23:00).
/// Jede Stunde trägt ihre Zahl als id, damit ScrollViewReader zur aktuellen Uhrzeit springen kann.
/// Das Label sitzt mittig auf der Stundenlinie. Mit `hidesNearNow` verschwindet das Label, das der
/// Jetzt-Marke näher als zehn Minuten kommt.
struct HourLabels: View {
    var hidesNearNow = false
    var hasGlow = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.hourHeight) private var hourHeight

    private func labelColor(distance: CGFloat) -> Color {
        guard hasGlow, !reduceTransparency, distance <= TW.Size.hourGlowEdge else { return .twTextSecondary }
        return distance <= TW.Size.hourGlowCore ? .twHourOnGold : .twHourOnGlowEdge
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let minutes = (Calendar.current.component(.hour, from: timeline.date) * 60
                + Calendar.current.component(.minute, from: timeline.date) - Day.startMinutes + 1440) % 1440
            let nowY = CGFloat(timeline.date.timeIntervalSince(Day.start(of: Day.today)) / 3600) * hourHeight
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    let hourY = CGFloat(hour) * hourHeight
                    Text(String(format: "%02d:%02d", ((Day.startMinutes + hour * 60) % 1440) / 60, Day.startMinutes % 60))
                        .font(.twCaption).monospacedDigit()
                        .foregroundStyle(labelColor(distance: abs(nowY - hourY)))
                        .lineLimit(1).minimumScaleFactor(0.4)   // sehr große Schrift: kleiner statt abgeschnitten
                        .opacity(hidesNearNow && abs(minutes - hour * 60) < 10 ? 0 : 1)
                        .frame(width: TW.Size.hourLabelWidth, height: hourHeight, alignment: .topLeading)
                        .overlay(alignment: .topLeading) {
                            // Weit hineingezoomt: zusätzlich die halbe Stunde, blasser.
                            if hourHeight >= TW.Size.halfHourZoom {
                                Text(String(format: "%02d:%02d", ((Day.startMinutes + hour * 60 + 30) % 1440) / 60, (Day.startMinutes + 30) % 60))
                                    .font(.twCaption).monospacedDigit()
                                    .foregroundStyle(labelColor(distance: abs(nowY - hourY - hourHeight / 2)))
                                    .lineLimit(1).minimumScaleFactor(0.4)
                                    .opacity(hidesNearNow && abs(minutes - hour * 60 - 30) < 10 ? 0 : 1)
                                    .offset(y: hourHeight / 2)
                            }
                        }
                        // id vor dem Versatz: Beim Anspringen steht das Label ganz im Bild statt halb darüber.
                        .id(hour)
                        .offset(y: -8)
                }
            }
        }
    }
}

/// Was der Kalender gerade bearbeitbar zeigt: erfasste Zeiten (Aufgaben) oder geplante Timeboxen (Quests).
/// Die jeweils andere Ebene liegt blass dahinter.
enum CalendarMode: String {
    case tasks, quests
}

/// Ein Block im Raster: erfasster Zeiteintrag oder Timebox.
struct CalendarBlock: Identifiable {
    let id: PersistentIdentifier
    let start: Date
    let end: Date
    let title: String
    let color: Color
    var onColor: Color = .twOnAccent
    let done: Bool
    let quest: Quest?
    let entry: TimeEntry?
    let timebox: Timebox?
    /// Mehrere erfasste Abschnitte derselben Aufgabe an einem Tag, zu einem Block zusammengefasst (dann ist `entry` nil).
    var segments: [TimeEntry] = []
    var plannedSegments: [Timebox] = []
    /// Laufender Timer wird nur dargestellt, nicht als zusätzlicher Eintrag gespeichert.
    var runningStart: Date?

    var planned: Bool { timebox != nil }
    /// Plan-Block einer Aufgabe (Umriss), im Gegensatz zur Quest-Timebox.
    var isPlanTask: Bool { timebox?.task != nil }
    var isMerged: Bool { segments.count > 1 || plannedSegments.count > 1 || runningStart != nil }
    var task: TaskItem? { entry?.task ?? segments.first?.task ?? timebox?.task }
    /// Erfasste Zeit ohne die Lücken dazwischen.
    var recorded: TimeInterval { segments.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) } }

    func set(start: Date, end: Date) {
        entry?.start = start; entry?.end = end
        timebox?.start = start; timebox?.end = end
    }
}

/// Ein Tag als Stundenraster mit erfassten Zeitblöcken in Quest-Farbe, wie Quests Zeitleiste
/// auf Start und die Spalten im Kalender. Heute läuft eine Jetzt-Linie mit, ein laufender
/// Timer erscheint als wachsender Block. Timeboxen (geplante Quest-Zeit) sind gestrichelt.
/// Ein Block der aktuellen Ebene lässt sich wie in Apples Kalender bearbeiten: lange drücken (oder antippen),
/// dann Anfang und Ende an den Griffen oder den ganzen Block in 15-Minuten-Schritten ziehen; erneutes
/// Antippen öffnet die Details (dort auch Wechsel zwischen Aufgabe und Quest).
/// Erfasste Zeiten sind Aufzeichnungen und reichen deshalb höchstens bis jetzt, Timeboxen auch in die Zukunft.
/// Langes Drücken auf eine freie Uhrzeit öffnet den Dialog mit 30 Minuten ab dort.
struct DayTimeline: View {
    let day: Date
    let entries: [TimeEntry]
    var timeboxes: [Timebox] = []
    var mode: CalendarMode = .tasks
    /// Termine der Gerätekalender (nur lesend, ohne ganztägige).
    var deviceEvents: [DeviceEvent] = []
    /// Gesetzt: Blöcke lassen sich seitlich auf andere Tage ziehen; erhält den neuen Tag.
    var onMoveToDay: ((Date) -> Void)? = nil
    var onEditingChange: ((Date, Bool) -> Void)? = nil
    /// iPhone: Die Jetzt-Marke trägt links die Uhrzeit (in der Stundenspalte).
    var nowLabelInGutter = false
    /// Geplant-Ablage: liefert die Vorschau beim Ziehen einer geplanten Aufgabe auf die Zeitachse.
    var tray: PlannedTrayModel? = nil
    /// Freier Rand rechts neben den Blöcken, wo das schwebende Plus liegt.
    var trailingReserve: CGFloat = 0
    @Environment(TimerStore.self) private var timer
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.hourHeight) private var hourHeight
    /// Block mit sichtbaren Griffen.
    @State private var editing: PersistentIdentifier?
    /// Vorschau während des Ziehens, wird beim Loslassen gespeichert.
    @State private var draft: DateInterval?
    @State private var movingSegments = false
    /// Seitlicher Versatz beim Verschieben auf einen anderen Tag.
    @State private var dragX: CGFloat = 0
    @State private var width: CGFloat = 0
    /// Vorschau während Halten und Ziehen; ein abgebrochener Zug räumt sie automatisch auf.
    @GestureState private var creatingStart: Date?
    #if os(iOS)
    @State private var heldStart: Date?
    #endif
    /// Stufenlose Lage des neuen Blocks beim Halten; eigenes Objekt, damit nicht jedes Bild den ganzen Tag neu aufbaut.
    @State private var hold = HoldPosition()
    /// Erst beim Loslassen gesetzt: öffnet die Bearbeitung mit der gewählten Uhrzeit.
    @State private var newEntryStart: Date?
    /// Block, dessen Details offen sind.
    @State private var detailBlock: CalendarBlock?
    /// Offene Abschnittsliste eines zusammengefassten Blocks.
    @State private var mergedList: MergedList?
    /// Mac: Block mit der kleinen Übersicht beim Daraufzeigen.
    @State private var popoverID: PersistentIdentifier?
    /// Gerätetermin mit offenen Einzelheiten.
    @State private var eventDetailID: String?
    @State private var hoverTask: Task<Void, Never>?
    /// Mac: Block unter dem Zeiger, zeigt die Griffe.
    @State private var hoveredID: PersistentIdentifier?
    #if os(macOS)
    /// Mac: Klick auf einen Eintrag öffnet die Aufgabenansicht.
    @State private var taskSheet: TaskItem?
    #endif

    private enum LaneID: Hashable {
        case block(PersistentIdentifier)
        case event(String)
        case reminder(String)
        case runningTimer
    }

    private struct LaneInterval {
        let id: LaneID
        let start: Date
        let end: Date
    }

    /// Hängt an der Zeitachse statt am Block: Beim Löschen einzelner Abschnitte wird der Block neu gebildet
    /// oder aufgeteilt, die Liste soll dabei offen bleiben.
    private struct MergedList: Identifiable {
        let item: CalendarBlock
        let taskID: PersistentIdentifier?
        let anchor: CGRect
        var id: PersistentIdentifier { item.id }
    }

    private struct LanePosition {
        let index: Int
        let count: Int
    }

    private static let step: TimeInterval = 15 * 60
    private static let maxMergedGap: TimeInterval = 30 * 60
    private var dayStart: Date { Day.start(of: day) }
    private var dayEnd: Date { Day.end(of: day) }
    private var isToday: Bool { Calendar.current.isDate(day, inSameDayAs: Day.today) }

    private func makeBlock(_ entry: TimeEntry) -> CalendarBlock {
        CalendarBlock(id: entry.persistentModelID, start: entry.start, end: entry.end,
                      title: entry.task?.title ?? "Gelöschte Aufgabe",
                      color: entry.task?.quest?.color.color ?? Color.twTextSecondary,
                      onColor: entry.task?.quest?.color.onColor ?? .twOnAccent,
                      done: entry.task?.isDone == true, quest: entry.task?.quest, entry: entry, timebox: nil)
    }

    /// Nahe Einträge derselben Aufgabe werden verbunden; nach längeren Pausen beginnt ein neuer Block.
    private var blocks: [CalendarBlock] {
        var singles: [CalendarBlock] = []
        var groups: [[TimeEntry]] = []
        var groupEnds: [Date] = []
        var indexByTask: [PersistentIdentifier: Int] = [:]
        for entry in entries.sorted(by: { $0.start < $1.start }) {
            if let task = entry.task {
                if let i = indexByTask[task.persistentModelID],
                   entry.start.timeIntervalSince(groupEnds[i]) <= Self.maxMergedGap {
                    groups[i].append(entry)
                    groupEnds[i] = max(groupEnds[i], entry.end)
                } else {
                    indexByTask[task.persistentModelID] = groups.count
                    groups.append([entry])
                    groupEnds.append(entry.end)
                }
            } else {
                singles.append(makeBlock(entry))
            }
        }
        let recorded = singles + groups.enumerated().map { index, group -> CalendarBlock in
            let first = makeBlock(group[0])
            let end = groupEnds[index]
            let liveStart: Date? = {
                guard let task = timer.task, let start = timer.segmentStart,
                      Day.contains(start, in: day),
                      indexByTask[task.persistentModelID] == index,
                      start >= group[0].start, start.timeIntervalSince(end) <= Self.maxMergedGap else { return nil }
                return start
            }()
            guard group.count > 1 || liveStart != nil else { return first }
            return CalendarBlock(id: first.id, start: first.start,
                                 end: liveStart == nil ? end : max(end, .now),
                                 title: first.title, color: first.color, onColor: first.onColor,
                                 done: first.done, quest: first.quest, entry: nil, timebox: nil,
                                 segments: group, runningStart: liveStart)
        }
        func makePlan(_ box: Timebox) -> CalendarBlock {
            CalendarBlock(id: box.persistentModelID, start: box.start, end: box.end,
                          title: box.task?.title ?? box.quest?.compactName ?? "Vision",
                          color: box.quest?.color.color ?? (box.task != nil ? Color.twTextSecondary : Color.twAccent),
                          onColor: box.quest?.color.onColor ?? .twOnAccent,
                          done: box.task?.isDone == true, quest: box.quest, entry: nil, timebox: box)
        }
        var planGroups: [[Timebox]] = []
        var planIndex: [PersistentIdentifier: Int] = [:]
        for box in timeboxes.sorted(by: { $0.start < $1.start }) {
            guard let identity = box.task?.persistentModelID ?? box.quest?.persistentModelID else {
                planGroups.append([box]); continue
            }
            if let i = planIndex[identity],
               box.start.timeIntervalSince(planGroups[i].map(\.end).max() ?? box.start) <= Self.maxMergedGap {
                planGroups[i].append(box)
            } else {
                planIndex[identity] = planGroups.count
                planGroups.append([box])
            }
        }
        return recorded + planGroups.map { group in
            let first = makePlan(group[0])
            guard group.count > 1 else { return first }
            return CalendarBlock(id: first.id, start: first.start, end: group.map(\.end).max() ?? first.end,
                                 title: first.title, color: first.color, onColor: first.onColor,
                                 done: first.done, quest: first.quest, entry: nil, timebox: group[0],
                                 plannedSegments: group)
        }
    }
    /// Beide Ebenen lassen sich gleich bearbeiten; die gewählte liegt oben.
    /// Plan-Blöcke von Aufgaben gehören zu keiner Ebene und sind immer kräftig.
    private func isActiveLayer(_ block: CalendarBlock) -> Bool { block.isPlanTask || block.planned == (mode == .quests) }

    private var timedReminders: [DeviceReminder] {
        DeviceReminderStore.shared.onDay(day).filter(\.hasTime)
    }

    private var reminderHeight: CGFloat { max(TW.Size.timeBlockTitleMinHeight, hourHeight / 2) }

    /// Überlappende Einträge bekommen parallele Spalten wie im Systemkalender.
    private var lanePositions: [LaneID: LanePosition] {
        var intervals = blocks.map {
            LaneInterval(id: .block($0.id), start: $0.start, end: laneEnd(start: $0.start, end: $0.end))
        } + timedEvents.map {
            LaneInterval(id: .event($0.id), start: $0.start, end: laneEnd(start: $0.start, end: $0.end))
        }
        let displayDuration = TimeInterval(reminderHeight / hourHeight * 3600)
        for reminder in timedReminders {
            intervals.append(LaneInterval(id: .reminder(reminder.id), start: reminder.due,
                                          end: reminder.due.addingTimeInterval(displayDuration)))
        }
        if let start = timer.segmentStart, let task = timer.task, SystemFocusFilter.shared.shows(task.quest), Day.contains(start, in: day),
           !blocks.contains(where: { $0.runningStart != nil }) {
            let end = max(.now, start.addingTimeInterval(1))
            intervals.append(LaneInterval(id: .runningTimer, start: start, end: laneEnd(start: start, end: end)))
        }
        intervals.sort { $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start }

        var groups: [[LaneInterval]] = []
        var groupEnd: Date?
        for interval in intervals {
            if let currentEnd = groupEnd, interval.start < currentEnd {
                groups[groups.count - 1].append(interval)
                groupEnd = max(currentEnd, interval.end)
            } else {
                groups.append([interval])
                groupEnd = interval.end
            }
        }

        var positions: [LaneID: LanePosition] = [:]
        for group in groups {
            var laneEnds: [Date] = []
            var assigned: [(LaneID, Int)] = []
            for interval in group {
                let index = laneEnds.firstIndex { $0 <= interval.start } ?? laneEnds.count
                if index == laneEnds.count { laneEnds.append(interval.end) }
                else { laneEnds[index] = interval.end }
                assigned.append((interval.id, index))
            }
            for (id, index) in assigned { positions[id] = LanePosition(index: index, count: laneEnds.count) }
        }
        return positions
    }

    /// Kurze Blöcke bekommen ein Etikett darunter; reserviere auch dafür Platz in der Überlappungsprüfung.
    private func laneEnd(start: Date, end: Date) -> Date {
        let height = max(TW.Size.timeBlockMinHeight, y(end) - y(start))
        guard height < TW.Size.timeBlockTitleMinHeight else { return end }
        return end.addingTimeInterval(TimeInterval(TW.Size.calloutHitSpace / hourHeight * 3600))
    }

    private func lane(for id: LaneID) -> (x: CGFloat, width: CGFloat?) {
        guard width > 0, let position = lanePositions[id] else { return (0, nil) }
        let laneWidth = max(0, width - trailingReserve) / CGFloat(position.count)
        return (laneWidth * CGFloat(position.index), laneWidth)
    }

    private func lane(for item: CalendarBlock) -> (x: CGFloat, width: CGFloat?) { lane(for: .block(item.id)) }
    private func lane(for event: DeviceEvent) -> (x: CGFloat, width: CGFloat?) { lane(for: .event(event.id)) }

    /// Gerätetermine ohne Ganztägige, die auf diesem Tag Platz brauchen.
    private var timedEvents: [DeviceEvent] { deviceEvents.filter { !$0.isAllDay } }
    private var editingBlock: CalendarBlock? { blocks.first { $0.id == editing } }

    /// Die gewählte Kalender-Ebene bestimmt immer, ob langes Drücken eine Aufgabe oder Quest-Timebox anlegt.
    private func newKind() -> ManualEntrySheet.Kind {
        mode == .quests ? .quest : .task
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            // Das Raster bestimmt die Spaltenbreite. Blöcke liegen als Overlay darauf und können
            // die gemessene Breite auch nach einer Drehung nicht selbst vergrößern.
            grid
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(timedEvents) { deviceBlock($0) }
                        ForEach(timedReminders) { reminder in
                            let place = lane(for: .reminder(reminder.id))
                            DeviceReminderRow(reminder: reminder, allowsReordering: false, calendarHeight: reminderHeight)
                                .frame(width: place.width)
                                .offset(x: place.x, y: y(reminder.due))
                        }
                        ForEach(blocks.filter { !isActiveLayer($0) }) { entryBlock($0) }
                        ForEach(blocks.filter(isActiveLayer)) { entryBlock($0) }
                        if let start = timer.segmentStart, let task = timer.task, SystemFocusFilter.shared.shows(task.quest),
                           Day.contains(start, in: day), !blocks.contains(where: { $0.runningStart != nil }) {
                            let place = lane(for: .runningTimer)
                            block(title: task.title, color: task.quest?.color.color ?? Color.twAccent,
                                  start: start, end: timeline.date, recorded: true, laneWidth: place.width)
                                .frame(width: place.width)
                                .offset(x: place.x, y: y(start))
                        }
                        if let start = creationPreview ?? newEntryStart {
                            // Beim Halten gleitet der Block mit dem Finger, die Uhrzeit rastet ein. Losgelassen liegt er auf ihr.
                            let top = { creationPreview == nil ? y(start) : hold.y }
                            block(title: newKind() == .quest ? "Neue Visionszeit" : "Neue Aufgabe",
                                  color: Color.twAccent, start: start, end: newEntryEnd(start),
                                  editing: true,
                                  planned: newKind() == .quest || start >= .now)
                                .modifier(FollowsFinger(y: top))
                                .allowsHitTesting(false)
                            timeBubble("\(TWFormat.clock(start))–\(TWFormat.clock(newEntryEnd(start)))")
                                .modifier(FollowsFinger { max(0, top() - 18) })
                        }
                        if isToday { nowLine(at: timeline.date) }
                        if let tray, let start = tray.hoverStart, Day.contains(start, in: day), let preview = tray.dragPreview { dropPreview(tray, start: start, preview: preview, now: timeline.date) }
                        if let draft, editing != nil {
                            #if os(macOS)
                            // Wie in Quest: eine Marke unter dem Block mit Zeitraum und Dauer.
                            timeBubble("\(TWFormat.clock(draft.start))–\(TWFormat.clock(draft.end)) · \(TWFormat.duration(TWFormat.span(from: draft.start, to: draft.end)))")
                                .offset(y: y(draft.end) + 2)
                            #else
                            timeBubble(TWFormat.clock(draft.start)).offset(y: y(draft.start) - 18)
                            timeBubble("\(TWFormat.clock(draft.end)) · \(TWFormat.duration(TWFormat.span(from: draft.start, to: draft.end)))")
                                .offset(y: y(draft.end) + 2)
                            #endif
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .coordinateSpace(.named(Self.space))
                .popover(item: $mergedList, attachmentAnchor: .rect(.rect(mergedList?.anchor ?? .zero)),
                         arrowEdge: mergedArrowEdge) { mergedSummary($0) }
        }
        .frame(height: hourHeight * 24, alignment: .top)
        .onChange(of: day) { editing = nil; mergedList = nil }
        .onChange(of: mode) { editing = nil }
        // Auch ein neuer Block sperrt das Blättern, sonst wechselt ein seitlicher Zug beim Halten den Tag.
        .onChange(of: editing != nil || creationPreview != nil || newEntryStart != nil) { onEditingChange?(day, $1) }
        .onDisappear { onEditingChange?(day, false) }
        // Das Ziel muss schon beim Anheben einer Erinnerung im Raster vorhanden sein.
        .onDrop(of: [.plainText], delegate: TimelineDropDelegate(tray: tray, day: day) { raw, y in
            drop([raw], atY: y)
        })
        .sensoryFeedback(.selection, trigger: tray?.hoverStart)
        .sensoryFeedback(.selection, trigger: draft)
        .sensoryFeedback(.selection, trigger: dayShift)
        .sensoryFeedback(.impact, trigger: editing) { _, new in new != nil }
        .sensoryFeedback(.impact, trigger: creationPreview != nil) { _, active in active }
        .sensoryFeedback(.selection, trigger: creationPreview)
        .sheet(isPresented: Binding(get: { newEntryStart != nil }, set: { if !$0 { newEntryStart = nil } })) {
            if let start = newEntryStart {
                ManualEntrySheet(start: start, end: newEntryEnd(start), kind: newKind(),
                                 limitsTasksToStartDay: true)
                    .onSaved { editing = $0 }
            }
        }
        #if os(macOS)
        .sheet(item: $taskSheet) { TaskDetailSheet(task: $0) }
        #endif
        .sheet(item: $detailBlock) { block in
            if let entry = block.entry {
                ManualEntrySheet(entry: entry).onSaved { editing = $0 }
            } else if let timebox = block.timebox {
                ManualEntrySheet(timebox: timebox).onSaved { editing = $0 }
            }
        }
    }

    private var creationPreview: Date? {
        #if os(iOS)
        heldStart
        #else
        creatingStart
        #endif
    }

    private static let newEntryLength: TimeInterval = 30 * 60

    private func newEntryEnd(_ start: Date) -> Date {
        min(start + Self.newEntryLength, dayEnd)
    }

    /// Nach dem Halten folgt der Block dem Finger bzw. Mauszeiger im Viertelstundenraster.
    /// Die Vorschau und das Sheet haben getrennte Zustände, damit das Sheet erst beim Loslassen erscheint.
    private func newEntryGesture(at initialStart: Date) -> some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)))
            .updating($creatingStart) { value, start, _ in
                if case .second(true, let drag) = value {
                    start = creationStart(from: initialStart, translation: drag?.translation.height ?? 0)
                }
            }
            .onChanged { value in
                if case .second(true, let drag) = value {
                    hold.y = clampedTop(y(initialStart) + (drag?.translation.height ?? 0))
                    editing = nil
                    if tray?.state == .open { tray?.state = .closed }
                }
            }
            .onEnded { value in
                guard case .second(true, let drag) = value else { return }
                newEntryStart = creationStart(from: initialStart, translation: drag?.translation.height ?? 0)
            }
    }

    private func clampedTop(_ y: CGFloat) -> CGFloat { min(max(0, y), hourHeight * 23.75) }

    private func creationStart(from initialStart: Date, translation: CGFloat) -> Date {
        let delta = TimeInterval(translation / hourHeight * 3600)
        return min(max(snapped(initialStart + delta), dayStart), dayEnd - Self.step)
    }

    /// Termin aus einem Gerätekalender: nur lesend, ohne Füllung, gestrichelter Rahmen in Kalenderfarbe.
    /// Überlappungen erhalten eine eigene Spalte, damit die Beschriftung frei bleibt.
    private func deviceBlock(_ event: DeviceEvent) -> some View {
        let height = max(TW.Size.timeBlockMinHeight, y(event.end) - y(event.start))
        let place = lane(for: event)
        let eventWidth = place.width
        return HStack(alignment: .top, spacing: TW.Space.xxs) {
            Color.clear.frame(width: 3)
            if height >= TW.Size.timeBlockTitleMinHeight {
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title).font(.twCaption).lineLimit(1).minimumScaleFactor(0.82)
                    if height >= TW.Size.timeBlockTitleMinHeight * 2 {
                        Text("\(TWFormat.clock(event.start))–\(TWFormat.clock(event.end))")
                            .font(.twCaption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.82)
                    }
                }
                .foregroundStyle(Color.twTextSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            }
            Spacer(minLength: 0)
        }
        .frame(width: eventWidth.map { $0 - 4 }, height: height, alignment: .topLeading)
        .background { DeviceBlockSurface(color: event.color) }
        .overlay(alignment: .topLeading) {
            if height < TW.Size.timeBlockTitleMinHeight {
                BlockCallout(title: event.title, color: event.color, maxWidth: eventWidth.map { $0 - 4 }) { eventDetailID = event.id }
                    .offset(y: height)
            }
        }
        // Das Etikett liegt unter dem Block: Platz in den Rahmen aufnehmen, sonst erreicht es kein Tippen.
        .padding(.bottom, height < TW.Size.timeBlockTitleMinHeight ? TW.Size.calloutHitSpace : 0)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture { eventDetailID = event.id }
        .popover(isPresented: Binding(get: { eventDetailID == event.id },
                                      set: { if !$0 && eventDetailID == event.id { eventDetailID = nil } })) {
            DeviceEventDetails(event: event)
        }
        .offset(x: place.x, y: y(event.start))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kalendertermin \(event.title), \(TWFormat.clock(event.start)) bis \(TWFormat.clock(event.end)), \(event.calendarTitle)")
    }

    /// Aufgabe aus der Tagesliste auf die Zeitleiste gezogen. Beginn = nächste Viertelstunde zur Ablegeposition,
    /// Dauer = Schätzung der Aufgabe, sonst 30 Minuten. Vor „jetzt“: nachgetragener Zeiteintrag (nie über „jetzt“
    /// hinaus); ab „jetzt“: Plan-Block (Umriss).
    private func drop(_ items: [String], atY dropY: CGFloat) -> Bool {
        guard let raw = items.first else { return false }
        let start = PlannedTrayModel.dropStart(atY: dropY, hourHeight: hourHeight, day: day)
        if raw.hasPrefix(ReminderDrag.prefix) {
            let id = String(raw.dropFirst(ReminderDrag.prefix.count))
            guard let reminder = DeviceReminderStore.shared.reminders.first(where: { $0.id == id }) else { return false }
            guard DeviceReminderStore.shared.setDue(reminder, to: start) else {
                toasts.show(DeviceReminderStore.shared.error ?? "Erinnerung konnte nicht verschoben werden")
                return false
            }
            toasts.show("Fällig um \(TWFormat.clock(start))")
            return true
        }
        if raw == AblageTray.questPayload { return dropQuest(start: start) }

        var created: TaskItem?
        let task: TaskItem
        var length = Self.newEntryLength
        if raw == AblageTray.habitPayload {
            // Habit: Tagesaufgabe anlegen (am selben Tag nur einmal), danach wie eine Aufgabe behandeln.
            guard let habit = tray?.draggedHabit else { return false }
            let exists = (habit.instances ?? []).contains { $0.day.map { Calendar.current.isDate($0, inSameDayAs: dayStart) } == true }
            guard !exists else {
                toasts.show("„\(habit.name)“ ist an diesem Tag schon dran")
                return false
            }
            let instance = TaskItem(title: habit.name, day: dayStart, quest: habit.quest, deliverable: habit.deliverable)
            context.insert(instance)
            instance.habit = habit
            created = instance
            task = instance
            length = TimeInterval(habit.durationMinutes * 60)
        } else {
            guard let uid = UUID(uuidString: raw),
                  let found = try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })).first
            else { return false }
            task = found
            if task.estimatedMinutes > 0 { length = TimeInterval(task.estimatedMinutes * 60) }
            else if let habit = task.habit { length = TimeInterval(habit.durationMinutes * 60) }
        }
        guard start < .now else {
            // Zukunft: Plan-Block statt erfasster Zeit.
            let plan = Timebox(start: start, end: min(start + length, dayEnd), quest: task.quest)
            context.insert(plan)
            plan.task = task
            let previousDay = task.day
            task.day = Calendar.current.startOfDay(for: day)
            toasts.show("Geplant: \(TWFormat.clock(plan.start))–\(TWFormat.clock(plan.end))") {
                context.delete(plan)
                if let created { context.delete(created) } else { task.day = previousDay }
            }
            return true
        }
        let entryEnd = min(start + length, .now)
        // Keine doppelte Erfassung: Für diese Zeit hat die Aufgabe schon einen Eintrag.
        if (task.entries ?? []).contains(where: { !$0.isTimerPending && $0.start < entryEnd && $0.end > start }) {
            if let created { context.delete(created) }
            toasts.show("Für „\(task.title)“ ist dort schon Zeit erfasst")
            return false
        }
        let entry = TimeEntry(start: start, end: entryEnd, isPomodoro: false)
        entry.task = task
        context.insert(entry)
        toasts.show("Zeit für „\(task.title)“ eingetragen") {
            context.delete(entry)
            if let created { context.delete(created) }
        }
        return true
    }

    /// Quest aus der Ablage: eine Stunde Timebox ab der Ablegeposition, auch in der Vergangenheit erlaubt.
    private func dropQuest(start: Date) -> Bool {
        guard let quest = tray?.draggedQuest else { return false }
        let box = Timebox(start: start, end: min(start.addingTimeInterval(TimeInterval(PlannedTrayModel.questMinutes * 60)), dayEnd), quest: quest)
        context.insert(box)
        toasts.show("Timebox \(TWFormat.clock(box.start)) erstellt") { context.delete(box) }
        return true
    }

    /// Vorschau beim Ziehen aus der Geplant-Ablage: gestrichelter Block (gelb schraffiert hinter „jetzt“) mit Zeitmarken.
    /// Wie in Apples Kalender gleitet er mit dem Finger über den anderen Einträgen; die Marken zeigen die eingerastete Zeit.
    private func dropPreview(_ tray: PlannedTrayModel, start: Date,
                             preview: (title: String, minutes: Int, color: Color), now: Date) -> some View {
        let minutes = preview.minutes
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        let valid = tray.hoverIsValid
        // Vor „jetzt“ wird erfasst (gefüllt), ab „jetzt“ geplant (Umriss) – die Vorschau zeigt schon das Ergebnis.
        let isReminder = tray.draggedReminder != nil
        let willPlan = isReminder || start >= now
        let kindText = tray.draggedQuest != nil ? "Timebox" : (willPlan ? "wird geplant" : "wird erfasst")
        let detail = isReminder ? "Fällig um \(TWFormat.clock(start))" : "\(kindText) · \(TWFormat.clock(start))–\(TWFormat.clock(end))"
        let tint = valid ? preview.color : Color.twWarning
        let w = max(0, width - trailingReserve)
        let height = max(CGFloat(minutes) / 60 * hourHeight, TW.Size.timeBlockMinHeight)
        let compact = w < TW.Size.compactBlockWidth
        return RoundedRectangle.tw(TW.Radius.block)
            .fill(willPlan && valid ? Color.twSurface1.opacity(0.85) : tint.opacity(valid ? 0.20 : 0.18))
            .overlay(RoundedRectangle.tw(TW.Radius.block)
                .strokeBorder(tint, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(preview.title).font(compact ? .twCaption : .twTask)
                        .lineLimit(1).minimumScaleFactor(0.82)
                    // Kurze Blöcke haben nur Platz für den Titel; die Zeit steht ohnehin an den Marken.
                    if height >= TW.Size.timeBlockTitleMinHeight * 2 {
                        Text(valid ? detail : "Hier nicht möglich")
                            .font(.twCaption).lineLimit(1).minimumScaleFactor(0.82)
                            .foregroundStyle(Color.twTextSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5).padding(.horizontal, 12)
            }
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.block))
            .frame(width: w, height: height)
            .overlay(alignment: .topLeading) { timeBubble(TWFormat.clock(start)).offset(y: -18) }
            .overlay(alignment: .bottomLeading) {
                if !isReminder { timeBubble(TWFormat.clock(end)).offset(y: 20) }
            }
            .modifier(FollowsFinger { tray.hoverY })
            .allowsHitTesting(false)
            .zIndex(3)   // über allen Einträgen
    }

    /// Uhrzeit-Marke am Rand eines gezogenen Blocks, wie in Apples Kalender.
    private func timeBubble(_ text: String) -> some View {
        Text(text)
            .font(.twCaption.weight(.semibold)).monospacedDigit()
            .foregroundStyle(Color.twBackground)
            .padding(.horizontal, TW.Space.xs)
            .background(Color.twTextPrimary, in: Capsule())
            .padding(.leading, 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Tage, um die der gezogene Block seitlich versetzt ist. Mac: eine Spaltenbreite je Tag,
    /// iPhone (eine Spalte über die ganze Breite): ein Drittel davon.
    /// Erfasste Zeiten bleiben dabei in der Vergangenheit.
    private var dayShift: Int {
        let stepWidth = nowLabelInGutter ? width / 3 : width
        guard onMoveToDay != nil, stepWidth > 0, let block = editingBlock else { return 0 }
        let shift = Int((dragX / stepWidth).rounded())
        let end = Self.shifted(draft?.end ?? block.end, by: shift)
        return block.planned || end <= .now ? shift : 0
    }

    private static let space = "dayTimeline"

    /// Stundenraster aus Viertelstunden: Halten zeigt einen neuen Block, Ziehen positioniert ihn, Loslassen öffnet die Bearbeitung.
    private var grid: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { quarter in
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editing = nil
                                if tray?.state == .open { tray?.state = .closed }
                            }
                            #if os(macOS)
                            .simultaneousGesture(newEntryGesture(at: dayStart.addingTimeInterval(TimeInterval(hour * 4 + quarter) * Self.step)))
                            #endif
                    }
                }
                .frame(maxWidth: .infinity, minHeight: hourHeight, maxHeight: hourHeight)
                .overlay(alignment: .top) { Rectangle().fill(Color.twTextSecondary.opacity(0.45)).frame(height: 1) }
                .overlay {
                    if hourHeight >= TW.Size.halfHourZoom {
                        Rectangle().fill(Color.twTextSecondary.opacity(0.25)).frame(height: 1)
                    }
                }
            }
        }
        #if os(iOS)
        .background(TimelineHoldGesture(canBegin: { point in
            !blocks.contains { block in
                let place = lane(for: block)
                let blockWidth = place.width ?? width
                let height = max(TW.Size.timeBlockMinHeight, y(block.end) - y(block.start))
                return CGRect(x: place.x, y: y(block.start), width: blockWidth, height: height).contains(point)
            } && !timedEvents.contains { event in
                let place = lane(for: event)
                let height = max(TW.Size.timeBlockMinHeight, y(event.end) - y(event.start))
                return CGRect(x: place.x, y: y(event.start), width: place.width ?? width, height: height).contains(point)
            } && !timedReminders.contains { reminder in
                let place = lane(for: .reminder(reminder.id))
                return CGRect(x: place.x, y: y(reminder.due), width: place.width ?? width,
                              height: reminderHeight).contains(point)
            }
        }) { state, y in
            let start = creationStart(from: dayStart, translation: y)
            switch state {
            case .began, .changed:
                hold.y = clampedTop(y)
                if heldStart != start { heldStart = start }
                editing = nil
                if tray?.state == .open { tray?.state = .closed }
            case .ended:
                heldStart = nil
                newEntryStart = start
            case .cancelled, .failed:
                heldStart = nil
            default: break
            }
        })
        .background(DragCardHider(isHidden: tray?.hoverStart != nil))
        #endif
    }

    private func y(_ date: Date) -> CGFloat {
        let seconds = date.timeIntervalSince(dayStart).clamped(to: 0...86_400)
        return CGFloat(seconds / 3600) * hourHeight
    }

    /// Spätestes Ende: Timeboxen bis Tagesende, erfasste Zeiten höchstens bis jetzt
    /// (bereits spätere ältere Einträge behalten ihr Ende).
    private func upperBound(_ block: CalendarBlock) -> Date {
        block.planned ? dayEnd : min(dayEnd, max(.now, block.end))
    }

    @ViewBuilder
    private func entryBlock(_ item: CalendarBlock) -> some View {
        if item.isMerged { mergedBlock(item) } else { singleBlock(item) }
    }

    /// Zusammengefasste Abschnitte: erfasste Zeit in Tint mit Streifen, die Lücken schraffiert und blass.
    /// Antippen öffnet die Abschnittsliste (dort einzeln bearbeiten oder löschen); Ziehen und Griffe gibt es
    /// für den Sammelblock nicht, weil unklar wäre, welcher Abschnitt sich bewegt.
    private func mergedBlock(_ item: CalendarBlock) -> some View {
        let place = lane(for: item)
        let isEditing = editing == item.id && item.runningStart == nil
        let start = isEditing ? draft?.start ?? item.start : item.start
        let end = isEditing ? draft?.end ?? item.end : item.end
        let height = max(TW.Size.timeBlockMinHeight, y(end) - y(start))
        let segs = item.segments.sorted { $0.start < $1.start }
        let plans = item.plannedSegments.sorted { $0.start < $1.start }
        var intervals = item.planned ? plans.map { ($0.start, $0.end) } : segs.map { ($0.start, $0.end) }
        if let runningStart = item.runningStart { intervals.append((runningStart, item.end)) }
        let top = y(start)
        let shift = movingSegments ? start.timeIntervalSince(item.start) : 0
        let rects = intervals.enumerated().map { pair in
            let (index, segment) = pair
            let segmentStart = movingSegments ? segment.0.addingTimeInterval(shift) : (index == 0 ? start : segment.0)
            let segmentEnd = movingSegments ? segment.1.addingTimeInterval(shift) : (index == intervals.count - 1 ? end : segment.1)
            return (y: y(segmentStart) - top, h: max(TW.Size.timeBlockMinHeight, y(segmentEnd) - y(segmentStart)))
        }
        let total = item.planned ? plans.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) }
            : item.recorded + (item.runningStart.map { TWFormat.span(from: $0, to: item.end) } ?? 0)
        let duration = TWFormat.duration(total)
        let meta = "\(duration) \(item.planned ? "geplant" : "erfasst") · \(intervals.count) Abschnitte"
        let recorded = !item.segments.isEmpty
        let inline = recorded && height < TW.Size.timeBlockTitleMinHeight * 2
        let compact = place.width.map { $0 < TW.Size.compactBlockWidth } ?? false
        let openList = {
            mergedList = MergedList(item: item, taskID: item.task?.persistentModelID,
                                    anchor: CGRect(x: place.x, y: top, width: place.width ?? width, height: height))
        }
        return ZStack(alignment: .topLeading) {
            MergedGapHatch(color: item.color, segments: rects)
            ForEach(Array(rects.enumerated()), id: \.offset) { _, r in
                ZStack(alignment: .leading) {
                    item.color.opacity(TW.Size.entryTint)
                    Rectangle().fill(item.color).frame(width: TW.Size.blockStripe)
                }
                .frame(height: r.h)
                .offset(y: r.y)
            }
            if height >= TW.Size.timeBlockTitleMinHeight {
                HStack(alignment: .top, spacing: TW.Space.xxs) {
                    if let task = item.task {
                        Button {
                            TaskActions.toggleDone(task, timer: timer, toasts: toasts, preserveFuturePlan: true)
                        } label: {
                            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                .font(compact ? .twMeta.weight(.semibold) : .twBody.weight(.semibold))
                                .foregroundStyle(task.isDone ? Color.twSuccess : item.color)
                                .frame(width: compact ? TW.Size.check : TW.Size.timeBlockControlWidth, height: TW.Size.check)
                                .contentShape(Rectangle())
                        }
                        .twPlainButtonStyle()
                        .twCheckboxPointer()
                        .accessibilityLabel(task.isDone ? "Als offen markieren" : "Erledigt")
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(inline ? "\(duration) · \(item.title)" : item.title)
                            .lineLimit(height >= TW.Size.timeBlockTitleMinHeight * (recorded ? 3 : 2) ? 2 : 1)
                            #if os(iOS)
                            .font(compact ? .twCaption : .twMeta)
                            #else
                            .font(.twCaption)
                            #endif
                            .minimumScaleFactor(0.82)
                            .foregroundStyle(Color.twTextPrimary)
                        if recorded ? !inline : height >= TW.Size.timeBlockTitleMinHeight * 3 {
                            Text(recorded || compact ? duration : meta).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                                .lineLimit(1).minimumScaleFactor(0.82)
                        }
                    }
                }
                .padding(.leading, TW.Size.blockStripe + TW.Space.xxs).padding(.vertical, 2)
                .padding(.trailing, recorded ? RecordingDot.clearance : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height, alignment: .top)
        .clipShape(RoundedRectangle.tw(TW.Radius.block))
        .overlay { RoundedRectangle.tw(TW.Radius.block).strokeBorder(item.color.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
        .overlay(alignment: .topTrailing) {
            if recorded && height >= TW.Size.timeBlockTitleMinHeight {
                RecordingDot().padding(TW.Space.dot)
            }
        }
        .overlay(alignment: .topLeading) {
            if height < TW.Size.timeBlockTitleMinHeight {
                BlockCallout(title: "\(recorded ? duration : "Geplant") · \(item.title)", color: item.color, maxWidth: place.width.map { $0 - 4 },
                             task: item.task, recorded: recorded, onTap: openList)
                    .offset(y: height)
            }
        }
        // Das Etikett liegt unter dem Block: Platz in den Rahmen aufnehmen, sonst erreicht es kein Tippen.
        .padding(.bottom, height < TW.Size.timeBlockTitleMinHeight ? TW.Size.calloutHitSpace : 0)
        .padding(.horizontal, 2)
        .frame(width: place.width)
        .opacity(isActiveLayer(item) ? 1 : 0.85)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.22) { if !item.planned && item.runningStart == nil { editing = item.id } }
        .highPriorityGesture(moveGesture(item), including: isEditing && !item.planned && item.runningStart == nil ? .all : .subviews)
        .overlay(alignment: .top) {
            if isEditing {
                handle(color: item.color, onColor: item.onColor)
                    .offset(y: -TW.Size.timeHandleHit / 2)
                    .highPriorityGesture(dragGesture(item, movesStart: true))
            }
        }
        .overlay(alignment: .bottom) {
            if isEditing {
                handle(color: item.color, onColor: item.onColor)
                    .offset(y: TW.Size.timeHandleHit / 2)
                    .highPriorityGesture(dragGesture(item, movesStart: false))
            }
        }
        .onTapGesture(perform: openList)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(recorded ? "\(item.title), \(meta)" :
            "\(item.title), \(meta), \(TWFormat.clock(item.start)) bis \(TWFormat.clock(item.end)), nicht zusammenhängend")
        .accessibilityAddTraits(.isButton)
        .offset(x: place.x + (isEditing ? dragX : 0), y: top)
        .zIndex(isEditing ? 2 : (isActiveLayer(item) ? 1 : 0))
    }

    private func mergedSummary(_ list: MergedList) -> some View {
        let item = list.item
        // Immer aus den aktuellen Daten lesen: `item` stammt vom Öffnen und kann gelöschte Abschnitte enthalten.
        let isInRange = { (date: Date) in date >= item.start && date <= item.end }
        let segments = item.planned ? [] : entries
            .filter { $0.task?.persistentModelID == list.taskID && isInRange($0.start) }
            .sorted { $0.start < $1.start }
        let planIDs = Set(item.plannedSegments.map(\.persistentModelID))
        let plans = timeboxes.filter { planIDs.contains($0.persistentModelID) }.sorted { $0.start < $1.start }
        let runningStart = item.planned || timer.task?.persistentModelID != list.taskID
            ? nil : timer.segmentStart.flatMap { isInRange($0) ? $0 : nil }
        let recorded = segments.reduce(0) { $0 + TWFormat.span(from: $1.start, to: $1.end) }
            + (runningStart.map { TWFormat.span(from: $0, to: .now) } ?? 0)
        let count = segments.count + (runningStart == nil ? 0 : 1)
        return VStack(alignment: .leading, spacing: TW.Space.m) {
            HStack(alignment: .top, spacing: TW.Space.s) {
                Capsule().fill(item.color).frame(width: 4)
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    Text(item.title).font(.twSection).lineLimit(2)
                    Text(item.planned ? "\(plans.count) geplante Abschnitte" : "\(TWFormat.duration(recorded)) erfasst · \(count) \(count == 1 ? "Abschnitt" : "Abschnitte")")
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    if let quest = item.quest { QuestChip(name: quest.compactName, color: quest.color) }
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: TW.Space.xs) {
                if let runningStart {
                    HStack {
                        Text("\(TWFormat.clock(runningStart)) – jetzt").monospacedDigit()
                        Spacer()
                        Text("Timer läuft").foregroundStyle(Color.twTextSecondary)
                    }
                    .font(.twMeta)
                    .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xs)
                    .background(item.color.opacity(TW.Size.entryTint), in: RoundedRectangle.tw(TW.Radius.block))
                }
                ForEach(plans) { plan in
                    Button {
                        mergedList = nil
                        detailBlock = CalendarBlock(id: plan.persistentModelID, start: plan.start, end: plan.end,
                                                    title: item.title, color: item.color, onColor: item.onColor,
                                                    done: item.done, quest: item.quest, entry: nil, timebox: plan)
                    } label: {
                        HStack {
                            Text("\(TWFormat.clock(plan.start))–\(TWFormat.clock(plan.end))")
                                .font(.twMeta.weight(.semibold)).monospacedDigit()
                            Spacer()
                            Image(systemName: Icon.edit)
                        }
                        .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xs)
                        .background(item.color.opacity(TW.Size.entryTint), in: RoundedRectangle.tw(TW.Radius.block))
                        .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.block))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Geplanten Abschnitt bearbeiten")
                }
                ForEach(segments) { entry in
                    HStack(spacing: TW.Space.s) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(TWFormat.clock(entry.start))–\(TWFormat.clock(entry.end))")
                                .font(.twMeta.weight(.semibold)).monospacedDigit()
                            Text(TWFormat.duration(TWFormat.span(from: entry.start, to: entry.end)))
                                .font(.twCaption).foregroundStyle(Color.twTextSecondary)
                        }
                        Spacer(minLength: TW.Space.m)
                        Button { mergedList = nil; detailBlock = makeBlock(entry) } label: {
                            Image(systemName: Icon.edit).frame(width: 36, height: 36).contentShape(Rectangle())
                                .twHoverHighlight(in: Circle())
                        }
                        .accessibilityLabel("Abschnitt bearbeiten")
                        Button(role: .destructive) {
                            if count == 1 { mergedList = nil }
                            TaskActions.deleteEntry(entry, context: context, toasts: toasts)
                        } label: {
                            Image(systemName: Icon.delete).frame(width: 36, height: 36).contentShape(Rectangle())
                                .twHoverHighlight(in: Circle())
                        }
                        .accessibilityLabel("Abschnitt löschen")
                    }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xxs)
                    .background(item.color.opacity(TW.Size.entryTint), in: RoundedRectangle.tw(TW.Radius.block))
                }
            }
            .scrollsWhenTooTall()
        }
        .padding(TW.Space.m)
        .frame(width: 280, alignment: .leading)
        #if os(iOS)
        // Auf dem iPhone sonst ein leeres, zu kleines Sheet: als skaliertes Fenster aufpoppen lassen.
        .presentationCompactAdaptation(.popover)
        #endif
    }

    /// Mac: Fenster seitlich neben dem Block. iPhone: darüber oder darunter, seitlich ist der Platz zu schmal.
    private var mergedArrowEdge: Edge {
        #if os(macOS)
        .trailing
        #else
        .bottom
        #endif
    }

    private func tapped(_ item: CalendarBlock) {
        #if os(macOS)
        open(item)
        #else
        // iPhone: Antippen bearbeitet direkt, erst Halten startet das Ändern der Zeit.
        detailBlock = item
        #endif
    }

    private func singleBlock(_ item: CalendarBlock) -> some View {
        let isEditing = editing == item.id
        let showHandles = isEditing || hoveredID == item.id
        let start = isEditing ? draft?.start ?? item.start : item.start
        let end = isEditing ? draft?.end ?? item.end : item.end
        let color = item.color
        let targetDay = isEditing && dayShift != 0 ? Self.shifted(day, by: dayShift) : nil
        let kindName = item.planned ? (item.isPlanTask ? "Plan" : "Timebox") : "Eintrag"
        let place = lane(for: item)
        let missed = item.timebox?.isMissed(now: .now) == true
        let look: PlanLook = item.isPlanTask ? (missed ? .missed : .planned) : .none
        let meta: String? = item.isPlanTask
            ? (missed ? "geplant · nicht erfasst" : "\(TWFormat.clock(start))–\(TWFormat.clock(end)) · geplant")
            : nil
        return block(title: item.title, color: color, onColor: item.onColor, start: start, end: end,
                     task: item.task, recorded: item.entry != nil, editing: isEditing, targetDay: targetDay,
                     planned: item.planned && !item.isPlanTask, primary: isActiveLayer(item), look: look, meta: meta,
                     laneWidth: place.width,
                     onCalloutTap: { tapped(item) })
            .frame(width: place.width)
            // Die Ebene des gewählten Modus ist kräftig; erfasste Zeit auf der Quests-Ebene ist bewusst blass.
            .opacity(!item.planned && !isActiveLayer(item) ? 0.85 : 1)
            .contentShape(Rectangle())
            .onTapGesture { tapped(item) }
            .onLongPressGesture(minimumDuration: 0.22) { editing = item.id }
            // Vor den Griffen angehängt, damit deren eigene Gesten Vorrang behalten.
            #if os(macOS)
            // Am Mac lässt sich ein Block gleich ziehen, ohne ihn vorher auszuwählen.
            .highPriorityGesture(moveGesture(item))
            .onHover { hover(item.id, inside: $0) }
            .popover(isPresented: Binding(get: { popoverID == item.id },
                                          set: { if !$0 && popoverID == item.id { popoverID = nil } }),
                     arrowEdge: .trailing) { summary(item) }
            #else
            .highPriorityGesture(moveGesture(item), including: isEditing ? .all : .subviews)
            #endif
            .overlay(alignment: .top) {
                if showHandles {
                    handle(color: color, onColor: item.onColor)
                        .offset(y: -TW.Size.timeHandleHit / 2)
                        .onHover { handleHover(item.id, $0) }
                        .highPriorityGesture(dragGesture(item, movesStart: true))
                }
            }
            .overlay(alignment: .bottom) {
                if showHandles {
                    handle(color: color, onColor: item.onColor)
                        .offset(y: TW.Size.timeHandleHit / 2)
                        .onHover { handleHover(item.id, $0) }
                        .highPriorityGesture(dragGesture(item, movesStart: false))
                }
            }
            #if os(iOS)
            .overlay(alignment: .bottomTrailing) {
                // Langes Drücken zeigt hier die Griffe, deshalb „Löschen“ als Knopf statt Kontextmenü.
                if isEditing && y(end) - y(start) >= TW.Size.timeBlockTitleMinHeight * 2 {
                    if missed {
                        Menu {
                            missedActions(item)
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.twCaption)
                                .frame(width: 26, height: 26)
                        }
                        .accessibilityLabel("Verpasster Plan: Aktionen")
                    } else {
                        Button(role: .destructive) { delete(item) } label: {
                            Image(systemName: Icon.delete).font(.twCaption)
                                .frame(width: 26, height: 26)
                                .twHoverHighlight(in: Circle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(kindName) löschen")
                    }
                }
            }
            #endif
            #if os(macOS)
            .contextMenu {
                Button("Bearbeiten …", systemImage: Icon.edit) { detailBlock = item }
                if missed { missedActions(item) }
                Button("\(kindName) löschen", systemImage: Icon.delete, role: .destructive) { delete(item) }
            }
            #endif
            .accessibilityAction(named: "Bearbeiten") { detailBlock = item }
            .accessibilityAction(named: "\(kindName) löschen") { delete(item) }
            .offset(x: place.x + (isEditing ? dragX : 0), y: y(start))
            .zIndex(isEditing ? 2 : (isActiveLayer(item) ? 1 : 0))
    }

    /// Mac: kleine Übersicht beim Daraufzeigen, bleibt offen, solange der Zeiger auf Block oder Übersicht ist.
    private func hover(_ id: PersistentIdentifier, inside: Bool) {
        hoverTask?.cancel()
        if inside && draft == nil { hoveredID = id }
        hoverTask = Task {
            try? await Task.sleep(for: .milliseconds(inside ? 350 : 250))
            guard !Task.isCancelled else { return }
            popoverID = inside ? (draft == nil && mergedList == nil ? id : nil) : nil
            if !inside { hoveredID = nil }
        }
    }

    /// Zeiger auf einem Griff oder in der Übersicht zählt noch als „auf dem Block“.
    private func handleHover(_ id: PersistentIdentifier, _ inside: Bool) {
        if inside {
            hoverTask?.cancel()
            hoveredID = id
        } else {
            hover(id, inside: false)
        }
    }

    #if os(macOS)
    /// Klick: Aufgabe öffnet die Aufgabenansicht, Timebox die Quest.
    private func open(_ item: CalendarBlock) {
        popoverID = nil
        if let task = item.task {
            taskSheet = task
        } else if let quest = item.quest {
            app.section = .quests
            app.questPath = [quest]
        }
    }
    #endif

    private func summary(_ item: CalendarBlock) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            Text(item.title).font(.twSection)
            if let quest = item.quest {
                QuestChip(name: quest.compactName, color: quest.color)
            } else {
                Text("Sonstiges").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            Text("\(TWFormat.clock(item.start))–\(TWFormat.clock(item.end)) · \(TWFormat.duration(TWFormat.span(from: item.start, to: item.end)))")
                .font(.twMeta).monospacedDigit()
            Text(item.isPlanTask ? "Geplant" : item.planned ? "Timebox (geplant)" : item.done ? "Erfasst · Aufgabe erledigt" : "Erfasst")
                .font(.twCaption).foregroundStyle(Color.twTextSecondary)
            HStack {
                Button("Bearbeiten …", systemImage: Icon.edit) { popoverID = nil; detailBlock = item }
                    .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                Button("Löschen", systemImage: Icon.delete, role: .destructive) { popoverID = nil; delete(item) }
                    .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
            }
            .buttonStyle(.bordered)
        }
        .padding(TW.Space.m)
        .frame(minWidth: 240, alignment: .leading)
        .onHover { handleHover(item.id, $0) }
    }

    /// Mittige Ziehgriffe wie am Mac; oben verschiebt den Anfang, unten das Ende.
    @ViewBuilder
    private func handle(color: Color, onColor: Color) -> some View {
        Image(systemName: "ellipsis")
            .font(.twCaption.weight(.bold))
            .foregroundStyle(onColor)
            .frame(width: 28, height: 14)
            .background(color, in: Capsule())
            .frame(width: TW.Size.timeHandleHit, height: TW.Size.timeHandleHit)
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityHidden(true)
    }

    /// Zieht Anfang oder Ende in 15-Minuten-Schritten; mindestens 15 Minuten bleiben stehen.
    private func dragGesture(_ item: CalendarBlock, movesStart: Bool) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let delta = TimeInterval(value.translation.height / hourHeight * 3600)
                editing = item.id
                movingSegments = false
                if movesStart {
                    let start = min(max(snapped(item.start + delta), dayStart), item.end - Self.step)
                    draft = DateInterval(start: start, end: item.end)
                } else {
                    let end = max(min(snapped(item.end + delta), upperBound(item)), item.start + Self.step)
                    draft = DateInterval(start: item.start, end: end)
                }
            }
            .onEnded { _ in
                if let draft { update(item, start: draft.start, end: draft.end) }
                draft = nil
                movingSegments = false
                #if os(macOS)
                editing = nil
                #endif
            }
    }

    /// Verschiebt den ganzen Block in 15-Minuten-Schritten, die Dauer bleibt gleich.
    /// Seitlich gezogen landet er beim Loslassen auf einem anderen Tag (nur mit onMoveToDay).
    private func moveGesture(_ item: CalendarBlock) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let length = item.end.timeIntervalSince(item.start)
                let delta = TimeInterval(value.translation.height / hourHeight * 3600)
                let latestStart = max(upperBound(item) - length, dayStart)
                let start = min(max(snapped(item.start + delta), dayStart), latestStart)
                draft = DateInterval(start: start, duration: length)
                editing = item.id
                movingSegments = item.isMerged
                popoverID = nil
                if onMoveToDay != nil { dragX = value.translation.width }
            }
            .onEnded { _ in
                let shift = dayShift
                if let draft {
                    update(item, start: Self.shifted(draft.start, by: shift), end: Self.shifted(draft.end, by: shift), moveSegments: item.isMerged)
                }
                draft = nil
                movingSegments = false
                dragX = 0
                #if os(macOS)
                editing = nil
                #endif
                if shift != 0 {
                    editing = nil
                    onMoveToDay?(Self.shifted(day, by: shift))
                }
            }
    }

    /// Speichert neue Zeiten; der Undo-Toast stellt die alten wieder her (wie „Zeit aktualisiert“ in Quest).
    private func update(_ item: CalendarBlock, start: Date, end: Date, moveSegments: Bool = false) {
        guard start != item.start || end != item.end else { return }
        let (oldStart, oldEnd) = (item.start, item.end)
        let oldSegments = item.segments.map { ($0, $0.start, $0.end) }
        if !item.segments.isEmpty {
            if moveSegments {
                let delta = start.timeIntervalSince(item.start)
                for segment in item.segments {
                    segment.start = segment.start.addingTimeInterval(delta)
                    segment.end = segment.end.addingTimeInterval(delta)
                }
            } else {
                item.segments.first?.start = start
                item.segments.last?.end = end
            }
        } else {
            item.set(start: start, end: end)
        }
        toasts.show(item.planned ? "Timebox aktualisiert" : "Zeit aktualisiert") {
            if oldSegments.isEmpty {
                item.set(start: oldStart, end: oldEnd)
            } else {
                for (segment, oldStart, oldEnd) in oldSegments {
                    segment.start = oldStart
                    segment.end = oldEnd
                }
            }
        }
    }

    private static func shifted(_ date: Date, by days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    private func snapped(_ date: Date) -> Date {
        let steps = (date.timeIntervalSince(dayStart) / Self.step).rounded()
        return dayStart.addingTimeInterval(steps * Self.step)
    }

    private func block(title: String, color: Color, onColor: Color = .twOnAccent, start: Date, end: Date,
                       task: TaskItem? = nil, recorded: Bool = false,
                       editing: Bool = false, targetDay: Date? = nil, planned: Bool = false,
                       primary: Bool = true, look: PlanLook = .none, meta: String? = nil,
                       laneWidth: CGFloat? = nil, onCalloutTap: (() -> Void)? = nil) -> some View {
        let height = max(TW.Size.timeBlockMinHeight, y(end) - y(start))
        let roomy = height >= TW.Size.timeBlockTitleMinHeight * 2
        let compact = laneWidth.map { $0 < TW.Size.compactBlockWidth } ?? false
        let narrow = laneWidth.map { $0 < TW.Size.calendarDayWidth } ?? false
        let stacked = narrow && roomy && task != nil
        let textHeight = height - (stacked ? TW.Size.timeBlockTitleMinHeight : 0)
        let duration = TWFormat.duration(TWFormat.span(from: start, to: end))
        let lineHeight = TW.Size.timeBlockTitleMinHeight - TW.Size.timeBlockInset
        let inline = recorded && textHeight < lineHeight * 2
        let twoLines = recorded ? textHeight >= lineHeight * 3 : roomy
        let titleText = Text(title).strikethrough(task?.isDone == true || look == .missed, color: .twTextSecondary)
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: TW.Size.timeBlockInset))
        // Timebox auf der Quests-Ebene: volle Farbe; sonst Tint mit normaler Schrift.
        let strong = planned && primary
        let titleColor = strong && look == .none ? onColor
            : (task?.isDone == true || look == .missed ? Color.twTextSecondary : Color.twTextPrimary)
        let symbolColor = strong && look == .none ? onColor : color
        return layout {
            if let task, height >= TW.Size.timeBlockTitleMinHeight {
                Button {
                    TaskActions.toggleDone(task, timer: timer, toasts: toasts, preserveFuturePlan: true)
                } label: {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(compact ? .twMeta.weight(.semibold) : .twBody.weight(.semibold))
                        .foregroundStyle(strong && look == .none ? onColor : (task.isDone ? Color.twSuccess : color))
                        .frame(width: compact ? TW.Size.check : TW.Size.timeBlockControlWidth,
                               height: stacked ? TW.Size.timeBlockTitleMinHeight : height)
                        .contentShape(Rectangle())
                }
                .twPlainButtonStyle()
                .twCheckboxPointer()
                .accessibilityLabel(task.isDone ? "Als offen markieren" : "Erledigt")
            }
            if height >= TW.Size.timeBlockTitleMinHeight {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: TW.Size.timeBlockInset) {
                        if planned { Image(systemName: "flag.fill").font(.system(size: 9)).foregroundStyle(symbolColor) }
                        (inline ? Text("\(duration) · \(titleText)") : titleText)
                            .lineLimit(twoLines && !editing ? 2 : 1)
                            .minimumScaleFactor(compact ? 0.82 : 0.9)
                    }
                    #if os(iOS)
                    .font(compact ? .twCaption : .twMeta)
                    #else
                    .font(.twCaption)
                    #endif
                    .foregroundStyle(titleColor)
                    .layoutPriority(1)
                    // Bei Auswahl zeigen die Zeitmarken die Uhrzeit; hier nur der Zieltag beim seitlichen Ziehen.
                    if let targetDay {
                        Text(targetDay.formatted(.dateTime.weekday(.abbreviated).day()))
                            .font(.twCaption.weight(.semibold))
                            .foregroundStyle(symbolColor)
                    } else if recorded {
                        if !inline {
                            Text(duration).font(.twCaption).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.82)
                                .foregroundStyle(Color.twTextSecondary)
                        }
                    } else if !editing && !narrow && (meta != nil ? roomy : height >= TW.Size.timeBlockTitleMinHeight * 3) {
                        ViewThatFits(in: .horizontal) {
                            if let meta { Text(meta) }
                            Text("\(TWFormat.clock(start))–\(TWFormat.clock(end))")
                            Text(TWFormat.clock(start))
                        }
                        .font(.twCaption).monospacedDigit()
                        .lineLimit(1)
                        .foregroundStyle(strong && look == .none ? onColor : Color.twTextSecondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.vertical, TW.Size.timeBlockInset)
            }
        }
        .padding(.leading, TW.Size.blockStripe + TW.Size.timeBlockInset)
        .padding(.trailing, recorded && !stacked ? RecordingDot.clearance : TW.Space.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .top)
        .background { BlockSurface(color: color, planned: planned, isPrimary: primary, look: look) }
        .overlay {
            if editing {
                RoundedRectangle.tw(TW.Radius.block).stroke(Color.twTextPrimary, lineWidth: 2)
            }
        }
        .clipShape(RoundedRectangle.tw(TW.Radius.block))
        .overlay(alignment: .topTrailing) {
            if recorded && height >= TW.Size.timeBlockTitleMinHeight {
                RecordingDot().padding(TW.Space.dot)
            }
        }
        .overlay(alignment: .topLeading) {
            if !editing && height < TW.Size.timeBlockTitleMinHeight {
                BlockCallout(title: recorded ? "\(duration) · \(title)" : task == nil ? title : "Geplant · \(title)",
                             color: color, maxWidth: laneWidth.map { $0 - 4 },
                             task: task, recorded: recorded, onTap: onCalloutTap)
                    .offset(y: height)
            }
        }
        // Das Etikett liegt unter dem Block: Platz in den Rahmen aufnehmen, sonst erreicht es kein Tippen.
        .padding(.bottom, !editing && height < TW.Size.timeBlockTitleMinHeight ? TW.Size.calloutHitSpace : 0)
        .padding(.horizontal, TW.Size.timeBlockInset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(recorded ? "\(title), \(duration) erfasst" :
            "\(planned ? "Timebox " : look == .planned ? "Geplant " : look == .missed ? "Verpasst, nicht erfasst " : "")\(title), \(TWFormat.clock(start)) bis \(TWFormat.clock(end))")
    }

    private func nowLine(at date: Date) -> some View {
        HStack(spacing: 0) {
            if nowLabelInGutter {
                // iPhone: Uhrzeit-Kapsel links der Linie, in der Stundenspalte.
                Text(TWFormat.clock(date))
                    .font(.twCaption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(Color.twOnAccent)
                    // Immer einzeilig: bei großer Schrift lieber verkleinern als umbrechen („11:5“ / „5“).
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.horizontal, 4)
                    .background(Color.twAccent, in: Capsule())
                    .frame(width: TW.Size.hourLabelWidth, alignment: .leading)
                    .padding(.leading, -TW.Size.hourLabelWidth)
            }
            Circle().fill(Color.twAccent).frame(width: TW.Size.nowDot, height: TW.Size.nowDot)
            Rectangle().fill(Color.twAccent).frame(height: 1.5)
        }
        .offset(y: y(date) - TW.Size.nowDot / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Aktionen für einen verpassten Plan-Block: Zeit übernehmen, auf morgen, löschen.
    @ViewBuilder
    private func missedActions(_ item: CalendarBlock) -> some View {
        Button("Zeit übernehmen", systemImage: "clock.badge.checkmark") { takeOver(item) }
        Button("Auf morgen", systemImage: "arrow.right.circle") { moveToTomorrow(item) }
        Button("Löschen", systemImage: Icon.delete, role: .destructive) { delete(item) }
    }

    /// Macht aus dem Plan-Block erfasste Zeit (höchstens bis jetzt); die Aufgabe bleibt offen.
    private func takeOver(_ item: CalendarBlock) {
        guard let plan = item.timebox, let task = plan.task else { return }
        editing = nil
        let (start, end, quest) = (plan.start, plan.end, plan.quest)
        let entry = TimeEntry(start: start, end: min(end, .now), isPomodoro: false)
        context.insert(entry)
        entry.task = task
        context.delete(plan)
        toasts.show("Zeit für „\(task.title)“ übernommen") {
            context.delete(entry)
            let plan = Timebox(start: start, end: end, quest: quest)
            context.insert(plan)
            plan.task = task
        }
    }

    /// Verschiebt den Plan-Block auf morgen, gleiche Uhrzeit.
    private func moveToTomorrow(_ item: CalendarBlock) {
        guard let plan = item.timebox else { return }
        editing = nil
        let (oldStart, oldEnd) = (plan.start, plan.end)
        let oldDay = plan.task?.day
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: oldStart),
                                                    to: Day.adding(1)).day ?? 1
        plan.start = Self.shifted(oldStart, by: days)
        plan.end = plan.start.addingTimeInterval(oldEnd.timeIntervalSince(oldStart))
        if let task = plan.task { task.day = Day.label(for: plan.start) }
        toasts.show("Auf morgen verschoben") {
            plan.start = oldStart
            plan.end = oldEnd
            plan.task?.day = oldDay
        }
    }

    private func delete(_ item: CalendarBlock) {
        if editing == item.id { editing = nil }
        if let entry = item.entry {
            TaskActions.deleteEntry(entry, context: context, toasts: toasts)
        } else if let timebox = item.timebox {
            TaskActions.deleteTimebox(timebox, context: context, toasts: toasts)
        }
    }
}

/// Fläche eines Blocks im Raster. Timebox (Plan): auf der Quests-Ebene volle Quest-Farbe, sonst Tint.
/// Erfasste Zeit: Tint, auf der Quests-Ebene als Hintergrund (Deckkraft setzt der Aufrufer).
struct BlockSurface: View {
    let color: Color
    let planned: Bool
    let isPrimary: Bool
    var look: PlanLook = .none

    var body: some View {
        let strong = planned && isPrimary
        ZStack(alignment: .leading) {
            Group {
                switch look {
                case .planned: Color.twSurface1
                case .missed: Color.clear
                case .none:
                    if strong { color }
                    else {
                        Color.twSurface1
                        if planned { color.opacity(TW.Size.timeboxGhost) }
                        else { color.opacity(TW.Size.entryTint) }
                    }
                }
            }
            switch look {
            case .planned: DashedStripe(color: color).frame(width: TW.Size.blockStripe)
            case .missed: DashedStripe(color: Color.twTextSecondary.opacity(0.6)).frame(width: TW.Size.blockStripe)
            case .none:
                Rectangle()
                    .fill(strong ? Color.white.opacity(0.45) : color)
                    .opacity(planned && !isPrimary ? 0.55 : 1)
                    .frame(width: TW.Size.blockStripe)
            }
        }
        .clipShape(RoundedRectangle.tw(TW.Radius.block))
        .overlay {
            switch look {
            case .planned: RoundedRectangle.tw(TW.Radius.block).strokeBorder(color.opacity(0.85), lineWidth: 1.5)
            case .missed: RoundedRectangle.tw(TW.Radius.block).strokeBorder(Color.twHairline, lineWidth: 1.5)
            case .none: EmptyView()
            }
        }
    }
}

/// Aussehen eines Aufgaben-Blocks im Plan: geplant (Umriss, gestrichelter Balken) oder verpasst (grau, durchgestrichen).
enum PlanLook { case none, planned, missed }

/// Gestrichelter Balken (5 an, 4 aus) am linken Rand eines Plan-Blocks.
struct DashedStripe: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: min(5, size.height - y))), with: .color(color))
                y += 9
            }
        }
    }
}

/// Schraffur in den Lücken eines zusammengefassten Blocks (zwischen den erfassten Abschnitten).
struct MergedGapHatch: View {
    let color: Color
    /// Erfasste Abschnitte (Oberkante und Höhe relativ zum Block), nach Beginn sortiert.
    let segments: [(y: CGFloat, h: CGFloat)]

    var body: some View {
        Canvas { ctx, size in
            var gaps: [CGRect] = []
            var cursor: CGFloat = 0
            for s in segments {
                if s.y > cursor { gaps.append(CGRect(x: 0, y: cursor, width: size.width, height: s.y - cursor)) }
                cursor = max(cursor, s.y + s.h)
            }
            if cursor < size.height { gaps.append(CGRect(x: 0, y: cursor, width: size.width, height: size.height - cursor)) }
            for gap in gaps {
                ctx.fill(Path(gap), with: .color(color.opacity(0.05)))
                var layer = ctx
                layer.clip(to: Path(gap))
                var lines = Path()
                var x = gap.minX - gap.height
                while x < gap.maxX {
                    lines.move(to: CGPoint(x: x, y: gap.maxY))
                    lines.addLine(to: CGPoint(x: x + gap.height, y: gap.minY))
                    x += 7
                }
                layer.stroke(lines, with: .color(color.opacity(0.28)), lineWidth: 1)
            }
        }
    }
}

private struct RecordingDot: View {
    static let clearance = TW.Size.chipDot + TW.Space.dot + TW.Space.xxs

    var body: some View {
        Circle().fill(Color.twDanger)
            .frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Beschriftung eines Blocks, der für seinen Titel zu niedrig ist (weit herausgezoomt oder sehr kurz):
/// kleines Etikett, das unten am Block hängt und über einen Farbstrich mit ihm verbunden ist.
struct BlockCallout: View {
    let title: String
    let color: Color
    var maxWidth: CGFloat? = nil
    var task: TaskItem? = nil
    var recorded = false
    /// Das Etikett hängt außerhalb des Blocks und gehört nicht zu dessen Tippfläche: eigene Aktion nötig.
    var onTap: (() -> Void)? = nil
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        HStack(spacing: TW.Space.xxs) {
            Capsule().fill(color).frame(width: 3, height: 10)
            if let task {
                Button {
                    TaskActions.toggleDone(task, timer: timer, toasts: toasts, preserveFuturePlan: true)
                } label: {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(task.isDone ? Color.twSuccess : color)
                }
                .twPlainButtonStyle()
                .twCheckboxPointer()
                .accessibilityLabel(task.isDone ? "Als offen markieren" : "Erledigt")
            }
            Text(title).font(.twCaption).lineLimit(1).minimumScaleFactor(0.82)
                .foregroundStyle(Color.twTextPrimary)
                .onTapGesture { onTap?() }
            if recorded { RecordingDot() }
        }
        .padding(.horizontal, TW.Space.xs).padding(.vertical, 1)
        .background(Color.twSurface1, in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.5), lineWidth: 1))
        .overlay(alignment: .topLeading) {
            // Verbindung zum Block: kurzer Strich vom Blockrand zum Etikett.
            Rectangle().fill(color).frame(width: 1.5, height: 3).offset(x: TW.Space.xs + 0.75, y: -3)
        }
        .frame(maxWidth: maxWidth, alignment: .leading)
        .padding(.top, 3)
        .contentShape(Rectangle())
        .accessibilityHidden(onTap == nil)
    }
}

/// Gerätetermin: nur lesend, gestrichelter Rahmen in Kalenderfarbe.
struct DeviceBlockSurface: View {
    let color: Color

    var body: some View {
        RoundedRectangle.tw(TW.Radius.block)
            .fill(Color.twSurface1)
            .overlay {
                RoundedRectangle.tw(TW.Radius.block).fill(color.opacity(TW.Size.deviceFill))
            }
            .overlay {
                RoundedRectangle.tw(TW.Radius.block)
                    .strokeBorder(color.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
            .clipShape(RoundedRectangle.tw(TW.Radius.block))
    }
}

/// Liest die Fingerposition getrennt von der Zeitachse, damit beim Ziehen nur dieser Versatz neu berechnet wird.
private struct FollowsFinger: ViewModifier {
    let y: () -> CGFloat
    func body(content: Content) -> some View { content.offset(y: y()) }
}

@Observable private final class HoldPosition { var y: CGFloat = 0 }

private extension View {
    /// Passt der Inhalt nicht in die Höhe, wird er scrollbar, statt oben und unten abgeschnitten zu werden.
    func scrollsWhenTooTall() -> some View {
        ViewThatFits(in: .vertical) {
            self
            ScrollView { self }
        }
    }
}

#if os(iOS)
/// Blendet die Karte am Finger aus, solange der Block auf der Zeitachse ihm folgt; sonst verdeckt sie Titel und Uhrzeit.
/// SwiftUI gibt die Ziehsitzung nicht heraus, deshalb schaut eine eigene Interaktion am ScrollView nur zu und lehnt jeden Drop ab.
private struct DragCardHider: UIViewRepresentable {
    let isHidden: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.isHidden = isHidden
        DispatchQueue.main.async {
            var ancestor = view.superview
            while let current = ancestor, !(current is UIScrollView) { ancestor = current.superview }
            context.coordinator.attach(to: ancestor)
        }
    }
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.attach(to: nil) }

    final class Coordinator: NSObject, UIDropInteractionDelegate {
        var isHidden = false { didSet { if isHidden != oldValue { apply() } } }
        private weak var host: UIView?
        private weak var item: UIDragItem?
        private var original: (() -> UIDragPreview?)?
        private lazy var interaction = UIDropInteraction(delegate: self)

        func attach(to view: UIView?) {
            guard host !== view else { return }
            host?.removeInteraction(interaction)
            host = view
            view?.addInteraction(interaction)
        }

        func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
            if let current = session.localDragSession?.items.first, current !== item {
                item = current
                original = current.previewProvider
                apply()
            }
            return false
        }

        private func apply() {
            guard let item else { return }
            item.previewProvider = isHidden ? {
                let parameters = UIDragPreviewParameters()
                parameters.backgroundColor = .clear
                parameters.shadowPath = UIBezierPath()
                return UIDragPreview(view: UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1)), parameters: parameters)
            } : original
        }
    }
}

/// Die native Haltegeste beobachtet das Raster, ohne die Scroll- oder Pinchgeste zu ersetzen.
/// Erst wenn sie greift, scrollt der Finger nicht mehr mit; am oberen und unteren Rand läuft die Zeitachse dann von selbst weiter.
private struct TimelineHoldGesture: UIViewRepresentable {
    let canBegin: (CGPoint) -> Bool
    let action: (UIGestureRecognizer.State, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.action = action
        context.coordinator.canBegin = canBegin
        DispatchQueue.main.async {
            var ancestor = view.superview
            while let current = ancestor, !(current is UIScrollView) { ancestor = current.superview }
            context.coordinator.attach(to: ancestor as? UIScrollView, grid: view)
        }
    }
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.attach(to: nil, grid: nil)
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var action: ((UIGestureRecognizer.State, CGFloat) -> Void)?
        var canBegin: ((CGPoint) -> Bool)?
        private weak var scrollView: UIScrollView?
        private weak var grid: UIView?
        private var recognizer: UILongPressGestureRecognizer?
        private var edgeScroll: CADisplayLink?
        private var startY: CGFloat = 0

        func attach(to scroll: UIScrollView?, grid: UIView?) {
            self.grid = grid
            guard scrollView !== scroll else { return }
            stopEdgeScroll()
            if let recognizer { scrollView?.removeGestureRecognizer(recognizer) }
            scrollView = scroll
            guard let scroll else { recognizer = nil; return }
            let gesture = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            gesture.minimumPressDuration = 0.4
            gesture.cancelsTouchesInView = false
            gesture.delegate = self
            scroll.addGestureRecognizer(gesture)
            recognizer = gesture
        }
        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            guard let grid else { return stopEdgeScroll() }
            switch gesture.state {
            case .began:
                // Kurz aus und wieder an: Das Scrollen verliert genau diese Berührung.
                if let pan = scrollView?.panGestureRecognizer, pan.isEnabled {
                    pan.isEnabled = false
                    pan.isEnabled = true
                }
                startY = gesture.location(in: scrollView?.superview).y
                stopEdgeScroll()
                edgeScroll = CADisplayLink(target: self, selector: #selector(scrollAtEdge))
                edgeScroll?.add(to: .main, forMode: .common)
            case .ended, .cancelled, .failed: stopEdgeScroll()
            default: break
            }
            action?(gesture.state, gesture.location(in: grid).y)
        }
        private func stopEdgeScroll() {
            edgeScroll?.invalidate()
            edgeScroll = nil
        }
        /// Zonen von 56 pt wie beim Ziehen aus der Ablage; erst nach einer Bewegung, damit Halten am Rand nicht gleich scrollt.
        @objc private func scrollAtEdge() {
            guard let scroll = scrollView, let grid, let recognizer else { return stopEdgeScroll() }
            guard abs(recognizer.location(in: scroll.superview).y - startY) > 10 else { return }
            let zone: CGFloat = 56
            let visible = scroll.bounds.inset(by: scroll.adjustedContentInset)
            let y = recognizer.location(in: scroll).y
            var delta: CGFloat = 0
            if y < visible.minY + zone { delta = -min(1, (visible.minY + zone - y) / zone) * 8 }
            else if y > visible.maxY - zone { delta = min(1, (y - visible.maxY + zone) / zone) * 8 }
            let top = -scroll.adjustedContentInset.top
            let bottom = max(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
            let target = min(max(top, scroll.contentOffset.y + delta), bottom)
            guard delta != 0, target != scroll.contentOffset.y else { return }
            scroll.contentOffset.y = target
            action?(.changed, recognizer.location(in: grid).y)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let grid else { return false }
            let point = touch.location(in: grid)
            return grid.bounds.contains(point) && (canBegin?(point) ?? false)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}
#endif
