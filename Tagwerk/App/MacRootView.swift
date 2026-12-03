#if os(macOS)
import SwiftUI
import SwiftData

/// Mac: Seitenleiste wie Quest (Heute, Woche planen, Fokus, Logbuch, Rückblick, Quests),
/// Timer-Pille in der Toolbar und Einzeltasten-Kürzel auf der Aufgabe unter dem Mauszeiger.
struct MacRootView: View {
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @Query private var tasks: [TaskItem]
    @State private var showNew = false
    @FocusState private var detailFocused: Bool

    private var openTodayCount: Int {
        tasks.filter { task in
            guard !task.isDone, let day = task.day else { return false }
            return day <= Day.today
        }.count
    }

    /// Seitenleiste bindet an den gemeinsamen Bereich.
    private var selection: Binding<AppState.Section?> {
        Binding { app.section } set: { if let new = $0 { app.section = new } }
    }

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            List(selection: selection) {
                Label("Heute", systemImage: Icon.today)
                    .badge(openTodayCount)
                    .tag(AppState.Section.today)
                Label("Woche planen", systemImage: Icon.week)
                    .tag(AppState.Section.plan)
                Button { app.showFocus = true } label: {
                    Label("Fokus", systemImage: Icon.focus)
                }
                .buttonStyle(.plain)
                Label("Logbuch", systemImage: Icon.logbook)
                    .tag(AppState.Section.logbook)
                Label("Rückblick", systemImage: Icon.review)
                    .tag(AppState.Section.review)
                Label("Alle Quests", systemImage: Icon.quests)
                    .tag(AppState.Section.quests)
                Section("Quests") {
                    ForEach(quests) { quest in
                        HStack(spacing: TW.Space.xs) {
                            Circle().fill(quest.color.color)
                                .frame(width: TW.Size.sidebarDot, height: TW.Size.sidebarDot)
                            Text(quest.name).lineLimit(1)
                            Spacer()
                            Text(TWFormat.percent(quest.progress))
                                .font(.twCaption).monospacedDigit()
                                .foregroundStyle(Color.twTextSecondary)
                        }
                        .tag(AppState.Section.quest(quest))
                    }
                }
            }
            .navigationSplitViewColumnWidth(TW.Size.sidebarWidth)
        } detail: {
            NavigationStack { detail }
                .safeAreaInset(edge: .bottom) { ControlLayer(showPill: false) }
                .focusable()
                .focused($detailFocused)
                .focusEffectDisabled()
                .onKeyPress(phases: .down, action: handleKey)
        }
        .toolbar {
            if timer.isActive {
                ToolbarItem(placement: .principal) {
                    TimerPill(compact: true) { app.showFocus = true }
                        .frame(width: TW.Size.pillMacWidth)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Fokus", systemImage: Icon.focus) { app.showFocus = true }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Neu", systemImage: Icon.add) { showNew = true }
                    .keyboardShortcut("n", modifiers: .command)
            }
        }
        .onAppear { detailFocused = true }
        .onChange(of: app.showQuickInput) { _, show in
            // Auf dem Mac steht die Schnelleingabe fest unter „Heute“; sonst das Formular.
            guard show else { return }
            app.showQuickInput = false
            if app.section != .today { showNew = true }
        }
        .onChange(of: quests.count) {
            // Gelöschte oder abgeschlossene Quest nicht weiter anzeigen.
            if case .quest(let q) = app.section,
               !quests.contains(where: { $0.persistentModelID == q.persistentModelID }) {
                app.section = .quests
            }
        }
        .sheet(isPresented: $showNew) { TaskEditSheet(day: app.section == .plan ? nil : .now) }
        .sheet(isPresented: $app.showFocus) {
            FocusView(platform: .mac)
                .frame(minWidth: TW.Size.focusWindowWidth, minHeight: TW.Size.focusWindowHeight)
        }
    }

    @ViewBuilder private var detail: some View {
        switch app.section {
        case .today:
            TodayView()
        case .plan:
            PlanView()
        case .logbook:
            LogbookView().frame(maxWidth: TW.Size.listMaxWidth)
        case .review:
            ReviewView()
        case .quests:
            QuestsView()
        case .quest(let quest):
            QuestDetailView(quest: quest).frame(maxWidth: TW.Size.listMaxWidth)
        }
    }

    /// Kürzel wie in Quest: Leertaste Timer, X erledigt, T heute, D morgen, W nächste Woche.
    /// Sie wirken nur, wenn kein Textfeld den Fokus hat (sonst erreicht der Tastendruck die Liste nicht).
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isEmpty, let task = app.hoveredTask, !task.isDeleted else { return .ignored }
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
    var body: some View {
        if timer.isActive {
            HStack(spacing: TW.Space.xxs) {
                Image(systemName: Icon.menuBar)
                TimerText().monospacedDigit()
            }
        } else {
            Image(systemName: Icon.focus)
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
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), interactive: true)
                    .accessibilityLabel("Timer beenden")
                    Button(action: timer.togglePause) {
                        Image(systemName: timer.isPaused ? Icon.play : Icon.pause)
                            .foregroundStyle(Color.twOnAccent)
                            .frame(width: TW.Size.menuBarButton, height: TW.Size.menuBarButton)
                    }
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), tint: timer.tint, interactive: true)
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
