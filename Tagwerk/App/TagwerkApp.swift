import SwiftUI
import SwiftData

@main
struct TagwerkApp: App {
    @State private var toasts: ToastCenter
    @State private var timer: TimerStore
    @State private var app = AppState()
    private let container: ModelContainer
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var appDelegate: TagwerkAppDelegate
    #endif

    init() {
        let toasts = ToastCenter()
        _toasts = State(initialValue: toasts)
        let timer = TimerStore(toasts: toasts)
        _timer = State(initialValue: timer)

        // Prototyp: Daten nur lokal auf dem Gerät. Für iCloud-Sync später
        // `cloudKitDatabase: .automatic` setzen und die iCloud-Fähigkeit aktivieren.
        // Neuer Name, weil sich das Schema geändert hat (Tag optional, Reflexion):
        // So startet die App mit frischer Datenbank statt an einer Migration zu scheitern.
        let config = ModelConfiguration("Tagwerk-v2", cloudKitDatabase: .none)
        do {
            container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                           Timebox.self, Habit.self, WeekReflection.self, configurations: config)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }

        let sampleKey = "didInsertSampleData-v2"
        if !UserDefaults.standard.bool(forKey: sampleKey) {
            SampleData.insert(into: container.mainContext)
            UserDefaults.standard.set(true, forKey: sampleKey)
        }
        timer.restore(from: container.mainContext)
        #if os(macOS)
        TagwerkAppDelegate.timer = timer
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
        }
        .modelContainer(container)

        #if os(macOS)
        Settings { SettingsView() }
        #endif
    }
}

#if os(macOS)
/// Nimmt tagwerk://-Links an (Pause-Taste in Vorssaints Insel), ohne ein Fenster zu öffnen.
@MainActor
final class TagwerkAppDelegate: NSObject, NSApplicationDelegate {
    static weak var timer: TimerStore?

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { Self.timer?.handle($0) }
    }
}
#endif

/// Wählt die Navigation je Plattform; Inhalte und Komponenten sind identisch.
struct RootView: View {
    @Environment(TimerStore.self) private var timer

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
        .modifier(ActiveQuestSync())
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
            + [Double(timer.task?.uid.hashValue ?? 0)]
    }

    func body(content: Content) -> some View {
        content.task(id: key) {
            while !Task.isCancelled {
                update()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func update() {
        let now = Date.now
        let running = timeboxes.first { $0.start <= now && now < $0.end }?.quest
        app.activeQuest = (timer.task?.quest ?? running)?.persistentModelID
    }
}

/// Steuerebene unten: Schnelleingabe, Undo-Toast und Timer-Pille (Glas über soliden Inhalten).
struct ControlLayer: View {
    var showPill = true
    @Namespace private var dockGlassSpace
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var usesSideTray: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if app.selecting || app.section == .focus || app.planInputActive ||
                (sizeClass == .compact && app.focusedTaskInput != nil && !app.showQuickInput) {
                // Mehrfachauswahl und Fokus-Ansicht (Mac) ersetzen Plus und Schnelleingabe.
            } else if app.showQuickInput {
                QuickInputBar(presetQuest: app.section == .quests ? app.questPath.last : nil) { app.showQuickInput = false }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                // Schwebendes Plus unten rechts, über Toast und Timer-Pille.
                HStack(alignment: .bottom) {
                    // Reserviert die offene Ablagehöhe, damit ihre nach oben wachsenden Karten Touches abfangen.
                    if app.tray.isShown && !usesSideTray {
                        Color.clear.frame(width: AblageTray.chipSize.width,
                                          height: app.tray.state == .open ||
                                            (app.tray.state == .dragging && app.tray.dragStartedInTray)
                                            ? AblageTray.openHeight : AblageTray.chipSize.height)
                    }
                    if app.section == .today { HabitButton(mode: .today) }
                    if app.section == .plan { HabitButton(mode: .week) }
                    Spacer(minLength: 0)
                    // Bei offener Ablage weicht das Plus (skaliert und blendet aus).
                    let trayOpen = app.tray.isShown && app.tray.state == .open
                    Button { app.showQuickInput = true } label: {
                        Image(systemName: Icon.add)
                            .font(.twSection)
                            .frame(width: TW.Size.addButton, height: TW.Size.addButton)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(.twAccent)
                    .scaleEffect(trayOpen ? 0.6 : 1)
                    .opacity(trayOpen ? 0 : 1)
                    .allowsHitTesting(!trayOpen)
                    .accessibilityLabel("Neu")
                }
                .overlay(alignment: .bottomLeading) {
                    if app.tray.isShown && !usesSideTray {
                        AblageTray(model: app.tray, glassSpace: dockGlassSpace).zIndex(1)
                    }
                }
            }
            if let toast = toasts.current {
                UndoToast(message: toast.message, canUndo: toast.undo != nil) { toasts.undoCurrent() }
            }
            if app.selecting {
                SelectionBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if showPill && timer.isActive && !app.selecting {
                TimerPill { app.showFocus = true }
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, TW.Space.m)
        .padding(.bottom, TW.Space.xs)
        .animation(TW.Motion.morph, value: timer.isActive)
        .animation(TW.Motion.standard, value: app.showQuickInput)
        .animation(TW.Motion.standard, value: app.selecting)
        .animation(TW.Motion.resolve(TW.Motion.morph, reduceMotion: reduceMotion), value: app.tray.state)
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
                .foregroundStyle(targetedDay == offset ? Color.white : Color.twTextPrimary)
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
                toasts.show("Keine offene Aufgabe ohne Tag in „\(quest.name)“")
                return false
            }
            TaskActions.move(task, to: day, toasts: toasts)
            return true
        }
        guard let task = app.tray.draggedTask ?? task(uid: raw) else { return false }
        guard !task.isDone else { return false }
        TaskActions.move(task, to: day, toasts: toasts)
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
