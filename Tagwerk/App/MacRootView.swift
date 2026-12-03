#if os(macOS)
import SwiftUI
import SwiftData

/// Mac: Seitenleiste, Inhalt, Timer-Pille in der Toolbar (5.9).
struct MacRootView: View {
    enum SidebarItem: Hashable { case today, quests, logbook, quest(Quest) }

    @Environment(TimerStore.self) private var timer
    @Query(sort: \Quest.createdAt) private var quests: [Quest]
    @Query private var tasks: [TaskItem]
    @State private var selection: SidebarItem? = .today
    @State private var showNew = false
    @State private var showFocus = false

    private var openTodayCount: Int {
        let start = Calendar.current.startOfDay(for: .now)
        return tasks.filter { !$0.isDone && $0.day <= start }.count
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("Heute", systemImage: Icon.today)
                    .badge(openTodayCount)
                    .tag(SidebarItem.today)
                Label("Logbuch", systemImage: Icon.logbook)
                    .tag(SidebarItem.logbook)
                Label("Alle Quests", systemImage: Icon.quests)
                    .tag(SidebarItem.quests)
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
                        .tag(SidebarItem.quest(quest))
                    }
                }
            }
            .navigationSplitViewColumnWidth(TW.Size.sidebarWidth)
        } detail: {
            NavigationStack { detail }
                .safeAreaInset(edge: .bottom) { ControlLayer(showPill: false) }
        }
        .toolbar {
            if timer.isActive {
                ToolbarItem(placement: .principal) {
                    TimerPill(compact: true) { showFocus = true }
                        .frame(width: TW.Size.pillMacWidth)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Fokus", systemImage: Icon.focus) { showFocus = true }
                    .disabled(!timer.isActive)
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Neu", systemImage: Icon.add) { showNew = true }
                    .keyboardShortcut("n", modifiers: .command)
            }
        }
        .onChange(of: quests.count) {
            // Gelöschte Quest nicht weiter anzeigen.
            if case .quest(let q) = selection, !quests.contains(where: { $0.persistentModelID == q.persistentModelID }) {
                selection = .quests
            }
        }
        .sheet(isPresented: $showNew) { TaskEditSheet() }
        .sheet(isPresented: $showFocus) {
            FocusView(platform: .mac)
                .frame(minWidth: TW.Size.focusWindowWidth, minHeight: TW.Size.focusWindowHeight)
        }
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .today, .none:
            TodayView().frame(maxWidth: TW.Size.listMaxWidth)
        case .logbook:
            LogbookView().frame(maxWidth: TW.Size.listMaxWidth)
        case .quests:
            QuestsView()
        case .quest(let quest):
            QuestDetailView(quest: quest).frame(maxWidth: TW.Size.listMaxWidth)
        }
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
                    Text(timer.phase == .rest ? "Pause" : "Fokus \(timer.round)/\(timer.rounds)")
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                }
                Text(task.title).font(.twTask).lineLimit(2)
                HStack {
                    TimerText().font(.twMenuBarTime)
                    Spacer()
                    Button(action: timer.stop) {
                        Image(systemName: Icon.stop)
                            .frame(width: TW.Size.menuBarButton, height: TW.Size.menuBarButton)
                    }
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), interactive: true)
                    .accessibilityLabel("Stoppen")
                    Button(action: timer.togglePause) {
                        Image(systemName: timer.isPaused ? Icon.play : Icon.pause)
                            .foregroundStyle(Color.twOnAccent)
                            .frame(width: TW.Size.menuBarButton, height: TW.Size.menuBarButton)
                    }
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), tint: .twAccent, interactive: true)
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
