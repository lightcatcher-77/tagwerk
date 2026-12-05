import SwiftUI
import SwiftData

@main
struct TagwerkApp: App {
    @State private var toasts: ToastCenter
    @State private var timer: TimerStore
    @State private var app = AppState()
    private let container: ModelContainer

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
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app

    /// Habit-Knopf je Bereich: Start, Plan und geöffnete Quest.
    private var habitMode: HabitPanel.Mode? {
        switch app.section {
        case .today: .today
        case .plan: .week
        case .quests: app.questPath.last.map { .quest($0) }
        default: nil
        }
    }

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            // Geplant-Ablage im Kalender: offen über den Knöpfen, zu als Chip (iOS: links neben dem Plus).
            if app.tray.isShown && app.tray.state == .open && !app.selecting {
                PlannedTrayPanel(model: app.tray)
            }
            #if os(macOS)
            if app.tray.showsChip && !app.selecting {
                HStack { PlannedTrayChip(model: app.tray); Spacer(minLength: 0) }
            }
            #endif
            #if os(iOS)
            // Auf dem Mac steht die Schnelleingabe fest unter „Heute“.
            if app.selecting {
                // Mehrfachauswahl ersetzt Plus und Schnelleingabe.
            } else if app.showQuickInput {
                QuickInputBar(presetQuest: app.section == .quests ? app.questPath.last : nil) { app.showQuickInput = false }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if showPill {
                // Schwebendes Plus unten rechts, über Toast und Timer-Pille; Habits gegenüber links.
                HStack {
                    if app.tray.showsChip { PlannedTrayChip(model: app.tray) }
                    if let habitMode { HabitButton(mode: habitMode) }
                    Spacer(minLength: 0)
                    // Bei offener Ablage blendet das Plus aus.
                    if app.tray.state != .open || !app.tray.isShown {
                    Button { app.showQuickInput = true } label: {
                        Image(systemName: Icon.add)
                            .font(.twSection)
                            .frame(width: TW.Size.addButton, height: TW.Size.addButton)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(.twAccent)
                    .accessibilityLabel("Neu")
                    }
                }
            }
            #endif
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
        .animation(TW.Motion.morph, value: app.tray.state)
    }
}
