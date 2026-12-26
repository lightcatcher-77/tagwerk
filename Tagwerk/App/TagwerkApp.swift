import SwiftUI
import SwiftData

@main
struct TagwerkApp: App {
    @State private var toasts: ToastCenter
    @State private var timer: TimerStore
    @State private var app: AppState
    private let container: ModelContainer
    static private(set) var cloudSync: CloudSync?
    /// App und Siri verwenden denselben lokalen Kontext und dieselbe Store-Datei.
    static let sharedContainer: ModelContainer = {
        let config = ModelConfiguration("Tagwerk-v2", cloudKitDatabase: .private("iCloud.com.lightcatcher77.tagwerk"))
        do {
            let schema = Schema([Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                 Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self])
            let local = ModelConfiguration(config.name, url: config.url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [local])
            cloudSync = CloudSync {
                try ModelContainer(for: schema, configurations: [config])
            }
            return container
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }
    }()
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var appDelegate: TagwerkAppDelegate
    #else
    @UIApplicationDelegateAdaptor private var appDelegate: TagwerkAppDelegate
    #endif

    /// Beim Umschalten des Designs wird die Ansicht neu aufgebaut, damit alle Tokens neu gelesen werden.
    @AppStorage(SettingKey.designStyle) private var designStyle = DesignStyle.classic.rawValue
    @AppStorage(SettingKey.dayStartMinutes) private var dayStartMinutes = 0

    init() {
        #if DEBUG
        TheoSync.importDebugPairing()
        #endif
        DayStartSync.start()
        Font.registerTagwerkFonts()
        #if os(iOS)
        Font.applyNavigationTitleFont()
        #endif
        let toasts = ToastCenter()
        _toasts = State(initialValue: toasts)
        let timer = TimerStore(toasts: toasts)
        _timer = State(initialValue: timer)
        let app = AppState()
        _app = State(initialValue: app)

        container = Self.sharedContainer

        timer.restore(from: container.mainContext)
        #if os(macOS)
        TagwerkAppDelegate.timer = timer
        TagwerkAppDelegate.appState = app
        #endif

        #if os(iOS)
        // Knöpfe der Live-Aktivität; die App läuft dafür evtl. nur im Hintergrund,
        // daher sofort speichern.
        let context = container.mainContext
        TimerControlIntent.handler = { action in
            switch action {
            case .togglePause: timer.togglePause()
            case .stop: timer.clear()
            case .complete:
                if let task = timer.task { TaskActions.toggleDone(task, timer: timer, toasts: toasts) }
            }
            try? context.save()
            await timer.liveActivityUpdate?.value
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(toasts)
                .environment(timer)
                .environment(app)
                .tint(.twAccent)
                .font(.twBody) // Standard für Texte ohne eigene Schrift (Obsidian: Nunito Sans)
                .id("\(designStyle)-\(dayStartMinutes)")
                #if os(iOS)
                .onChange(of: designStyle) { Font.applyNavigationTitleFont() }
                #endif
        }
        .modelContainer(container)
        #if os(macOS)
        .commands { KeyboardShortcutsCommands(app: app) }
        #endif

        #if os(macOS)
        Settings { SettingsView() }
        Window("Tastaturkurzbefehle", id: "keyboard-shortcuts") {
            KeyboardShortcutsView()
        }
        .defaultSize(width: 560, height: 680)
        #endif
    }
}

#if os(macOS)
/// Nimmt tagwerk://-Links an (Pause-Taste in Vorssaints Insel), ohne ein Fenster zu öffnen.
@MainActor
final class TagwerkAppDelegate: NSObject, NSApplicationDelegate {
    static weak var timer: TimerStore?
    static weak var appState: AppState?

    // KI-Deck rechnet zwischen Änderungen ab diesem Zeitpunkt selbst weiter.
    private func publishDeckFocus() {
        guard let timer = Self.timer else { return }
        let status: [String: Any] = withObservationTracking {
            let now = Date.now
            let elapsed = timer.elapsedToday(at: now)
            let countdown = timer.usesPomodoro
            let state = timer.isRunning ? "running" : !timer.isActive ? "idle" : elapsed > 0 ? "paused" : "ready"
            return ["title": timer.task?.title ?? "", "state": state,
                    "seconds": countdown ? timer.remaining(at: now) : elapsed,
                    "timestamp": now.timeIntervalSince1970, "countdown": countdown,
                    "rest": countdown && timer.phase == .rest]
        } onChange: { [weak self] in
            Task { @MainActor in self?.publishDeckFocus() }
        }
        let name = "com.lightcatcher77.tagwerk.focus.\(ProcessInfo.processInfo.processIdentifier)"
        let board = NSPasteboard(name: .init(name))
        board.clearContents()
        board.setPropertyList(status, forType: .init("com.lightcatcher77.tagwerk.focus"))
    }

    private func openDeckFocus() {
        Self.appState?.section = .focus
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet && $0.isVisible }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
        } else {
            NSApp.sendAction(#selector(NSDocumentController.newDocument(_:)), to: nil, from: nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.registerForRemoteNotifications()
        publishDeckFocus()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // SwiftUI würde für den Link zusätzlich ein Fenster der WindowGroup öffnen.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleLink(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL)
        )
    }

    @objc private func handleLink(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let link = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: link) else { return }
        if url.scheme == "tagwerk", url.host == "focus" {
            switch url.path {
            case "/show": openDeckFocus(); return
            case "/toggle":
                Self.timer?.handle(url)
                if Self.timer?.isActive == false { openDeckFocus() }
                return
            case "/stop" where Self.appState?.section == .focus:
                Self.appState?.section = .today
            default: break
            }
        }
        Self.timer?.handle(url)
    }
}
#else
final class TagwerkAppDelegate: NSObject, UIApplicationDelegate {
    static var phoneOrientations: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? Self.phoneOrientations : .all
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }
}
#endif

/// Wählt die Navigation je Plattform; Inhalte und Komponenten sind identisch.
struct RootView: View {
    @Query(sort: [SortDescriptor(\TimerCommand.issuedAt), SortDescriptor(\TimerCommand.tieBreaker)])
    private var timerCommands: [TimerCommand]
    @Query private var timerTasks: [TaskItem]
    @Environment(TimerStore.self) private var timer
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.appearsActive) private var appearsActive
    #endif
    @Environment(\.modelContext) private var modelContext
    private let deviceCalendars = DeviceCalendarStore.shared

    /// CloudKit kann Befehl und zugehörige Aufgabe in getrennten Änderungen liefern.
    private struct TimerSyncState: Equatable {
        var id: String?
        var issuedAt: Date?
        var taskUID: UUID?
        var taskPresent: Bool
        var taskDone: Bool
        var running: Bool
        var pomodoro: Bool
        var rest: Bool
        var round: Int
        var rounds: Int
        var focusLength: Double
        var restLength: Double
        var remaining: Double?
    }

    private var timerSyncState: TimerSyncState {
        let command = timerCommands.last
        let item = command?.taskUID.flatMap { uid in timerTasks.first { $0.uid == uid } }
        return TimerSyncState(id: command?.tieBreaker, issuedAt: command?.issuedAt,
                              taskUID: command?.taskUID, taskPresent: item != nil,
                              taskDone: item?.isDone ?? false, running: command?.running ?? false,
                              pomodoro: command?.pomodoro ?? false, rest: command?.rest ?? false,
                              round: command?.round ?? 0, rounds: command?.rounds ?? 0,
                              focusLength: command?.focusLength ?? 0, restLength: command?.restLength ?? 0,
                              remaining: command?.remaining)
    }

    /// Am Mac bleibt `scenePhase` auch hinter anderen Apps auf `.active`.
    private var isInFront: Bool {
        #if os(macOS)
        scenePhase == .active && appearsActive
        #else
        scenePhase == .active
        #endif
    }

    var body: some View {
        Group {
            #if os(iOS)
            PhoneRootView()
            #else
            MacRootView()
            #endif
        }
        .sensoryFeedback(trigger: timer.task?.persistentModelID) { _, new in
            new == nil ? .stop : .start
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    try await TheoSync.shared.sync(context: modelContext)
                    if TheoSync.secret() != nil && UserDefaults.standard.string(forKey: TheoSync.urlKey)?.isEmpty == false {
                        TheoSync.shared.lastSuccess = .now
                        TheoSync.shared.hasError = false
                    }
                } catch {
                    TheoSync.shared.hasError = true
                    print("Theo-Abgleich fehlgeschlagen: \(error)")
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
        // Startet bei Rückkehr in die App und bei jedem neuen Timer-Befehl neu und fragt dann sofort nach.
        .task(id: "\(scenePhase) \(isInFront) \(timerCommands.last?.tieBreaker ?? "")") {
            guard scenePhase != .background else { return }
            await TagwerkApp.cloudSync?.watch(in: modelContext, lastCommand: timerCommands.last?.issuedAt,
                                              active: isInFront)
        }
        .modifier(ActiveQuestSync())
        .modifier(SiriQuestSync())
        .modifier(PastCaptureSheet())
        // Auch nachträglich eingetroffene Befehlsfelder und Aufgabenänderungen übernehmen.
        .onChange(of: timerSyncState, initial: true) { timer.refresh() }
        .task(id: scenePhase) {
            guard scenePhase != .background else { return }
            if scenePhase == .active {
                NSUbiquitousKeyValueStore.default.synchronize()
                timer.refresh()
                DeviceReminderStore.shared.refresh()
                await SystemFocusFilter.shared.refresh()
            }
            while !Task.isCancelled {
                deviceCalendars.refreshIfNeeded()
                try? await Task.sleep(for: .seconds(max(1, deviceCalendars.secondsUntilRefresh)))
            }
        }
    }
}

/// Hält AppState.activeQuest aktuell: Quest des laufenden Timers, sonst der gerade laufenden Timebox.
private struct ActiveQuestSync: ViewModifier {
    @Environment(TimerStore.self) private var timer
    @Environment(AppState.self) private var app
    @Query private var timeboxes: [Timebox]

    /// Ändert sich bei neuer Timebox, verschobenen Zeiten oder anderem Timer-Ziel.
    private var key: [Double] {
        timeboxes.flatMap { [$0.start.timeIntervalSince1970, $0.end.timeIntervalSince1970] }
            + [Double(timer.task?.uid.hashValue ?? 0), timer.isRunning ? 1 : 0]
    }

    func body(content: Content) -> some View {
        content.task(id: key) {
            while !Task.isCancelled {
                update()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        // Startet ein Timer (auch auf einem anderen Gerät), gilt wieder der Filter auf seine Quest.
        .onChange(of: timer.isRunning ? timer.task?.uid : nil) { _, started in
            guard started != nil else { return }
            app.questFilter = nil
            app.autoFilterOff = false
        }
    }

    private func update() {
        let now = Date.now
        let running = timeboxes.first { $0.start <= now && now < $0.end }?.quest
        app.activeQuest = ((timer.isRunning ? timer.task?.quest : nil) ?? running)?.persistentModelID
    }
}

/// Steuerebene unten: Schnelleingabe, Undo-Toast und Timer-Pille (Glas über soliden Inhalten).
struct ControlLayer: View {
    var showPill = true
    /// Auf dem iPhone hat jeder Tab seine eigene Steuerebene; nur die sichtbare klappt die Ablage auf.
    var isActive = true
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }) private var quests: [Quest]
    @Namespace private var dockGlassSpace
    #if os(iOS)
    @State private var keyboardVisible = false
    #endif
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var usesSideTray: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    private var hidesAddButton: Bool {
        app.selecting || app.section == .focus || app.planInputActive ||
            (app.section == .review && !app.habitPath.isEmpty) ||
            (sizeClass == .compact && app.focusedTaskInput != nil && !app.showQuickInput)
    }

    private var pillVisible: Bool {
        showPill && timer.isActive && app.section != .focus && !app.selecting && !isKeyboardVisible
    }

    private var trayState: PlannedTray { app.tray.state(isActive: isActive) }

    private var trayExpanded: Bool {
        trayState == .open || (trayState == .dragging && app.tray.dragStartedInTray)
    }

    /// iPhone: Die geschlossene Ablage steht links neben der Timer-Pille. Offen braucht sie die ganze Breite und liegt darüber,
    /// ebenso bei Bedienungshilfen-Schriftgrößen, weil beide dann nicht nebeneinander passen.
    private var trayBesidePill: Bool {
        pillVisible && app.tray.isShown && !usesSideTray && !trayExpanded &&
            !hidesAddButton && !app.showQuickInput && app.section != .review && !dynamicTypeSize.isAccessibilitySize
    }

    /// Abstand von der Plus-Zeile hinunter zur Pillen-Zeile, samt Toast dazwischen.
    private var trayOffset: CGFloat {
        guard trayBesidePill else { return 0 }
        let toast = toasts.current != nil && !app.tray.isDragging ? TW.Size.toastHeight + TW.Space.xs : 0
        return TW.Size.pillPhone + TW.Space.xs + toast
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if hidesAddButton {
                // Mehrfachauswahl, Fokus-Ansicht (Mac) und Habit-Unterseiten ersetzen Plus und Schnelleingabe.
            } else if app.showQuickInput {
                QuickInputBar(presetQuest: app.section == .quests ? app.questPath.last :
                    (app.section == .today ? quests.first { $0.persistentModelID == app.effectiveQuestFilter } : nil)) { app.showQuickInput = false }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if app.section != .review {   // Im Rückblick läge es auf den Karten.
                // Schwebendes Plus unten rechts, über Toast und Timer-Pille.
                HStack(alignment: .bottom) {
                    // Reserviert die offene Ablagehöhe, damit ihre nach oben wachsenden Karten Touches abfangen.
                    if app.tray.isShown && !usesSideTray {
                        Color.clear.frame(width: AblageTray.chipSize.width,
                                          height: trayExpanded
                                            ? app.tray.openHeight : AblageTray.chipSize.height)
                    }
                    Spacer(minLength: 0)
                    // Bei offener Ablage weicht das Plus (skaliert und blendet aus).
                    let trayOpen = app.tray.isShown && trayState == .open
                    Button { app.showQuickInput = true } label: {
                        Image(systemName: Icon.add)
                            .font(.twSection)
                            .frame(width: TW.Size.addButton, height: TW.Size.addButton)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .twHoverHighlight(in: Circle())
                    .tint(.twAccent)
                    .scaleEffect(trayOpen ? 0.6 : 1)
                    .opacity(trayOpen ? 0 : 1)
                    .animation(TW.Motion.resolve(TW.Motion.trayPlus(open: trayOpen), reduceMotion: reduceMotion), value: trayOpen)
                    .allowsHitTesting(!trayOpen)
                    .accessibilityHidden(trayOpen)
                    .accessibilityLabel("Aufgabe oder Habit hinzufügen")
                }
                .overlay(alignment: .bottomLeading) {
                    if app.tray.isShown && !usesSideTray {
                        AblageTray(model: app.tray, isActive: isActive, glassSpace: dockGlassSpace)
                            .offset(y: trayOffset)
                            .zIndex(1)
                    }
                }
            }
            if let toast = toasts.current, !app.tray.isDragging {
                UndoToast(message: toast.message, canUndo: toast.undo != nil) { toasts.undoCurrent() }
            }
            if app.selecting {
                SelectionBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if pillVisible {
                TimerPill(alignment: trayBesidePill ? .trailing : .center) { app.showFocus = true }
                    .padding(.leading, trayBesidePill ? AblageTray.chipSize.width + TW.Space.xs : 0)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, TW.Space.m)
        .padding(.bottom, TW.Space.xs)
        .animation(reduceMotion ? nil : TW.Motion.morph, value: timer.isActive)
        .animation(reduceMotion ? nil : TW.Motion.standard, value: app.showQuickInput)
        .animation(reduceMotion ? nil : TW.Motion.standard, value: app.selecting)
        .animation(TW.Motion.resolve(TW.Motion.morph, reduceMotion: reduceMotion), value: trayState)
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        #endif
    }

    private var isKeyboardVisible: Bool {
        #if os(iOS)
        keyboardVisible
        #else
        false
        #endif
    }
}

#if os(iOS)
/// Schmale Ziel-Leiste am oberen Rand, solange eine Karte gezogen wird.
struct TargetDock: View {
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var targetedDay: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            Text("Ablegen auf").font(.twCaption.weight(.semibold)).foregroundStyle(Color.twTextSecondary)
                .padding(.leading, TW.Space.xs)
            HStack(spacing: TW.Space.xxs) {
                dayTargets(count: 5)
            }
        }
        .padding(TW.Space.s)
        .twGlass(in: RoundedRectangle.tw(TW.Radius.panel))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .sensoryFeedback(.selection, trigger: targetedDay) { _, day in day != nil }
    }

    @ViewBuilder private func dayTargets(count: Int) -> some View {
        ForEach(0..<count, id: \.self) { offset in
            let day = Day.adding(offset)
            Text(dayLabel(day))
                .font(.twCaption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(targetedDay == offset ? Color.twOnAccent : Color.twTextPrimary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(targetedDay == offset ? Color.twAccent : Color.twSurface1, in: Capsule())
                .overlay(Capsule().strokeBorder(targetedDay == offset ? Color.twAccent : Color.twHairline))
                .contentShape(Capsule())
                .onDrop(of: [.plainText], delegate: TargetDayDropDelegate(
                    hover: { targeted in
                        if targeted { targetedDay = offset }
                        else if targetedDay == offset { targetedDay = nil }
                    },
                    commit: { raw in
                        let moved = place(raw, on: day)
                        targetedDay = nil
                        app.tray.finishDrag(reopen: !moved)
                    }))
        }
    }

    private func dayLabel(_ day: Date) -> String {
        switch Calendar.current.dateComponents([.day], from: Day.today, to: day).day {
        case 0: "Heute"
        case 1: "Morgen"
        default: day.formatted(.dateTime.weekday(.abbreviated).day())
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
        guard let task = app.tray.draggedTask ?? task(uid: raw) else { return false }
        guard !task.isDone else { return false }
        app.tray.moveTasks(task, to: day, toasts: toasts)
        return true
    }

    private func task(uid raw: String) -> TaskItem? {
        guard let uid = UUID(uuidString: raw) else { return nil }
        return try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })).first
    }
}

private struct TargetDayDropDelegate: DropDelegate {
    let hover: (Bool) -> Void
    let commit: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.plainText]) }
    func dropEntered(info: DropInfo) { hover(true) }
    func dropExited(info: DropInfo) { hover(false) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        hover(true)
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String else { return }
            Task { @MainActor in commit(raw) }
        }
        return true
    }
}
#endif
