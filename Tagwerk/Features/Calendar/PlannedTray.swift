import SwiftUI
import SwiftData
import Combine

/// Ablage mit den Reitern Aufgaben · Habits · Quests (Kalender und iPhone-Plan). Zu ist sie ein Glas-Chip „⌃ Ablage · n“,
/// offen dieselbe Glasfläche, größer: Die Ecke links unten bleibt, Reiter und Karten kommen aus dem Chip.
/// Die Ansicht steht als Overlay in `ControlLayer` und überdeckt dann die Zeitachse, statt sie zu verschieben.
enum PlannedTray { case closed, open, dragging }

enum AblageTab: String, CaseIterable {
    case tasks = "Aufgaben", habits = "Habits", quests = "Quests"

    /// Angezeigter Name; der rawValue wird gespeichert und bleibt deshalb.
    var title: String { self == .quests ? "Visionen" : rawValue }
}

@MainActor @Observable final class PlannedTrayModel {
    #if os(iOS)
    let gripFrame = PassthroughSubject<(point: CGPoint, seconds: TimeInterval), Never>()
    #endif
    var state: PlannedTray = .closed
    /// Wer die Ablage gerade nutzt: Kalender („Geplant“, Ziel Uhrzeit), Plan („Kein Datum“) oder Start (Ziel Tag).
    var title = "Geplant"
    /// Nur der Kalender meldet die Position beim Ziehen; im Plan gibt es keinen Abbruch-Weg 1, ein Tipp auf den Chip öffnet wieder.
    var tracksHover = true
    /// Aufgaben für den Reiter „Aufgaben“ (Kalender: geplant für den gewählten Tag, Start/Plan: Kein Datum).
    var tasks: [TaskItem] = []
    var reminders: [DeviceReminder] = []
    var draggedReminder: DeviceReminder?
    /// Ablage vorhanden (Kalender, Start, iPhone-Plan), auch ohne Aufgaben: Habits und Quests gibt es immer.
    private(set) var enabled = false
    var draggedTaskID: UUID?
    var selection: [UUID: TaskItem] = [:]
    var draggedTasks: [TaskItem] = []
    var draggedHabit: Habit?
    var draggedQuest: Quest?
    private(set) var dragStartedInTray = false
    /// Verhindert, dass die Wischgeste der Ablage den gerade abgeschlossenen
    /// Drag direkt wieder öffnet.
    var suppressTraySwipe = false
    /// Vorschau auf der Zeitachse (15-Minuten-Raster) und ob dort abgelegt werden darf (Zukunft = Plan-Block, sonst erfasste Zeit).
    var hoverStart: Date?
    /// Oberkante der Vorschau: folgt dem Finger stufenlos, die Startzeit rastet auf die nächste Viertelstunde ein.
    private(set) var hoverY: CGFloat = 0
    var hoverIsValid = true
    /// Fingerposition relativ zum sichtbaren Ausschnitt der Zeitachse (für das Auto-Scrollen).
    var hoverScreenY: CGFloat?
    var scrollOffset: CGFloat = 0
    /// Aktuelle Stundenhöhe der Zeitachse (ändert sich beim Zoomen).
    var hourHeight: CGFloat = TW.Size.hourHeight
    var viewportHeight: CGFloat = 0
    /// Höhe der offenen Ablage, je nach Inhalt (setzt `AblageTray`).
    var openHeight = AblageTray.chipSize.height
    private var hoverDay = Date()
    private var abortTask: Task<Void, Never>?
    private var dragSequence = 0
    /// Karte des laufenden Zugs aus der Ablage und die des zuletzt beendeten (siehe `begin`).
    private var traySource: AnyHashable?
    private var finishedSource: (card: AnyHashable, until: Date)?

    /// Abstand oben im Scrollbereich der Zeitachse (Padding in `CalendarView.timeline`).
    static let topInset = TW.Space.xs

    /// Ablagen verdeckter Tabs lesen `state` nicht, damit sie beim Auf- und Zuklappen nicht mitrechnen (sonst stockt der Start).
    /// Ein Zug aus der Ablage läuft über den Tabwechsel weiter; so lange bleibt seine Ablage offen.
    func state(isActive: Bool) -> PlannedTray { isActive || dragStartedInTray ? state : .closed }

    func configure(title: String, tracksHover: Bool, tasks: [TaskItem]) {
        self.title = title
        self.tracksHover = tracksHover
        self.tasks = tasks.filter { !$0.isDone }
        enabled = true
    }

    /// Räumt die Ablage, aber nur wenn sie noch dem gehört, der sie freigibt (Tabwechsel: neue Ansicht erscheint vor der alten).
    func release(_ owner: String) {
        guard title == owner else { return }
        tasks = []
        reminders = []
        enabled = false
        state = .closed
    }

    var isShown: Bool { enabled }
    var draggedTask: TaskItem? { draggedTasks.first { $0.uid == draggedTaskID } ?? tasks.first { $0.uid == draggedTaskID } }
    var isDragging: Bool { draggedTaskID != nil || draggedReminder != nil || draggedHabit != nil || draggedQuest != nil }

    static func minutes(_ task: TaskItem) -> Int {
        task.estimatedMinutes > 0 ? task.estimatedMinutes : task.habit?.durationMinutes ?? 30
    }
    /// Vorgabedauern der Matrix: Aufgabe Schätzung oder 30 Min., Habit individuell, Quest 60 Min.
    static let questMinutes = 60

    /// Titel, Dauer und Farbe der gerade gezogenen Karte für die Vorschau auf der Zeitachse.
    var dragPreview: (title: String, minutes: Int, color: Color)? {
        if let task = draggedTask { return (task.title, Self.minutes(task), task.quest?.color.color ?? Color.twAccent) }
        if let reminder = draggedReminder { return (reminder.title, 30, reminder.color) }
        if let habit = draggedHabit { return (habit.name, habit.durationMinutes, habit.quest?.color.color ?? Color.twAccent) }
        if let quest = draggedQuest { return (quest.compactName, Self.questMinutes, quest.color.color) }
        return nil
    }

    func tasksForDrop(_ task: TaskItem) -> [TaskItem] {
        guard task.uid == draggedTaskID, !draggedTasks.isEmpty else { return [task] }
        return draggedTasks
    }

    func moveTasks(_ task: TaskItem, to day: Date?, toasts: ToastCenter) {
        let group = tasksForDrop(task)
        if group.count > 1 { TaskActions.moveAll(group, to: day, toasts: toasts) }
        else { TaskActions.move(task, to: day, toasts: toasts) }
    }

    func beginTaskDrag(_ task: TaskItem) {
        begin(usesAbort: false) {
            draggedTaskID = task.uid
            // Beim Tabwechsel endet die Auswahl, die laufende Ziehsitzung bleibt bestehen.
            draggedTasks = selection[task.uid] == nil ? [task] : selection.values
                .filter { !$0.isDeleted && !$0.isDone }
                .sorted {
                    if $0.day != $1.day { return ($0.day ?? .distantFuture) < ($1.day ?? .distantFuture) }
                    if $0.sortIndex != $1.sortIndex { return $0.sortIndex < $1.sortIndex }
                    return $0.createdAt < $1.createdAt
                }
        }
    }
    /// UIKit meldet auch Abbruch und Loslassen außerhalb eines Ziels.
    func beginGripDrag(_ task: TaskItem) {
        beginTaskDrag(task)
        // Die native Sitzung meldet ihr Ende; ein Timeout darf keinen aktiven Zug abbrechen.
        abortTask?.cancel()
    }

    func beginDrag(_ habit: Habit) { begin(usesAbort: false) { draggedHabit = habit } }
    func beginDrag(_ quest: Quest) { begin(usesAbort: false) { draggedQuest = quest } }

    func beginReminderDrag(_ reminder: DeviceReminder, inTray: Bool, nativeSession: Bool = false) {
        begin(usesAbort: inTray, source: reminder.id) { draggedReminder = reminder }
        // Die native Sitzung meldet ihr Ende selbst; ein Timeout darf keinen aktiven Zug abbrechen.
        if nativeSession { abortTask?.cancel() }
    }

    func beginTrayDrag(_ task: TaskItem) { begin(usesAbort: true, source: task.uid) { draggedTaskID = task.uid; draggedTasks = [task] } }
    func beginTrayDrag(_ habit: Habit) { begin(usesAbort: true, source: ObjectIdentifier(habit)) { draggedHabit = habit } }
    func beginTrayDrag(_ quest: Quest) { begin(usesAbort: true, source: ObjectIdentifier(quest)) { draggedQuest = quest } }

    private func begin(usesAbort: Bool, source: AnyHashable? = nil, _ set: () -> Void) {
        // SwiftUI ruft die onDrag-Closure der Karte nach dem Ablegen noch einmal auf. Dieser eine Aufruf ist kein neuer Zug;
        // aus der geschlossenen Ablage beginnt ohnehin keiner.
        if usesAbort {
            let finished = finishedSource
            finishedSource = nil
            if let finished, finished.card == source, Date.now < finished.until { return }
            guard state != .closed else { return }
        }
        traySource = usesAbort ? source : nil
        dragSequence += 1
        draggedTaskID = nil
        draggedTasks = []
        draggedReminder = nil
        draggedHabit = nil
        draggedQuest = nil
        dragStartedInTray = usesAbort
        set()
        withAnimation(TW.Motion.morph) { state = .dragging }
        if usesAbort && tracksHover { armAbort() } else { armStaleDrag() }
    }

    /// Absicherung für abgebrochene iOS-Drags, bei denen weder Ziel noch Vorschau ein Ende melden.
    private func armStaleDrag() {
        abortTask?.cancel()
        let sequence = dragSequence
        abortTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.dragSequence == sequence, self.state == .dragging else { return }
            self.traySource = nil
            self.finishDrag(reopen: self.dragStartedInTray)
        }
    }

    /// Der Drop kann seinen NSItemProvider asynchron lesen; danach wird ein nicht beendeter Zug geschlossen.
    func dragSessionEnded() {
        let sequence = dragSequence
        Task { [weak self] in
            // NSItemProvider liefert den Drop asynchron. Ein halber Sekunden-
            // Timeout konnte den Drag beenden, bevor der Zielbereich den
            // Payload verarbeitet hatte; die Ablage wurde danach wieder
            // geöffnet. Dem Drop bleibt bewusst etwas mehr Zeit.
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.dragSequence == sequence, self.state == .dragging else { return }
            // Karten der Ablage melden das Ende über ihre Vorschau, und die verschwindet auch mitten im Zug.
            // Liegt der Finger noch auf der Zeitachse, endet der Zug erst beim Loslassen.
            guard !self.dragStartedInTray || self.hoverStart == nil else { return }
            self.traySource = nil
            self.finishDrag(reopen: self.dragStartedInTray)
        }
    }

    func updateHover(locationY: CGFloat, day: Date) {
        abortTask?.cancel()
        #if os(iOS)
        // iOS meldet die Position auch bei ruhendem Finger laufend. Bleibt sie aus, hat das System den Zug ohne Meldung beendet.
        abortTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.state == .dragging else { return }
            self.finishDrag(reopen: self.dragStartedInTray)
        }
        #endif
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
        hoverY = min(max(0, contentY), hourHeight * 23.75)
        let start = Self.dropStart(atY: contentY, hourHeight: hourHeight, day: hoverDay)
        // Nur bei neuer Viertelstunde melden, sonst rechnet die ganze Zeitachse bei jeder Fingerbewegung mit.
        if hoverStart != start { hoverStart = start }
        hoverIsValid = true
    }

    /// Startzeit an einer Position der Zeitachse: nächste Viertelstunde, wie in Apples Kalender.
    static func dropStart(atY y: CGFloat, hourHeight: CGFloat, day: Date) -> Date {
        let quarter = min(max(0, (y / hourHeight * 4).rounded()), 95)
        return Day.start(of: day).addingTimeInterval(TimeInterval(quarter) * 15 * 60)
    }

    func exitHover() {
        hoverStart = nil
        hoverScreenY = nil
        if draggedReminder != nil && !dragStartedInTray {
            armStaleDrag()
        } else {
            armAbort()
        }
    }

    /// Abbruch-Weg 1: SwiftUI meldet kein „Drag abgebrochen“. Ist 600 ms lang kein Ziel unter dem Finger, öffnet sich die Ablage wieder.
    private func armAbort() {
        abortTask?.cancel()
        guard tracksHover else { return }
        abortTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self, state == .dragging, hoverStart == nil else { return }
            traySource = nil   // die Karte kann noch am Finger hängen, ihr nächster onDrag-Aufruf setzt den Zug fort
            finishDrag(reopen: true)
        }
    }

    func finishDrag(reopen: Bool) {
        abortTask?.cancel()
        hoverStart = nil
        hoverScreenY = nil
        draggedTaskID = nil
        draggedTasks = []
        draggedReminder = nil
        draggedHabit = nil
        draggedQuest = nil
        if let traySource { finishedSource = (traySource, Date.now.addingTimeInterval(2)) }
        traySource = nil
        suppressTraySwipe = true
        let sequence = dragSequence
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, self.dragSequence == sequence else { return }
            self.suppressTraySwipe = false
        }
        withAnimation(TW.Motion.morph) {
            state = reopen ? .open : .closed
            dragStartedInTray = false   // erst hier, sonst klappt die Ablage vor dem Wiederöffnen kurz zu
        }
    }
}

/// Die Ablage als eine Glasfläche: Chip „⌃ Ablage · n“ links unten; offen wächst dieselbe Fläche nach oben und rechts
/// Die untere Zeile ist der Chip mit den Reitern, darüber die Karten. Nach oben wischen öffnet, nach unten schließt.
struct AblageTray: View {
    @Bindable var model: PlannedTrayModel
    let isActive: Bool
    let glassSpace: Namespace.ID
    @Environment(AppState.self) private var app
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex) private var quests: [Quest]
    @AppStorage("ablageTab") private var tab = AblageTab.tasks
    @AppStorage("ablageHideSomeday") private var hideSomeday = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var isDropTargeted = false
    /// Reiter, dessen Karten schon aufgestiegen sind (siehe `CardRise`).
    @State private var risenTab: AblageTab?
    @ScaledMetric(relativeTo: .footnote) private var textScale: CGFloat = 1

    static let chipSize = CGSize(width: 132, height: TW.Size.pillPhone)   // gleich hoch wie die Timer-Pille daneben
    private static let openWidth: CGFloat = 361
    /// Breite der Reiter, mit Abstand zur rechten Kante der Fläche.
    private static let tabsWidth: CGFloat = openWidth - chipSize.width - 10
    // Die native Drag-Session hängt an der Karten-View. Sie aus der Hierarchie zu nehmen,
    // sobald `beginTrayDrag` den Zustand auf `.dragging` setzt, bricht den Drop auf iOS ab.
    // Während des Ziehens bleibt die offene Ablage daher gerendert, bis das Ziel committed hat.
    private var state: PlannedTray { model.state(isActive: isActive) }
    private var isOpen: Bool { state == .open || (state == .dragging && model.dragStartedInTray) }
    private var animation: Animation { TW.Motion.resolve(TW.Motion.morph, reduceMotion: reduceMotion) }
    private var widthAnimation: Animation { TW.Motion.resolve(TW.Motion.trayWidth(open: isOpen), reduceMotion: reduceMotion) }
    private var heightAnimation: Animation { TW.Motion.resolve(TW.Motion.trayHeight(open: isOpen), reduceMotion: reduceMotion) }
    private var fadeAnimation: Animation { TW.Motion.resolve(TW.Motion.trayFade(open: isOpen), reduceMotion: reduceMotion) }

    private var width: CGFloat { isOpen ? Self.openWidth : Self.chipSize.width }
    private var visibleCardsHeight: CGFloat { isOpen ? cardsHeight : 0 }
    private var radius: CGFloat { isOpen ? TW.Radius.card : TW.Radius.panel }

    private var isEmpty: Bool {
        switch tab {
        case .tasks: visibleTasks.isEmpty && model.reminders.isEmpty
        case .habits: habits.isEmpty
        case .quests: quests.isEmpty
        }
    }

    /// Leer nur eine schmale Zeile (der Datumsfilter bleibt erreichbar), sonst so hoch wie die höchste Karte.
    private var cardsHeight: CGFloat {
        guard !isEmpty else { return TW.Size.tapTarget }
        let texts: [(String, String)] = switch tab {
        case .tasks: visibleTasks.map { ($0.title, "") } + model.reminders.map { ($0.title, "") }
        case .habits: habits.map { ($0.name, Self.habitSubtitle) }
        case .quests: quests.map { ($0.compactName, questSubtitle) }
        }
        return (texts.map { AblageCard.height(title: $0.0, subtitle: $0.1, textScale: textScale) }.max() ?? 0) + 12
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GlassEffectContainer {
                Color.clear
                    .modifier(TrayWidth(width: width)).animation(widthAnimation, value: isOpen)
                    .modifier(TrayHeight(height: Self.chipSize.height + visibleCardsHeight))
                    .twGlass(in: RoundedRectangle.tw(radius),
                            tint: scheme == .dark ? Color.twBackgroundDeep.opacity(0.75) : nil, clear: scheme == .dark)
                    .glassEffectID("ablage", in: glassSpace)
                    .animation(heightAnimation, value: visibleCardsHeight)
            }
            .allowsHitTesting(false)

            chipLabel
                .geometryGroup()   // sonst springt die Schrift voraus, wenn die Ablage neben der Timer-Pille auf- oder zuklappt

            // Reiter wachsen mit der Breite der Fläche aus dem Chip, Karten mit ihrer Höhe; beide fahren mit ihr auf und zu.
            // Sie bleiben auch zu in der Hierarchie, sonst sind sie beim Zuklappen sofort weg statt mitzufahren.
            Picker("Ablage", selection: $tab) {
                ForEach(AblageTab.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            .frame(width: Self.tabsWidth, height: 32)
            .frame(width: isOpen ? Self.tabsWidth : 0, alignment: .leading)   // zu ohne Breite, sonst liegt die Ablage unsichtbar über dem Plus
            .scaleEffect(isOpen || reduceMotion ? 1 : 0.05, anchor: .leading)
            .animation(widthAnimation, value: isOpen)
            .opacity(isOpen ? 1 : 0)
            .animation(fadeAnimation, value: isOpen)
            .padding(.leading, Self.chipSize.width)
            .padding(.bottom, (Self.chipSize.height - 32) / 2)
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)

            cards
                .frame(width: Self.openWidth, height: cardsHeight)
                .opacity(isOpen ? 1 : 0)
                .animation(fadeAnimation, value: isOpen)
                .scaleEffect(isOpen || reduceMotion ? 1 : 0.55, anchor: .bottomLeading)
                .animation(heightAnimation, value: isOpen)
                .modifier(TrayWidth(width: width)).animation(widthAnimation, value: isOpen)
                .modifier(TrayHeight(height: visibleCardsHeight))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous))
                .animation(heightAnimation, value: visibleCardsHeight)
                .padding(.bottom, Self.chipSize.height)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
        }
        .geometryGroup()   // die Teile haben eigene Federn; die Lage neben der Timer-Pille ändert sich für alle gemeinsam
        .onChange(of: cardsHeight, initial: true) { _, height in model.openHeight = Self.chipSize.height + height }
        .onChange(of: tab, initial: true) { _, tab in risenTab = tab }
        .background(isDropTargeted ? Color.twAccent.opacity(TW.Size.accentTint) : Color.clear,
                    in: RoundedRectangle.tw(radius))
        .overlay {
            if isDropTargeted {
                RoundedRectangle.tw(radius)
                    .strokeBorder(Color.twAccent, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .opacity(state == .dragging && model.dragStartedInTray && !isDropTargeted ? 0.55 : 1)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            if model.suppressTraySwipe {
                model.suppressTraySwipe = false
                return
            }
            guard model.state != .dragging else { return }
            let vertical = value.translation.height
            guard abs(vertical) > 40, abs(vertical) > abs(value.translation.width) else { return }
            setOpen(vertical < 0)
        })
        .onDrop(of: [.plainText], delegate: TrayDropDelegate(
            canAccept: model.isDragging && model.dragStartedInTray,
            hover: { isDropTargeted = $0 },
            commit: acceptDrop))
        .onChange(of: model.isDragging) { _, dragging in
            if !dragging { isDropTargeted = false }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
        .sensoryFeedback(.selection, trigger: isDropTargeted) { _, targeted in targeted }
    }

    private func acceptDrop() -> Bool {
        guard model.isDragging && model.dragStartedInTray else { return false }
        isDropTargeted = false
        model.finishDrag(reopen: true)
        return true
    }

    private func setOpen(_ open: Bool) {
        guard model.state != .dragging || open else { return }
        model.draggedTaskID = nil
        model.draggedTasks = []
        withAnimation(animation) { model.state = open ? .open : .closed }
    }

    private var chipLabel: some View {
        Button { setOpen(!isOpen) } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.up").font(.system(size: 14, weight: .semibold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                Text("Ablage")
                    .font(.twPillTitle)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("\(visibleTasks.count + model.reminders.count)")
                    .font(.twChip)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(Color.twOnAccent)
                    .frame(width: 22, height: 22)
                    .background(Color.twAccent, in: Capsule())
            }
            .foregroundStyle(Color.twTextPrimary)
            .padding(.leading, 14).padding(.trailing, 12)
            .frame(width: Self.chipSize.width, height: Self.chipSize.height, alignment: .leading)
            .contentShape(Rectangle())
            .dynamicTypeSize(.large)   // feste Kapselgröße
        }
        .twPlainButtonStyle()
        .accessibilityLabel("Ablage, \(visibleTasks.count + model.reminders.count) Aufgaben")
        .accessibilityValue(isOpen ? "geöffnet" : "geschlossen")
    }

    private var visibleTasks: [TaskItem] { model.tasks.filter { !hideSomeday || $0.day != nil } }

    private func rise(_ index: Int) -> CardRise {
        CardRise(risen: isOpen && risenTab == tab, index: index, reduceMotion: reduceMotion)
    }

    /// Waagrecht scrollbare Karten des gewählten Reiters; Karten derselben Quest stehen nebeneinander.
    private var cards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                switch tab {
                case .tasks:
                    SomedayFilterButton(hideSomeday: $hideSomeday)
                    ForEach(Array(visibleTasks.enumerated()), id: \.element.id) { index, task in
                        AblageCard(title: task.title, subtitle: TWFormat.duration(minutes: PlannedTrayModel.minutes(task)),
                                   color: task.quest?.color.color ?? Color.twTextSecondary,
                                   symbol: task.habit != nil ? Icon.habit : nil, tinted: task.habit != nil,
                                   isSource: model.draggedTaskID == task.uid, hasNoDate: task.day == nil)
                            .onDrag {
                                // Zustandswechsel erst nach Start des Ziehens, sonst verschwindet die Quelle zu früh.
                                Task { @MainActor in model.beginTrayDrag(task) }
                                return NSItemProvider(object: task.uid.uuidString as NSString)
                            } preview: {
                                AblageCard(title: task.title, subtitle: TWFormat.duration(minutes: PlannedTrayModel.minutes(task)),
                                           color: task.quest?.color.color ?? Color.twTextSecondary,
                                           symbol: nil, tinted: false, isSource: false)
                                    .onDisappear { model.dragSessionEnded() }
                            }
                            .disabled(task.isDone)
                            .modifier(rise(index))
                    }
                    ForEach(Array(model.reminders.enumerated()), id: \.element.id) { index, reminder in
                        AblageCard(title: reminder.title, subtitle: reminder.hasTime ? TWFormat.clock(reminder.due) : TWFormat.duration(minutes: 30),
                                   color: reminder.color, symbol: nil, tinted: false,
                                   isSource: model.draggedReminder?.id == reminder.id)
                            .onDrag {
                                Task { @MainActor in model.beginReminderDrag(reminder, inTray: true) }
                                return ReminderDrag.provider(reminder)
                            } preview: {
                                AblageCard(title: reminder.title, subtitle: TWFormat.duration(minutes: 30), color: reminder.color,
                                           symbol: nil, tinted: false, isSource: false)
                                    .onDisappear { model.dragSessionEnded() }
                            }.disabled(!reminder.editable)
                            .modifier(rise(visibleTasks.count + index))
                    }
                    if isEmpty { empty("Keine Aufgaben") }
                case .habits:
                    ForEach(Array(habits.enumerated()), id: \.element.id) { index, habit in
                        AblageCard(title: habit.name, subtitle: Self.habitSubtitle,
                                   color: habit.quest?.color.color ?? Color.twTextSecondary,
                                   symbol: Icon.habit, tinted: true, isSource: model.draggedHabit === habit)
                            .onDrag {
                                Task { @MainActor in model.beginTrayDrag(habit) }
                                return NSItemProvider(object: Self.habitPayload as NSString)
                            } preview: {
                                AblageCard(title: habit.name, subtitle: Self.habitSubtitle,
                                           color: habit.quest?.color.color ?? Color.twTextSecondary,
                                           symbol: Icon.habit, tinted: true, isSource: false)
                                    .onDisappear { model.dragSessionEnded() }
                            }
                            .modifier(rise(index))
                    }
                    if isEmpty { empty("Noch keine Habits") }
                case .quests:
                    ForEach(Array(quests.enumerated()), id: \.element.id) { index, quest in
                        AblageCard(title: quest.compactName, subtitle: questSubtitle, color: quest.color.color,
                                   symbol: "flag.fill", tinted: false, isSource: model.draggedQuest === quest)
                            .onDrag {
                                Task { @MainActor in model.beginTrayDrag(quest) }
                                return NSItemProvider(object: Self.questPayload as NSString)
                            } preview: {
                                AblageCard(title: quest.compactName, subtitle: questSubtitle, color: quest.color.color,
                                           symbol: "flag.fill", tinted: false, isSource: false)
                                    .onDisappear { model.dragSessionEnded() }
                            }
                            .modifier(rise(index))
                    }
                    if isEmpty { empty("Keine offenen Visionen") }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: cardsHeight)
            .offset(y: isEmpty ? 4 : 2)   // zur Reiterzeile hin ist schon Luft; leer sitzt der Datumsfilter so mittig (oben und unten 9 pt)
        }
    }

    private var questSubtitle: String {
        app.section == .calendar ? "Timebox · \(TWFormat.duration(minutes: PlannedTrayModel.questMinutes))" : "Nächste offene Aufgabe"
    }
    private static let habitSubtitle = "Ohne Termin"

    private func empty(_ text: String) -> some View {
        Text(text).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            // Neben dem Datumsfilter (nur bei Aufgaben) bleibt rechts gleich viel frei, damit der Text in der Mitte steht.
            .frame(width: Self.openWidth - 20 - (tab == .tasks ? 2 * (TW.Size.tapTarget + 10) : 0))
    }

    /// Text beim Ziehen eines Habits bzw. einer Quest; die Karte selbst steht in `PlannedTrayModel.draggedHabit/draggedQuest`.
    static let habitPayload = "tagwerk-habit"
    static let questPayload = "tagwerk-quest"
}

/// Breite und Höhe der Ablage als eigene animierbare Werte, damit beide mit ihrer eigenen Feder laufen.
private struct TrayWidth: ViewModifier, Animatable {
    var width: CGFloat
    var animatableData: CGFloat { get { width } set { width = newValue } }
    func body(content: Content) -> some View { content.frame(width: max(0, width), alignment: .leading) }
}

private struct TrayHeight: ViewModifier, Animatable {
    var height: CGFloat
    var animatableData: CGFloat { get { height } set { height = newValue } }
    func body(content: Content) -> some View { content.frame(height: max(0, height), alignment: .bottom) }
}

/// Karten steigen beim Aufklappen und beim Reiterwechsel kurz nacheinander auf.
private struct CardRise: ViewModifier {
    let risen: Bool
    let index: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(risen || reduceMotion ? 1 : 0.86, anchor: .bottomLeading)
            .offset(y: risen || reduceMotion ? 0 : 22)
            .opacity(risen ? 1 : 0)
            .animation(TW.Motion.resolve(TW.Motion.trayCard(open: risen, index: index), reduceMotion: reduceMotion), value: risen)
    }
}

private struct TrayDropDelegate: DropDelegate {
    let canAccept: Bool
    let hover: (Bool) -> Void
    let commit: () -> Bool

    func validateDrop(info: DropInfo) -> Bool {
        canAccept && info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) { if canAccept { hover(true) } }
    func dropExited(info: DropInfo) { hover(false) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        if canAccept { hover(true) }
        return DropProposal(operation: .move)
    }
    func performDrop(info: DropInfo) -> Bool { commit() }
}

/// Linke Quellenleiste für iPad und Mac. Kalender und Plan liefern ihre Ziele weiterhin über die bestehende Zeitachse.
struct AblageSidePanel: View {
    @Bindable var model: PlannedTrayModel
    var compactLandscape = false
    @Environment(AppState.self) private var app
    @Query(sort: \TaskItem.sortIndex) private var allTasks: [TaskItem]
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex) private var quests: [Quest]
    @AppStorage("ablageTab") private var tab = AblageTab.tasks
    @AppStorage("ablageHideSomeday") private var hideSomeday = false

    /// Im Kalender liefert er die Aufgaben des Tages samt undatierten (siehe CalendarView.syncTray), im Plan nur undatierte.
    private var tasks: [TaskItem] {
        (app.section == .calendar ? model.tasks : allTasks.filter { !$0.isDone && $0.day == nil })
            .filter { !hideSomeday || $0.day != nil }
    }

    private var panelWidth: CGFloat {
        #if os(iOS)
        TW.Size.ablageSidebarPad
        #else
        210
        #endif
    }
    private var cardWidth: CGFloat { panelWidth - 2 * TW.Space.s }

    private var isEmpty: Bool {
        switch tab {
        case .tasks: tasks.isEmpty && (app.section != .calendar || model.reminders.isEmpty)
        case .habits: habits.isEmpty
        case .quests: quests.isEmpty
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                Text("Ablage").font(.twSection)
                Spacer()
                if tab == .tasks { SomedayFilterButton(hideSomeday: $hideSomeday) }
            }
            .padding(.horizontal, TW.Space.m).padding(.top, TW.Space.m)
            HStack(spacing: TW.Space.xxs) {
                ForEach(AblageTab.allCases, id: \.self) { item in
                    Button {
                        tab = item
                    } label: {
                        Text(item.title)
                            .font(.twCaption.weight(tab == item ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: categoryHeight)
                            .background {
                                RoundedRectangle.tw(TW.Radius.s)
                                    .fill(Color.twTextPrimary.opacity(tab == item ? 0.16 : 0.045))
                            }
                            .contentShape(RoundedRectangle.tw(TW.Radius.s))
                    }
                    .twPlainButtonStyle()
                    .foregroundStyle(tab == item ? Color.twTextPrimary : Color.twTextSecondary)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(TW.Space.xxs)
            .background(Color.twTextPrimary.opacity(0.06), in: RoundedRectangle.tw(TW.Radius.m))
            .padding(.horizontal, TW.Space.s)
            ScrollView {
                LazyVStack(spacing: TW.Space.xs) {
                    switch tab {
                    case .tasks:
                        ForEach(tasks) { task in
                            AblageCard(title: task.title, subtitle: TWFormat.duration(minutes: PlannedTrayModel.minutes(task)),
                                       color: task.quest?.color.color ?? Color.twTextSecondary,
                                       symbol: task.habit == nil ? nil : Icon.habit, tinted: task.habit != nil,
                                       isSource: model.draggedTaskID == task.uid, width: cardWidth, hasNoDate: task.day == nil)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onDrag {
                                    model.beginTaskDrag(task)
                                    return NSItemProvider(object: task.uid.uuidString as NSString)
                                }
                        }
                        if app.section == .calendar {
                            ForEach(model.reminders) { reminder in
                                AblageCard(title: reminder.title, subtitle: reminder.hasTime ? TWFormat.clock(reminder.due) : TWFormat.duration(minutes: 30),
                                           color: reminder.color, symbol: nil, tinted: false,
                                           isSource: model.draggedReminder?.id == reminder.id, width: cardWidth)
                                    .onDrag {
                                        model.beginReminderDrag(reminder, inTray: false)
                                        return ReminderDrag.provider(reminder)
                                    }.disabled(!reminder.editable)
                            }
                        }
                    case .habits:
                        ForEach(habits) { habit in
                            AblageCard(title: habit.name, subtitle: "Ohne Termin",
                                       color: habit.quest?.color.color ?? Color.twTextSecondary,
                                       symbol: Icon.habit, tinted: true, isSource: model.draggedHabit === habit, width: cardWidth)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onDrag {
                                    model.beginDrag(habit)
                                    return NSItemProvider(object: AblageTray.habitPayload as NSString)
                                }
                        }
                    case .quests:
                        ForEach(quests) { quest in
                            AblageCard(title: quest.compactName, subtitle: app.section == .calendar ? "Timebox · \(TWFormat.duration(minutes: PlannedTrayModel.questMinutes))" : "Nächste offene Aufgabe", color: quest.color.color,
                                       symbol: "flag.fill", tinted: false, isSource: model.draggedQuest === quest, width: cardWidth)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onDrag {
                                    model.beginDrag(quest)
                                    return NSItemProvider(object: AblageTray.questPayload as NSString)
                                }
                        }
                    }
                    if isEmpty {
                        Text(tab == .tasks ? "Keine Aufgaben ohne Datum" : tab == .habits ? "Noch keine Habits" : "Keine offenen Visionen")
                            .font(.twMeta)
                            .foregroundStyle(Color.twTextSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, TW.Space.xl)
                    }
                }
                .padding(.horizontal, TW.Space.s).padding(.bottom, TW.Space.m)
            }
        }
        .frame(width: panelWidth)
        .frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle.tw(TW.Radius.panel))
        .twGlass(in: RoundedRectangle.tw(TW.Radius.panel))
        .padding(.leading, TW.Space.s)
        .padding(.trailing, TW.Space.xs)
        .padding(.top, TW.Space.xs)
        .padding(.bottom, panelBottomInset)
    }

    private var panelBottomInset: CGFloat {
        #if os(iOS)
        compactLandscape ? TW.Space.s : 2 * TW.Size.addButton + TW.Space.m
        #else
        TW.Size.addButton + TW.Space.s
        #endif
    }

    private var categoryHeight: CGFloat {
        #if os(iOS)
        TW.Size.tapTarget
        #else
        TW.Size.pillMac
        #endif
    }
}

/// Schnellziele unter einem Mac-Bereichstab, solange eine Karte über ihm gehalten wird.
struct PlanningQuickDropPopover: View {
    let showUnscheduled: Bool
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            Text("Schnellziel").font(.twMeta.weight(.semibold)).foregroundStyle(Color.twTextSecondary)
            ForEach(0..<5, id: \.self) { offset in
                let day = Day.adding(offset)
                target(dayLabel(day)) {
                    guard let raw = app.tray.draggedTaskID?.uuidString ?? payloadID else { return false }
                    let placed = place(raw, on: day)
                    app.tray.finishDrag(reopen: !placed)
                    return placed
                }
            }
            if showUnscheduled {
                target("Kein Datum") {
                    guard let task = app.tray.draggedTask, !task.isDone else { return false }
                    app.tray.moveTasks(task, to: nil, toasts: toasts)
                    app.tray.finishDrag(reopen: false)
                    return true
                }
            }
        }
        .padding(TW.Space.m).frame(width: 248)
        .twGlass(in: RoundedRectangle.tw(TW.Radius.card))
    }

    private var payloadID: String? {
        if app.tray.draggedHabit != nil { AblageTray.habitPayload }
        else if app.tray.draggedQuest != nil { AblageTray.questPayload }
        else { nil }
    }

    private func target(_ title: String, action: @escaping () -> Bool) -> some View {
        Text(title).font(.twMeta.weight(.medium)).frame(maxWidth: .infinity, minHeight: 36)
            .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.xs))
            .contentShape(Rectangle())
            .dropDestination(for: String.self, action: { _, _ in action() }, isTargeted: { _ in })
    }

    private func dayLabel(_ day: Date) -> String {
        switch Calendar.current.dateComponents([.day], from: Day.today, to: day).day {
        case 0: "Heute"
        case 1: "Morgen"
        default: day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        }
    }

    private func place(_ raw: String, on day: Date) -> Bool {
        if raw == AblageTray.habitPayload, let habit = app.tray.draggedHabit {
            guard !(habit.instances ?? []).contains(where: { $0.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }) else {
                toasts.show("„\(habit.name)“ ist an diesem Tag schon dran")
                return false
            }
            let task = TaskItem(title: habit.name, day: day, quest: habit.quest, deliverable: habit.deliverable)
            context.insert(task)
            task.habit = habit
            toasts.show("Habit „\(habit.name)“ hinzugefügt") { context.delete(task) }
            return true
        }
        if raw == AblageTray.questPayload, let quest = app.tray.draggedQuest {
            guard let task = (quest.tasks ?? []).filter({ !$0.isDone && $0.day == nil }).sorted(by: { $0.sortIndex < $1.sortIndex }).first else {
                toasts.show("Keine offene Aufgabe ohne Tag in „\(quest.compactName)“")
                return false
            }
            TaskActions.move(task, to: day, toasts: toasts)
            return true
        }
        guard let task = app.tray.draggedTask ?? task(uid: raw), !task.isDone else { return false }
        app.tray.moveTasks(task, to: day, toasts: toasts)
        return true
    }

    private func task(uid raw: String) -> TaskItem? {
        guard let uid = UUID(uuidString: raw) else { return nil }
        return try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })).first
    }
}

/// Aufgaben einer Quest (nil = ohne Quest) für die einklappbaren Gruppen in Ablage und „Kein Datum“-Spalte.
struct QuestGroup: Identifiable {
    let quest: Quest?
    let tasks: [TaskItem]
    var id: String { quest.map { "\($0.persistentModelID.hashValue)" } ?? "none" }

    /// Quests in ihrer eigenen Reihenfolge, „Ohne Quest“ zuletzt; die Reihenfolge der Aufgaben bleibt erhalten.
    static func groups(_ tasks: [TaskItem]) -> [QuestGroup] {
        let withQuest = Dictionary(grouping: tasks.compactMap { task in
            task.quest.map { ($0.persistentModelID, task) }
        }, by: { $0.0 })
            .mapValues { $0.map { $0.1 } }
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
        let name = group.quest?.compactName ?? "Ohne Vision"
        Button(action: toggle) {
            HStack(spacing: 6) {
                Circle().fill(group.quest?.color.color ?? Color.twTextSecondary).frame(width: 10, height: 10)
                Text(name).font(.twMeta.weight(.semibold)).lineLimit(1)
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
        .twPlainButtonStyle()
        .accessibilityLabel("\(name), \(group.tasks.count) Aufgaben, \(collapsed ? "eingeklappt" : "ausgeklappt")")
        .accessibilityHint("Ein- oder ausklappen")
    }
}

/// Karte der Ablage: Kreis bzw. Symbol, mehrzeiliger Titel und Dauer; Streifen und Rand in Quest-Farbe.
struct AblageCard: View {
    let title: String
    let subtitle: String
    let color: Color
    /// nil = Kreis einer Aufgabe, sonst Symbol (Habit ↻, Quest-Flagge).
    let symbol: String?
    /// Habit: Quest-Farbe getönt mit Rahmen.
    let tinted: Bool
    var isSource: Bool
    var width: CGFloat? = nil
    /// Aufgabe ohne Datum: durchgestrichener Kalender hinter der Dauer.
    var hasNoDate = false
    @Environment(\.colorScheme) private var scheme

    private var cardWidth: CGFloat { width ?? Self.width(title: title, subtitle: subtitle) }

    private static func width(title: String, subtitle: String) -> CGFloat {
        min(226, max(118, CGFloat(max(title.count, subtitle.count)) * 7.4 + 56))
    }

    /// Geschätzte Höhe in der Ablage: Titel und Unterzeile je ein- oder zweizeilig.
    static func height(title: String, subtitle: String, textScale: CGFloat) -> CGFloat {
        let textWidth = width(title: title, subtitle: subtitle) - 51
        let lines = [title, subtitle].reduce(0) { $0 + (CGFloat($1.count) * 7.4 * textScale > textWidth ? 2 : 1) }
        return max(56, 18 + 18 * textScale * CGFloat(lines))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(color)
                    .frame(width: 20, height: 20)
            } else {
                Circle().strokeBorder(color, lineWidth: 2).frame(width: 20, height: 20)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.twMeta.weight(.semibold)).foregroundStyle(Color.twTextPrimary)
                    .lineLimit(width == nil ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                    if hasNoDate {
                        NoDateIcon().accessibilityElement().accessibilityLabel("Kein Datum")
                    }
                }
                .font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9).padding(.leading, 14).padding(.trailing, 8)
        .frame(minHeight: 56, alignment: .leading)
        .frame(width: cardWidth, alignment: .leading)
        .background(tinted ? color.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(scheme == .dark ? Color.twSurface2 : Color.twSurface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(isSource || tinted ? color : scheme == .dark ? Color.twTextPrimary.opacity(0.3) : Color.twHairline, lineWidth: isSource || tinted ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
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

    func validateDrop(info: DropInfo) -> Bool {
        tray?.isDragging == true && info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) { tray?.updateHover(locationY: info.location.y, day: day) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        tray?.updateHover(locationY: info.location.y, day: day)
        return DropProposal(operation: .move)   // .copy setzt ein grünes Plus auf die Uhrzeit
    }

    func dropExited(info: DropInfo) { tray?.exitHover() }

    func dropReminder(at y: CGFloat) -> Bool? {
        guard let tray, let reminder = tray.draggedReminder else { return nil }
        defer { tray.finishDrag(reopen: tray.dragStartedInTray) }
        return commit(ReminderDrag.prefix + reminder.id, y)
    }

    func performDrop(info: DropInfo) -> Bool {
        let y = info.location.y
        if let result = dropReminder(at: y) { return result }
        guard let provider = info.itemProviders(for: [.plainText]).first else {
            tray?.finishDrag(reopen: true)
            return false
        }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            let raw = object as? String
            Task { @MainActor in
                _ = raw.map { commit($0, y) } ?? false
                tray?.finishDrag(reopen: true)
            }
        }
        return true
    }
}

private struct SomedayFilterButton: View {
    @Binding var hideSomeday: Bool

    var body: some View {
        Button { hideSomeday.toggle() } label: {
            NoDateIcon()
                .frame(width: 34, height: 34)
                .background(hideSomeday ? Color.twAccent : .clear, in: Circle())
                .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .foregroundStyle(hideSomeday ? Color.twOnAccent : Color.twTextSecondary)
        .help(hideSomeday ? "Aufgaben ohne Datum einblenden" : "Aufgaben ohne Datum ausblenden")
        .accessibilityLabel(hideSomeday ? "Aufgaben ohne Datum einblenden" : "Aufgaben ohne Datum ausblenden")
    }
}

/// Durchgestrichener Kalender für „kein Datum“; SF Symbols hat keinen fertigen.
private struct NoDateIcon: View {
    var body: some View {
        Image(systemName: Icon.month)
            .overlay { Slash().stroke(style: StrokeStyle(lineWidth: 4, lineCap: .round)).blendMode(.destinationOut) }
            .overlay { Slash().stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round)) }
            .compositingGroup()
    }

    private struct Slash: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }
        }
    }
}
