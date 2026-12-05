#if os(macOS)
import SwiftUI
import SwiftData

/// Mac: Tabs oben (Start · Plan · Kalender · Quests · Rückblick),
/// Timer-Pille in der Toolbar und Einzeltasten-Kürzel wie bei Quest.
/// Den Fokus öffnet die Timer-Pille (oder F); dort zeigt die Leiste nur Zurück (Esc) zu Start.
struct MacRootView: View {
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var showNew = false
    @FocusState private var detailFocused: Bool

    var body: some View {
        @Bindable var app = app
        NavigationStack(path: $app.questPath) { detail }
            // Kleinstes Fenster, in das der Fokus-Timer noch vollständig passt.
            .frame(minWidth: TW.Size.windowMinWidth, minHeight: TW.Size.windowMinHeight)
            // Neuer Stapel je Tab, damit eine geöffnete Quest beim Wechsel nicht stehen bleibt.
            .id(app.section)
            .safeAreaBar(edge: .bottom) { ControlLayer(showPill: false) }
            .focusable()
            .focused($detailFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: .down, action: handleKey)
            .toolbar(removing: .title)
            .toolbar {
                if app.section == .focus {
                    ToolbarItem(placement: .navigation) {
                        Button("Zurück", systemImage: Icon.back) { app.section = .today }
                            .keyboardShortcut(.cancelAction)
                    }
                } else {
                    ToolbarItem(placement: .navigation) {
                        // Erneuter Klick auf „Quests“ führt wie Zurück zur Übersicht.
                        Picker("Bereich", selection: Binding { app.section } set: {
                            app.questPath = []
                            app.section = $0
                        }) {
                            Text("Start").tag(AppState.Section.today)
                            Text("Plan").tag(AppState.Section.plan)
                            Text("Kalender").tag(AppState.Section.calendar)
                            Text("Quests").tag(AppState.Section.quests)
                            Text("Rückblick").tag(AppState.Section.review)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    if timer.isActive {
                        ToolbarItem(placement: .principal) {
                            TimerPill(compact: true) { app.section = .focus }
                                .frame(width: TW.Size.pillMacWidth)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Neue Aufgabe", systemImage: Icon.add) { showNew = true }
                            .keyboardShortcut("n", modifiers: .command)
                    }
                }
            }
            .onAppear { detailFocused = true }
            .onChange(of: app.section) {
                app.questPath = []
                detailFocused = true
            }
            .onChange(of: app.showFocus) { _, show in
                // Timer-Pille und Menüleiste öffnen den Fokus als Bereich im Fenster.
                guard show else { return }
                app.showFocus = false
                app.section = .focus
            }
            .onChange(of: app.showQuickInput) { _, show in
                guard show else { return }
                app.showQuickInput = false
                showNew = true
            }
            .sheet(isPresented: $showNew) { TaskEditSheet(day: app.section == .plan ? nil : .now) }
    }

    @ViewBuilder private var detail: some View {
        switch app.section {
        case .today:
            TodayView()
        case .plan:
            PlanView()
        case .calendar:
            CalendarView()
        case .focus:
            FocusView(platform: .mac) { app.section = .today }
        case .quests:
            QuestsView()
        case .review:
            ReviewView()
        }
    }

    /// Kürzel wie in Quest. Sie wirken nur, wenn kein Textfeld den Fokus hat (Esc löst ihn).
    /// Ansichten: H Start, P Plan, C Kalender, F Fokus, Q Quests, R Rückblick; N neue Aufgabe,
    /// V Sonstiges ein/aus. Unter dem Mauszeiger: Leertaste Timer, X erledigt, T heute, D morgen,
    /// W nächste Woche, ⌘⌫ löschen. Im Fokus: Leertaste startet/pausiert.
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let hovered = app.hoveredTask.flatMap { $0.isDeleted ? nil : $0 }
        if press.modifiers == .command, press.key == .delete, let task = hovered {
            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
            return .handled
        }
        guard press.modifiers.isEmpty else { return .ignored }
        switch press.characters {
        case "h": app.section = .today
        case "p": app.section = .plan
        case "c": app.section = .calendar
        case "f": app.section = .focus
        case "q": app.section = .quests
        case "r": app.section = .review
        case "n": showNew = true
        case "v": app.hideOther.toggle()
        case " " where app.section == .focus:
            timer.togglePause()
        default:
            guard let task = hovered else { return .ignored }
            return handleTaskKey(press, task)
        }
        return .handled
    }

    private func handleTaskKey(_ press: KeyPress, _ task: TaskItem) -> KeyPress.Result {
        switch press.characters {
        case " ":
            timer.isCurrent(task) ? timer.togglePause() : timer.start(task)
        case "x":
            TaskActions.toggleDone(task, timer: timer, toasts: toasts)
        case "t":
            TaskActions.move(task, to: Day.today, toasts: toasts)
        case "d":
            TaskActions.move(task, to: Day.adding(1), toasts: toasts)
        case "w":
            TaskActions.move(task, to: Day.nextWeek, toasts: toasts)
        default:
            return .ignored
        }
        return .handled
    }
}

/// Menüleisten-Symbol mit Restzeit (5.19).
struct MenuBarLabel: View {
    @Environment(TimerStore.self) private var timer
    @State private var now = Date.now

    var body: some View {
        // Kein zeitabhängiger Inhalt (TimerText, TimelineView) im Menüleisten-Label:
        // Damit bleibt AppKit in einer Layout-Schleife hängen und die App friert ein.
        // Stattdessen statischer Text, der einmal pro Sekunde neu berechnet wird.
        Group {
            if timer.isActive {
                HStack(spacing: TW.Space.xxs) {
                    Image(systemName: Icon.menuBar)
                    Text(TWFormat.countdown(timer.usesPomodoro ? timer.remaining(at: now)
                                                               : timer.elapsedToday(at: now)))
                        .monospacedDigit()
                }
            } else {
                Image(systemName: Icon.focus)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                now = .now
            }
        }
    }
}

/// Menüleisten-Fenster mit Timer und Steuerung (5.19).
struct MenuBarTimerPanel: View {
    @Environment(TimerStore.self) private var timer

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            if let task = timer.task {
                HStack(spacing: TW.Space.xs) {
                    if let quest = task.quest { QuestChip(name: quest.name, color: quest.color) }
                    if timer.usesPomodoro {
                        Text(timer.phase == .rest ? "Pause" : "Fokus \(timer.round)/\(timer.rounds)")
                            .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                }
                Text(task.title).font(.twTask).lineLimit(2)
                HStack {
                    TimerText().font(.twMenuBarTime)
                    Spacer()
                    Button(action: timer.clear) {
                        Image(systemName: Icon.stop)
                            .frame(width: TW.Size.menuBarButton, height: TW.Size.menuBarButton)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Timer beenden")
                    Button(action: timer.togglePause) {
                        Image(systemName: timer.isPaused ? Icon.play : Icon.pause)
                            .foregroundStyle(Color.twOnAccent)
                            .frame(width: TW.Size.menuBarButton, height: TW.Size.menuBarButton)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(timer.tint)
                    .accessibilityLabel(timer.isPaused ? "Fortsetzen" : "Pausieren")
                }
            } else {
                Text("Kein Timer läuft").font(.twTask)
                Text("Starte einen Timer an einer Aufgabe.")
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
        }
        .padding(TW.Space.m)
        .frame(width: TW.Size.menuBarWidth)
    }
}
#endif
