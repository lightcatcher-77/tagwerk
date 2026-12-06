import SwiftUI
import SwiftData

/// Ablage mit den Reitern Aufgaben · Habits · Quests (Kalender und iPhone-Plan). Zu ist sie ein Glas-Chip „⌃ Ablage · n“,
/// offen dieselbe Glasfläche, größer: Die Ecke links unten bleibt, Reiter und Karten kommen aus dem Chip.
/// Die Ansicht steht als Overlay in `ControlLayer` und überdeckt dann die Zeitachse, statt sie zu verschieben.
enum PlannedTray { case closed, open, dragging }

enum AblageTab: String, CaseIterable {
    case tasks = "Aufgaben", habits = "Habits", quests = "Quests"
}

@MainActor @Observable final class PlannedTrayModel {
    var state: PlannedTray = .closed
    /// Wer die Ablage gerade nutzt: Kalender („Geplant“, Ziel Uhrzeit) oder Plan auf dem iPhone („Irgendwann“, Ziel Tag).
    var title = "Geplant"
    /// Nur der Kalender meldet die Position beim Ziehen; im Plan gibt es keinen Abbruch-Weg 1, ein Tipp auf den Chip öffnet wieder.
    var tracksHover = true
    /// Aufgaben für den Reiter „Aufgaben“ (Kalender: geplant für den gewählten Tag, Plan: Irgendwann). Setzt die jeweilige Ansicht.
    var tasks: [TaskItem] = []
    /// Ablage vorhanden (Kalender-Aufgabenebene, iPhone-Plan), auch ohne Aufgaben: Habits und Quests gibt es immer.
    private(set) var enabled = false
    var draggedTaskID: UUID?
    var draggedHabit: Habit?
    var draggedQuest: Quest?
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

    func configure(title: String, tracksHover: Bool, tasks: [TaskItem]) {
        self.title = title
        self.tracksHover = tracksHover
        self.tasks = tasks
        enabled = true
    }

    /// Räumt die Ablage, aber nur wenn sie noch dem gehört, der sie freigibt (Tabwechsel: neue Ansicht erscheint vor der alten).
    func release(_ owner: String) {
        guard title == owner else { return }
        tasks = []
        enabled = false
        state = .closed
    }

    var isShown: Bool { enabled }
    var draggedTask: TaskItem? { tasks.first { $0.uid == draggedTaskID } }
    var isDragging: Bool { draggedTaskID != nil || draggedHabit != nil || draggedQuest != nil }

    static func minutes(_ task: TaskItem) -> Int { task.estimatedMinutes > 0 ? task.estimatedMinutes : 30 }
    /// Vorgabedauern der Matrix: Aufgabe Schätzung oder 30 Min., Habit 15 Min., Quest 60 Min.
    static let habitMinutes = 15
    static let questMinutes = 60

    /// Titel, Dauer und Farbe der gerade gezogenen Karte für die Vorschau auf der Zeitachse.
    var dragPreview: (title: String, minutes: Int, color: Color)? {
        if let task = draggedTask { return (task.title, Self.minutes(task), task.quest?.color.color ?? Color.twAccent) }
        if let habit = draggedHabit { return (habit.name, Self.habitMinutes, habit.quest?.color.color ?? Color.twAccent) }
        if let quest = draggedQuest { return (quest.name, Self.questMinutes, quest.color.color) }
        return nil
    }

    func beginDrag(_ task: TaskItem) { begin { draggedTaskID = task.uid } }
    func beginDrag(_ habit: Habit) { begin { draggedHabit = habit } }
    func beginDrag(_ quest: Quest) { begin { draggedQuest = quest } }

    private func begin(_ set: () -> Void) {
        set()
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
        draggedHabit = nil
        draggedQuest = nil
        withAnimation(TW.Motion.morph) { state = reopen ? .open : .closed }
    }
}

/// Die Ablage als eine Glasfläche: Chip „⌃ Ablage · n“ links unten; offen wächst dieselbe Fläche nach oben und rechts
/// (361 × 150), die untere Zeile ist der Chip mit den Reitern, darüber die Karten. Nach oben wischen öffnet, nach unten schließt.
struct AblageTray: View {
    @Bindable var model: PlannedTrayModel
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex) private var quests: [Quest]
    @AppStorage("ablageTab") private var tab = AblageTab.tasks
    @Namespace private var glassSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let chipSize = CGSize(width: 124, height: 44)
    private static let openWidth: CGFloat = 361
    private var isOpen: Bool { model.state == .open }
    private var animation: Animation { TW.Motion.resolve(TW.Motion.morph, reduceMotion: reduceMotion) }

    var body: some View {
        GlassEffectContainer {
            VStack(alignment: .leading, spacing: 0) {
                if isOpen {
                    cards
                        .frame(height: 74).padding(.top, 14).padding(.bottom, 18)
                        .transition(.asymmetric(
                            insertion: .offset(y: 16).combined(with: .opacity).animation(animation.delay(0.16)),
                            removal: .offset(y: 16).combined(with: .opacity).animation(.easeIn(duration: 0.15))))
                }
                HStack(spacing: 8) {
                    chipLabel
                    if isOpen {
                        Picker("Ablage", selection: $tab) {
                            ForEach(AblageTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                        .frame(height: 32)
                        .transition(.asymmetric(
                            insertion: .offset(x: -14).combined(with: .opacity).animation(animation.delay(0.09)),
                            removal: .offset(x: -14).combined(with: .opacity).animation(.easeIn(duration: 0.15))))
                    }
                }
                .frame(height: Self.chipSize.height)
            }
            .padding(.horizontal, isOpen ? 10 : 0)
            .frame(width: isOpen ? Self.openWidth : Self.chipSize.width, alignment: .leading)
            .twGlass(in: RoundedRectangle.tw(isOpen ? 26 : 22), interactive: !isOpen)
            .glassEffectID("ablage", in: glassSpace)
        }
        .opacity(model.state == .dragging ? 0.55 : 1)
        .animation(animation, value: model.state)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            if value.translation.height < -40 || value.predictedEndTranslation.height < -120 { setOpen(true) }
            else if value.translation.height > 40 || value.predictedEndTranslation.height > 120 { setOpen(false) }
        })
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    private func setOpen(_ open: Bool) {
        guard model.state != .dragging || open else { return }
        model.draggedTaskID = nil
        withAnimation(animation) { model.state = open ? .open : .closed }
    }

    private var chipLabel: some View {
        Button { setOpen(!isOpen) } label: {
            HStack(spacing: 7) {
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                Text("Ablage").font(.system(.subheadline, design: .rounded, weight: .semibold))
                Text("\(model.tasks.count)").font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.twOnAccent)
                    .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                    .background(Color.twAccent, in: Capsule())
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(.leading, 14).padding(.trailing, 12).frame(height: Self.chipSize.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ablage, \(model.tasks.count) Aufgaben")
        .accessibilityValue(isOpen ? "geöffnet" : "geschlossen")
    }

    /// Waagrecht scrollbare Karten des gewählten Reiters; Karten derselben Quest stehen nebeneinander.
    private var cards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                switch tab {
                case .tasks:
                    let sorted = QuestGroup.groups(model.tasks).flatMap(\.tasks)
                    ForEach(sorted) { task in
                        AblageCard(title: task.title, subtitle: "\(PlannedTrayModel.minutes(task)) Min.",
                                   color: task.quest?.color.color ?? Color.twTextSecondary,
                                   symbol: task.habit != nil ? Icon.habit : nil, tinted: task.habit != nil,
                                   isSource: model.draggedTaskID == task.uid)
                            .onDrag {
                                // Zustandswechsel erst nach Start des Ziehens, sonst verschwindet die Quelle zu früh.
                                Task { @MainActor in model.beginDrag(task) }
                                return NSItemProvider(object: task.uid.uuidString as NSString)
                            } preview: {
                                AblageCard(title: task.title, subtitle: "\(PlannedTrayModel.minutes(task)) Min.",
                                           color: task.quest?.color.color ?? Color.twTextSecondary,
                                           symbol: nil, tinted: false, isSource: false)
                                    .rotationEffect(.degrees(-2.5)).scaleEffect(1.05)
                            }
                            .disabled(task.isDone)
                    }
                    if sorted.isEmpty { empty("Keine Aufgaben") }
                case .habits:
                    ForEach(habits) { habit in
                        AblageCard(title: habit.name, subtitle: "\(PlannedTrayModel.habitMinutes) Min.",
                                   color: habit.quest?.color.color ?? Color.twTextSecondary,
                                   symbol: Icon.habit, tinted: true, isSource: model.draggedHabit === habit)
                            .onDrag {
                                Task { @MainActor in model.beginDrag(habit) }
                                return NSItemProvider(object: Self.habitPayload as NSString)
                            }
                    }
                    if habits.isEmpty { empty("Noch keine Habits") }
                case .quests:
                    ForEach(quests) { quest in
                        AblageCard(title: quest.name, subtitle: "Timebox · 1 h", color: quest.color.color,
                                   symbol: "flag.fill", tinted: false, isSource: model.draggedQuest === quest)
                            .onDrag {
                                Task { @MainActor in model.beginDrag(quest) }
                                return NSItemProvider(object: Self.questPayload as NSString)
                            }
                    }
                    if quests.isEmpty { empty("Keine offenen Quests") }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .center)
            .frame(width: Self.openWidth - 24)
    }

    /// Text beim Ziehen eines Habits bzw. einer Quest; die Karte selbst steht in `PlannedTrayModel.draggedHabit/draggedQuest`.
    static let habitPayload = "tagwerk-habit"
    static let questPayload = "tagwerk-quest"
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

/// Karte der Ablage (150 × 74): Kreis bzw. Symbol, Titel, Dauer; Streifen und Rand in Quest-Farbe.
struct AblageCard: View {
    let title: String
    let subtitle: String
    let color: Color
    /// nil = Kreis einer Aufgabe, sonst Symbol (Habit ↻, Quest-Flagge).
    let symbol: String?
    /// Habit: Quest-Farbe getönt mit Rahmen.
    let tinted: Bool
    var isSource: Bool

    var body: some View {
        HStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(color)
                    .frame(width: 20, height: 20)
            } else {
                Circle().strokeBorder(color, lineWidth: 2).frame(width: 20, height: 20)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.twMeta.weight(.semibold)).lineLimit(2).foregroundStyle(Color.twTextPrimary)
                Text(subtitle).font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9).padding(.leading, 14).padding(.trailing, 8)
        .frame(width: 150, height: 74, alignment: .leading)
        .background(tinted ? color.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(Color.twSurface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .leading) {
            Rectangle().fill(color).frame(width: 4)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(isSource || tinted ? color : Color.twHairline, lineWidth: isSource || tinted ? 1.5 : 1))
        .opacity(isSource ? 0.28 : 1)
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
