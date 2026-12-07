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
    @FocusState private var detailFocused: Bool
    @State private var hoveredSection: AppState.Section?
    @State private var showAblageSidebar = false

    var body: some View {
        @Bindable var app = app
        // Unten Platz für Plus und Habit-Knopf; der Kalender regelt seine Zeitachse selbst.
        HStack(spacing: 0) {
            if showAblageSidebar {
                AblageSidePanel(model: app.tray)
                    .frame(width: 190)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            NavigationStack(path: $app.questPath) {
                detail.contentMargins(.bottom, app.section == .calendar ? 0 : TW.Size.addButton + TW.Space.m,
                                      for: .scrollContent)
            }
                // Neuer Stapel je Tab, damit eine geöffnete Quest beim Wechsel nicht stehen bleibt.
                .id(app.section)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                            HStack(spacing: 4) {
                                Button {
                                    withAnimation(TW.Motion.standard) { showAblageSidebar.toggle() }
                                } label: {
                                    Image(systemName: Icon.sidebar)
                                        .font(.system(size: 20, weight: .medium))
                                        .frame(width: 52, height: 52)
                                        .modifier(MacToolbarSelectionGlass(isSelected: showAblageSidebar))
                                }
                                .buttonStyle(.plain)
                                .help(showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden")
                                .accessibilityLabel(showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden")
                                sectionButton("Start", .today)
                                sectionButton("Plan", .plan)
                                sectionButton("Kalender", .calendar)
                                sectionButton("Quests", .quests)
                                sectionButton("Rückblick", .review)
                            }
                            .frame(height: 52)
                            // Tahoe zieht die native Glasgruppe unter die Toolbar-Mitte;
                            // der Inhalt sitzt sonst sichtbar zu hoch in der Kapsel.
                            .offset(y: 7)
                        }
                        if timer.isActive {
                            ToolbarItem(placement: .principal) {
                                TimerPill(compact: true) { app.section = .focus }
                                    .frame(width: TW.Size.pillMacWidth)
                            }
                            .sharedBackgroundVisibility(.hidden)
                        }
                    }
                }
        }
            // Kleinstes Fenster, in das der Fokus-Timer noch vollständig passt.
            .frame(minWidth: TW.Size.windowMinWidth, minHeight: TW.Size.windowMinHeight)
            .safeAreaBar(edge: .bottom) { ControlLayer(showPill: false) }
            .focusable()
            .focused($detailFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: .down, action: handleKey)
            .onAppear {
                detailFocused = true
            }
            .onChange(of: app.section) {
                app.questPath = []
                detailFocused = true
            }
            .onChange(of: app.showFocus) { _, show in
                // Die Timer-Pille öffnet den Fokus als Bereich im Fenster.
                guard show else { return }
                app.showFocus = false
                app.section = .focus
            }
    }

    private func sectionButton(_ title: String, _ section: AppState.Section) -> some View {
        Button {
            app.questPath = []
            app.section = section
        } label: {
            Text(title)
                .font(.twBody.weight(app.section == section ? .semibold : .medium))
                .foregroundStyle(app.section == section ? Color.twTextPrimary : Color.twTextSecondary)
                .padding(.horizontal, TW.Space.m).frame(height: 48)
                .modifier(MacToolbarSelectionGlass(isSelected: app.section == section))
        }
        .buttonStyle(.plain)
        .springLoadingBehavior(.enabled)
        .onHover { inside in
            if inside && app.tray.isDragging { hoveredSection = section }
            else if hoveredSection == section { hoveredSection = nil }
        }
        .popover(isPresented: Binding(
            get: { app.tray.isDragging && hoveredSection == section },
            set: { if !$0 && hoveredSection == section { hoveredSection = nil } }
        ), arrowEdge: .bottom) {
            PlanningQuickDropPopover(showUnscheduled: section == .plan)
        }
    }

    @ViewBuilder private var detail: some View {
        switch app.section {
        case .today:
            TodayView()
        case .plan:
            PlanView()
        case .calendar:
            CalendarView().padding(.top, TW.Space.xs)
        case .focus:
            FocusView(platform: .mac) { app.section = .today }
        case .quests:
            QuestsView()
        case .review:
            ReviewView()
        }
    }

    /// Kürzel wie in Quest. Sie wirken nur, wenn kein Textfeld den Fokus hat (Esc löst ihn).
    /// Ansichten: H Start, P Plan, C Kalender, F Fokus, Q Quests, R Rückblick; N neue Aufgabe (schwebende Schnelleingabe, ⌘N ebenso),
    /// V Sonstiges ein/aus. Unter dem Mauszeiger: Leertaste Timer, X erledigt, T heute, D morgen,
    /// W nächste Woche, ⌘⌫ löschen. Im Fokus: Leertaste startet/pausiert.
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let hovered = app.hoveredTask.flatMap { $0.isDeleted ? nil : $0 }
        if press.modifiers == .command, press.key == .delete, let task = hovered {
            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
            return .handled
        }
        if press.modifiers == .command, press.characters == "n" {
            app.showQuickInput = true
            return .handled
        }
        if press.key == .escape, app.selecting {
            app.endSelection()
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
        case "n": app.showQuickInput = true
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

private struct MacToolbarSelectionGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let isSelected: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isSelected {
            content
                .background {
                    Group {
                        if reduceTransparency {
                            Capsule().fill(Color.twSurface2)
                        } else {
                            Capsule()
                                .fill(.ultraThinMaterial)
                                .overlay {
                                    Capsule().fill(Color.twAccent.opacity(0.10))
                                }
                                .overlay {
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [.white.opacity(0.14), .white.opacity(0.015)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                }
                        }
                    }
                    .frame(height: 38)
                    .padding(.horizontal, 5)
                }
                .overlay {
                    Capsule()
                        .strokeBorder(Color.twTextPrimary.opacity(0.14), lineWidth: 0.75)
                        .frame(height: 38)
                        .padding(.horizontal, 5)
                        .allowsHitTesting(false)
                }
        } else {
            content
        }
    }
}
#endif
