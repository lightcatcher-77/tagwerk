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
            if app.selecting || app.section == .focus {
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
                                          height: app.tray.state == .open || app.tray.state == .dragging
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
                .overlay(alignment: .bottom) {
                    #if os(iOS)
                    if app.tray.state == .dragging {
                        if sizeClass == .compact {
                            TargetDock(glassSpace: dockGlassSpace).offset(y: -TW.Size.addButton - TW.Space.m)
                        } else {
                            PlanningQuickDropPopover(showUnscheduled: app.section == .plan)
                                .offset(y: -TW.Size.addButton - TW.Space.m)
                        }
                    }
                    #endif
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
/// Ziel-Dock während eines Zugs aus der Ablage. Das reguläre Tab-Menü bleibt per Spring-Loading erreichbar.
private struct TargetDock: View {
    let glassSpace: Namespace.ID
    @Environment(AppState.self) private var app
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var compact: Bool { sizeClass == .compact && (app.section == .plan || app.section == .calendar) }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: TW.Space.xs) {
                    dayTargets(count: 4, startingAt: 1)
                    sectionTarget(app.section == .plan ? .calendar : .plan)
                }
            } else {
                VStack(spacing: TW.Space.xs) {
                    Text("Ablegen auf").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    HStack(spacing: TW.Space.xs) { dayTargets(count: 5, startingAt: 0) }
                    HStack(spacing: TW.Space.xs) {
                        sectionTarget(.plan)
                        sectionTarget(.calendar)
                    }
                }
            }
        }
        .padding(.horizontal, TW.Space.s).padding(.vertical, TW.Space.xs)
        .twGlass(in: RoundedRectangle.tw(compact ? 24 : 30))
        .glassEffectID("ablage", in: glassSpace)
        .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
    }

    @ViewBuilder private func dayTargets(count: Int, startingAt start: Int) -> some View {
        ForEach(0..<count, id: \.self) { offset in
                let day = Day.adding(start + offset)
                Text(dayLabel(day))
                    .font(.twMeta.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(Color.twTextPrimary)
                    .frame(minWidth: compact ? 40 : 48, minHeight: 40)
                    .background(Color.twSurface1, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.twHairline))
                    .dropDestination(for: String.self) { items, _ in
                        guard let raw = items.first else { return false }
                        let moved = place(raw, on: day)
                        app.tray.finishDrag(reopen: !moved)
                        return moved
                    }
            }
    }

    private func sectionTarget(_ section: AppState.Section) -> some View {
        let title = section == .plan ? "Plan" : "Kalender"
        let icon = section == .plan ? Icon.week : Icon.calendar
        return Label(title, systemImage: icon)
            .font(.twMeta.weight(.semibold)).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Color.twSurface1, in: Capsule())
            .springLoadingBehavior(.enabled)
            .onTapGesture { app.section = section }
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
#endif
