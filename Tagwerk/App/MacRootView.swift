#if os(macOS)
import SwiftUI
import SwiftData
import AppKit

/// Mac: Tabs oben (Start · Plan · Kalender · Quests · Rückblick),
/// Timer-Pille in der Toolbar und Einzeltasten-Kürzel wie bei Quest.
/// Den Fokus öffnet die Timer-Pille (oder F); dort zeigt die Leiste nur Zurück (Esc) zu Start.
struct MacRootView: View {
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var detailFocused: Bool
    @State private var hoveredSection: AppState.Section?
    @State private var showAblageSidebar = false
    @State private var toolbarWidth: CGFloat = 1000
    private var floatsControls: Bool { [.today, .quests, .review].contains(app.section) }
    private var compactToolbar: Bool { toolbarWidth < (timer.isActive ? 960 : 850) }

    var body: some View {
        @Bindable var app = app
        // Unten Platz für das Plus; der Kalender regelt seine Zeitachse selbst, der Fokus hat kein Plus.
        HStack(spacing: 0) {
            if showAblageSidebar && ![.quests, .review, .focus].contains(app.section) {
                AblageSidePanel(model: app.tray)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            Group {
                if app.section == .review {
                    NavigationStack(path: $app.habitPath) { detailWithMargin }
                } else {
                    NavigationStack(path: $app.questPath) { detailWithMargin }
                }
            }
                // Neuer Stapel je Tab, damit eine geöffnete Quest beim Wechsel nicht stehen bleibt.
                .id(app.section)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar(removing: .title)
                // Der Fokus füllt das Fenster bis zum oberen Rand, ohne abgesetzte Leiste.
                .toolbarBackgroundVisibility(app.section == .focus ? .hidden : .automatic, for: .windowToolbar)
                .toolbar {
                    if app.section == .focus {
                        ToolbarItem(placement: .navigation) {
                            Button("Zurück", systemImage: Icon.back) { app.section = .today }
                        }
                    } else {
                        ToolbarItem(placement: .navigation) {
                            // Erneuter Klick auf „Quests“ führt wie Zurück zur Übersicht.
                            HStack(spacing: 4) {
                                if app.section != .quests && app.section != .review {
                                    Button {
                                        withAnimation(TW.Motion.standard) { showAblageSidebar.toggle() }
                                    } label: {
                                        Image(systemName: Icon.sidebar)
                                            .font(.system(size: 20, weight: .medium))
                                            .frame(width: TW.Size.pillMac, height: TW.Size.pillMac)
                                            .modifier(MacToolbarSelectionGlass(isSelected: showAblageSidebar))
                                    }
                                    .buttonStyle(.plain)
                                    .help(showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden")
                                    .accessibilityLabel(showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden")
                                }
                                HStack(spacing: TW.Space.xxs) {
                                    if compactToolbar {
                                        sectionMenu
                                    } else {
                                        sectionButton("Heute", .today)
                                        sectionButton("Plan", .plan)
                                        sectionButton("Kalender", .calendar)
                                        sectionButton("Quests", .quests)
                                        sectionButton("Rückblick", .review)
                                    }
                                }
                                .foregroundStyle(Color.twNavigationInk)
                                .background {
                                    Capsule().fill(Color.twNavigationGlass.opacity(0.38))
                                        .twGlass(tint: .twNavigationGlass.opacity(0.72))
                                        .environment(\.colorScheme, .light)
                                }
                            }
                            .frame(height: TW.Size.pillMac)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
        }
            .background(Color.twBackground)
            // Kleinstes Fenster, in das der Fokus-Timer noch vollständig passt.
            .frame(minWidth: TW.Size.windowMinWidth, minHeight: TW.Size.windowMinHeight)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { toolbarWidth = $0 }
            // Eine safeAreaBar fängt Klicks auch neben Plus und Pille ab; Heute, Quests und Rückblick haben dort Knöpfe.
            .safeAreaBar(edge: .bottom) { if !floatsControls { ControlLayer() } }
            .overlay(alignment: .bottom) { if floatsControls { ControlLayer() } }
            .focusable()
            .focused($detailFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: .down, action: handleKey)
            .onAppear {
                detailFocused = true
            }
            .onChange(of: app.section) {
                app.questPath = []
                app.habitPath = []
                detailFocused = true
            }
            .onChange(of: app.showFocus) { _, show in
                // Die Timer-Pille öffnet den Fokus als Bereich im Fenster.
                guard show else { return }
                app.showFocus = false
                app.section = .focus
            }
    }

    private var sectionMenu: some View {
        Menu {
            sectionMenuItem("Heute", .today)
            sectionMenuItem("Plan", .plan)
            sectionMenuItem("Kalender", .calendar)
            sectionMenuItem("Quests", .quests)
            sectionMenuItem("Rückblick", .review)
        } label: {
            Text(sectionTitle)
                .font(.twBody.weight(.semibold))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, TW.Space.s)
        .frame(height: TW.Size.pillMac)
        .twHoverHighlight(in: Capsule())
        .help("Bereich wechseln")
        .accessibilityLabel("Bereich wechseln, aktuell: \(sectionTitle)")
    }

    private var sectionTitle: String {
        switch app.section {
        case .today: "Heute"
        case .plan: "Plan"
        case .calendar: "Kalender"
        case .quests: "Quests"
        case .review: "Rückblick"
        case .focus: "Fokus"
        }
    }

    private func sectionMenuItem(_ title: String, _ section: AppState.Section) -> some View {
        Button {
            app.questPath = []
            app.habitPath = []
            app.section = section
        } label: {
            if app.section == section { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func sectionButton(_ title: String, _ section: AppState.Section) -> some View {
        Button {
            app.questPath = []
            app.habitPath = []
            app.section = section
        } label: {
            Text(title)
                .lineLimit(1)
                .fixedSize()
                .font(.twBody.weight(app.section == section ? .semibold : .medium))
                .foregroundStyle(Color.twNavigationInk)
                .padding(.horizontal, TW.Space.s).frame(height: TW.Size.pillMac)
                .contentShape(Rectangle())
                .background {
                    if app.section == section {
                        Capsule().fill(Color.twGlowBlue.opacity(0.23))
                            .padding(TW.Space.xxs)
                    }
                    Capsule().fill(Color.twNavigationInk.opacity(hoveredSection == section ? 0.10 : 0))
                        .padding(TW.Space.xxs)
                        .animation(reduceMotion ? nil : TW.Motion.quick, value: hoveredSection == section)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(app.section == section ? .isSelected : [])
        .springLoadingBehavior(.enabled)
        .onHover { inside in
            if inside { hoveredSection = section }
            else if hoveredSection == section { hoveredSection = nil }
        }
        .popover(isPresented: Binding(
            get: { app.tray.isDragging && hoveredSection == section },
            set: { if !$0 && hoveredSection == section { hoveredSection = nil } }
        ), arrowEdge: .bottom) {
            PlanningQuickDropPopover(showUnscheduled: section == .plan)
        }
    }

    private var detailWithMargin: some View {
        // Quests und Rückblick halten den Platz selbst frei: Im Rand der ScrollView kommen am Mac keine Klicks an.
        detail.contentMargins(.bottom, [.calendar, .focus, .quests, .review].contains(app.section) ? 0 : TW.Size.addButton + TW.Space.m,
                              for: .scrollContent)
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
        // SwiftUI reicht unbehandelte Tasten aus Textfeldern an die umgebende Ansicht weiter.
        // Auch der AppKit-Feldeditor (NSTextView) muss deshalb vor allen App-Aktionen Vorrang haben.
        guard !MacTextInput.isEditing(in: app) else { return .ignored }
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
        if press.key == .escape, app.section == .focus {
            app.section = .today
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

struct KeyboardShortcutsCommands: Commands {
    let app: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Neue Aufgabe") {
                guard !MacTextInput.isEditing(in: app) else { return }
                app.showQuickInput = true
            }
            .keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(replacing: .help) {
            Button("Tastaturkurzbefehle …") { openWindow(id: "keyboard-shortcuts") }
        }
    }
}

/// TextEditor und die Feldeditoren von TextField / Suchfeldern verwenden AppKit-Textansichten.
enum MacTextInput {
    @MainActor static func isEditing(in app: AppState) -> Bool {
        // Beim Öffnen und Wechseln der Eingabe ist der Feldeditor kurzzeitig noch nicht aktiv.
        if app.showQuickInput || app.focusedTaskInput != nil || app.planInputActive { return true }
        let responder = NSApp.keyWindow?.firstResponder
        if let text = responder as? NSTextView { return text.isEditable }
        if let field = responder as? NSTextField { return field.isEditable }
        return false
    }
}

struct KeyboardShortcutsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.l) {
                Text("Tastaturkurzbefehle").font(.twSection)
                Text("App-Kurzbefehle pausieren während der Texteingabe. Die üblichen Text- und Formatierbefehle bleiben verfügbar.")
                    .font(.twBody).foregroundStyle(Color.twTextSecondary)
                group("Navigation", shortcuts: [
                    ("H", "Heute"), ("P", "Plan"), ("C", "Kalender"),
                    ("F", "Fokus"), ("Q", "Quests"), ("R", "Rückblick")
                ])
                group("Allgemein", shortcuts: [
                    ("N / ⌘N", "Neue Aufgabe"), ("V", "Sonstiges ein- oder ausblenden"),
                    ("Esc", "Auswahl beenden / Fokus verlassen")
                ])
                group("Aufgabe unter dem Mauszeiger", shortcuts: [
                    ("Leertaste", "Timer starten oder pausieren"), ("X", "Erledigt / offen"),
                    ("T", "Auf heute verschieben"), ("D", "Auf morgen verschieben"),
                    ("W", "Auf nächste Woche verschieben"), ("⌘⌫", "Aufgabe löschen")
                ])
                group("Fokus", shortcuts: [
                    ("Leertaste", "Timer starten oder pausieren"), ("⌘↩", "Aufgabe abschließen")
                ])
                group("Notizen bearbeiten", shortcuts: [
                    ("⌘B", "Fett"), ("⌘I", "Kursiv"), ("⌘U", "Unterstrichen"),
                    ("Tab / ⌘]", "Einrücken"), ("⇧Tab / ⌘[", "Ausrücken")
                ])
            }
            .padding(TW.Space.l)
        }
        .background(Color.twBackground)
        .foregroundStyle(Color.twTextPrimary)
        .frame(minWidth: TW.Size.windowMinWidth, minHeight: TW.Size.windowMinHeight)
    }

    private func group(_ title: String, shortcuts: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            Text(title).font(.twTask)
            Grid(alignment: .leading, horizontalSpacing: TW.Space.l, verticalSpacing: TW.Space.xs) {
                ForEach(shortcuts, id: \.0) { key, action in
                    GridRow {
                        Text(key).font(.twMeta.weight(.semibold)).fixedSize()
                        Text(action).font(.twBody).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct MacToolbarSelectionGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let isSelected: Bool
    @State private var isHovered = false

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
                    .frame(height: TW.Size.pillMac)
                    .padding(.horizontal, 5)
                }
                .overlay {
                    Capsule()
                        .strokeBorder(Color.twTextPrimary.opacity(0.14), lineWidth: 0.75)
                        .frame(height: TW.Size.pillMac)
                        .padding(.horizontal, 5)
                        .allowsHitTesting(false)
                }
        } else {
            content
                .background {
                    Capsule()
                        .fill(Color.twTextPrimary.opacity(isHovered ? 0.10 : 0))
                        .frame(height: TW.Size.pillMac)
                        .padding(.horizontal, 5)
                }
                .onHover { isHovered = $0 }
                .animation(TW.Motion.quick, value: isHovered)
        }
    }
}
#endif
