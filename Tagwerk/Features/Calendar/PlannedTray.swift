import SwiftUI

/// Geplant-Ablage im Kalender (Aufgaben-Ebene): geplante Aufgaben des gewählten Tages als Karten zum Ziehen auf die Uhrzeit.
/// Chip links über der Tab-Leiste bzw. unten im Zeitbereich (Zustand zu), offene Ablage darüber, beim Ziehen schrumpft sie zum blassen Chip.
/// Die Ansichten stehen in `ControlLayer` (schiebt die Zeitachse über die untere Safe-Area-Leiste nach oben, kein Überlappen).
enum PlannedTray { case closed, open, dragging }

@MainActor @Observable final class PlannedTrayModel {
    var state: PlannedTray = .closed
    /// Wer die Ablage gerade nutzt: Kalender („Geplant“, Ziel Uhrzeit) oder Plan auf dem iPhone („Irgendwann“, Ziel Tag).
    var title = "Geplant"
    var hint = "Auf die Uhrzeit ziehen"
    /// Nur der Kalender meldet die Position beim Ziehen; im Plan gibt es keinen Abbruch-Weg 1, ein Tipp auf den Chip öffnet wieder.
    var tracksHover = true
    /// Geplante Aufgaben des gewählten Tages; leer = keine Ablage. Setzt `CalendarView`.
    var tasks: [TaskItem] = []
    var draggedTaskID: UUID?
    /// Vorschau auf der Zeitachse (15-Minuten-Raster) und ob dort abgelegt werden darf (Zukunft = Plan-Block, sonst erfasste Zeit).
    var hoverStart: Date?
    var hoverIsValid = true
    /// Fingerposition relativ zum sichtbaren Ausschnitt der Zeitachse (für das Auto-Scrollen).
    var hoverScreenY: CGFloat?
    var scrollOffset: CGFloat = 0
    /// Aktuelle Stundenhöhe der Zeitachse (ändert sich beim Zoomen).
    var hourHeight: CGFloat = TW.Size.hourHeight
    var viewportHeight: CGFloat = 0
    private var hoverDay = Date()
    private var abortTask: Task<Void, Never>?

    /// Abstand oben im Scrollbereich der Zeitachse (Padding in `CalendarView.timeline`).
    static let topInset = TW.Space.xs

    func configure(title: String, hint: String, tracksHover: Bool, tasks: [TaskItem]) {
        self.title = title
        self.hint = hint
        self.tracksHover = tracksHover
        self.tasks = tasks
        if tasks.isEmpty { state = .closed }
    }

    /// Räumt die Ablage, aber nur wenn sie noch dem gehört, der sie freigibt (Tabwechsel: neue Ansicht erscheint vor der alten).
    func release(_ owner: String) {
        guard title == owner else { return }
        tasks = []
        state = .closed
    }

    var isShown: Bool { !tasks.isEmpty }
    var showsChip: Bool { isShown && state != .open }
    var draggedTask: TaskItem? { tasks.first { $0.uid == draggedTaskID } }

    static func minutes(_ task: TaskItem) -> Int { task.estimatedMinutes > 0 ? task.estimatedMinutes : 30 }

    func beginDrag(_ task: TaskItem) {
        draggedTaskID = task.uid
        withAnimation(TW.Motion.morph) { state = .dragging }
        armAbort()
    }

    func updateHover(locationY: CGFloat, day: Date) {
        abortTask?.cancel()
        hoverDay = day
        hoverScreenY = locationY + Self.topInset - scrollOffset
        applyHover(contentY: locationY)
    }

    /// Nach dem Auto-Scrollen: gleiche Fingerposition, neuer Inhalt darunter.
    func refreshHover() {
        guard let screenY = hoverScreenY else { return }
        applyHover(contentY: screenY + scrollOffset - Self.topInset)
    }

    private func applyHover(contentY: CGFloat) {
        let minutes = Int((contentY / hourHeight) * 60 / 15) * 15
        let start = Calendar.current.date(byAdding: .minute, value: max(0, min(minutes, 24 * 60 - 15)),
                                          to: Calendar.current.startOfDay(for: hoverDay)) ?? hoverDay
        hoverStart = start
        hoverIsValid = true
    }

    func exitHover() {
        hoverStart = nil
        hoverScreenY = nil
        armAbort()
    }

    /// Abbruch-Weg 1: SwiftUI meldet kein „Drag abgebrochen“. Ist 600 ms lang kein Ziel unter dem Finger, öffnet sich die Ablage wieder.
    private func armAbort() {
        abortTask?.cancel()
        guard tracksHover else { return }
        abortTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self, state == .dragging, hoverStart == nil else { return }
            finishDrag(reopen: true)
        }
    }

    func finishDrag(reopen: Bool) {
        abortTask?.cancel()
        hoverStart = nil
        hoverScreenY = nil
        draggedTaskID = nil
        withAnimation(TW.Motion.morph) { state = reopen ? .open : .closed }
    }
}

/// Glas-Chip „⌃ Geplant · n“.
struct PlannedTrayChip: View {
    @Bindable var model: PlannedTrayModel

    var body: some View {
        Button { model.draggedTaskID = nil; withAnimation(TW.Motion.morph) { model.state = .open } } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold))
                Text(model.title).font(.system(.subheadline, design: .rounded, weight: .semibold))
                Text("\(model.tasks.count)").font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.twOnAccent)
                    .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                    .background(Color.twAccent, in: Capsule())
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(.horizontal, 12).frame(height: 40)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .twGlass(interactive: true)
        .frame(minHeight: TW.Size.tapTarget)
        .opacity(model.state == .dragging ? 0.55 : 1)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            if value.translation.height < -24 { withAnimation(TW.Motion.morph) { model.state = .open } }
        })
        .accessibilityLabel("\(model.title), \(model.tasks.count) Aufgaben")
        .accessibilityHint("Öffnet die Ablage zum Ziehen")
    }
}

/// Offene Ablage: Griff, Kopfzeile, waagrecht scrollbare Karten.
struct PlannedTrayPanel: View {
    @Bindable var model: PlannedTrayModel
    @Environment(AppState.self) private var app
    @ScaledMetric private var cardHeight: CGFloat = 76
    private static let groupHeaderHeight: CGFloat = 32

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.title).font(.system(.subheadline, design: .rounded, weight: .bold))
                Text("\(model.tasks.count) Aufgaben").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                Spacer(minLength: TW.Space.xs)
                Text(model.hint).font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                Button { withAnimation(TW.Motion.morph) { model.state = .closed } } label: {
                    Image(systemName: "chevron.down").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ablage schließen")
            }
            .padding(.leading, 18).padding(.trailing, 4).frame(height: 42)

            // Je Quest eine Gruppe: Kopf-Chip (Farbe, Name, Anzahl, Chevron) über den Karten, einklappbar.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: TW.Space.m) {
                    ForEach(QuestGroup.groups(model.tasks)) { group in
                        let collapsed = app.isCollapsed(group, scope: model.title)
                        VStack(alignment: .leading, spacing: 6) {
                            QuestGroupHeader(group: group, collapsed: collapsed, chip: true) {
                                withAnimation(TW.Motion.standard) { app.toggleCollapsed(group, scope: model.title) }
                            }
                            .frame(height: Self.groupHeaderHeight)
                            if !collapsed {
                                HStack(spacing: 10) {
                                    ForEach(group.tasks) { task in
                                        PlannedCard(task: task, isSource: model.draggedTaskID == task.uid)
                                            .onDrag {
                                                // Zustandswechsel erst nach Start des Ziehens, sonst verschwindet die Quelle zu früh.
                                                Task { @MainActor in model.beginDrag(task) }
                                                return NSItemProvider(object: task.uid.uuidString as NSString)
                                            } preview: {
                                                PlannedCard(task: task, isSource: false)
                                                    .rotationEffect(.degrees(-2.5)).scaleEffect(1.05)
                                            }
                                            .disabled(task.isDone)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, TW.Space.m)
            }
            .frame(height: cardHeight + Self.groupHeaderHeight + 6).padding(.bottom, 14)
        }
        .twGlass(in: RoundedRectangle.tw(30))
        .overlay(alignment: .top) {
            Capsule().fill(Color.twTextPrimary.opacity(0.28)).frame(width: 36, height: 5).padding(.top, 6)
                .allowsHitTesting(false)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            if value.translation.height > 24 { withAnimation(TW.Motion.morph) { model.state = .closed } }
        })
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Aufgaben einer Quest (nil = ohne Quest) für die einklappbaren Gruppen in Ablage und „Irgendwann“-Spalte.
struct QuestGroup: Identifiable {
    let quest: Quest?
    let tasks: [TaskItem]
    var id: String { quest.map { "\($0.persistentModelID.hashValue)" } ?? "none" }

    /// Quests in ihrer eigenen Reihenfolge, „Ohne Quest“ zuletzt; die Reihenfolge der Aufgaben bleibt erhalten.
    static func groups(_ tasks: [TaskItem]) -> [QuestGroup] {
        let withQuest = Dictionary(grouping: tasks.filter { $0.quest != nil }) { $0.quest!.persistentModelID }
        let quests = withQuest.values.compactMap { $0.first?.quest }.sorted { $0.sortIndex < $1.sortIndex }
        let groups = quests.map { QuestGroup(quest: $0, tasks: withQuest[$0.persistentModelID] ?? []) }
        let rest = tasks.filter { $0.quest == nil }
        return rest.isEmpty ? groups : groups + [QuestGroup(quest: nil, tasks: rest)]
    }
}

/// Kopf einer Quest-Gruppe: Farbpunkt, Name, Anzahl, Chevron. `chip` = Glas-Kapsel in der Ablage, sonst volle Zeile.
struct QuestGroupHeader: View {
    let group: QuestGroup
    let collapsed: Bool
    var chip = false
    let toggle: () -> Void

    var body: some View {
        let name = group.quest?.name ?? "Ohne Quest"
        Button(action: toggle) {
            HStack(spacing: 6) {
                Circle().fill(group.quest?.color.color ?? Color.twTextSecondary).frame(width: 10, height: 10)
                Text(name).font(.system(.footnote, design: .rounded, weight: .semibold)).lineLimit(1)
                Text("\(group.tasks.count)").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                if !chip { Spacer(minLength: 0) }
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(collapsed ? -90 : 0))
                    .foregroundStyle(Color.twTextSecondary)
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(.horizontal, 10).frame(minHeight: 32)
            .background(chip ? Color.twSurface1 : Color.clear, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(group.tasks.count) Aufgaben, \(collapsed ? "eingeklappt" : "ausgeklappt")")
        .accessibilityHint("Ein- oder ausklappen")
    }
}

struct PlannedCard: View {
    let task: TaskItem
    var isSource: Bool

    var body: some View {
        let quest = task.quest?.color.color ?? Color.twTextSecondary
        VStack(alignment: .leading) {
            Text(task.title).font(.twTask).lineLimit(2).strikethrough(task.isDone)
                .foregroundStyle(Color.twTextPrimary)
            Spacer(minLength: 0)
            HStack {
                Text("\(PlannedTrayModel.minutes(task)) Min.").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                Spacer()
                Image(systemName: task.isDone ? "checkmark" : (task.habit != nil ? Icon.habit : "line.3.horizontal"))
                    .font(.footnote.weight(task.habit != nil ? .bold : .regular))
                    .foregroundStyle(task.habit != nil ? quest : Color.twTextSecondary)
            }
        }
        .padding(.vertical, 9).padding(.leading, 16).padding(.trailing, 10)
        .frame(width: 148, height: 76, alignment: .leading)
        .background(task.habit != nil ? quest.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(Color.twSurface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .leading) {
            Rectangle().fill(quest).frame(width: 4)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(isSource || task.habit != nil ? quest : Color.twHairline, lineWidth: isSource || task.habit != nil ? 1.5 : 1))
        .opacity(task.isDone ? 0.6 : (isSource ? 0.28 : 1))
        .accessibilityElement(children: .combine)
    }
}

/// Ablegen auf der Zeitachse mit laufender Vorschau (`dropUpdated` liefert die Position, `dropDestination` nur beim Loslassen).
/// Das Anlegen selbst macht `commit` (bestehende Logik `DayTimeline.drop` mit Toast und Rückgängig).
struct TimelineDropDelegate: DropDelegate {
    let tray: PlannedTrayModel?
    let day: Date
    let commit: (String, CGFloat) -> Bool

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }

    func dropEntered(info: DropInfo) { tray?.updateHover(locationY: info.location.y, day: day) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        tray?.updateHover(locationY: info.location.y, day: day)
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) { tray?.exitHover() }

    func performDrop(info: DropInfo) -> Bool {
        let y = info.location.y
        guard let provider = info.itemProviders(for: [.plainText]).first else {
            tray?.finishDrag(reopen: true)
            return false
        }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            let raw = object as? String
            Task { @MainActor in
                let ok = raw.map { commit($0, y) } ?? false
                tray?.finishDrag(reopen: !ok)
            }
        }
        return true
    }
}
