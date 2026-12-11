#if os(iOS)
import SwiftUI

/// iPhone/iPad: Tab-Leiste Start · Plan · Kalender · Quests · Rückblick; das Plus schwebt als blauer Knopf unten rechts (ControlLayer),
/// dieselben Bereiche wie die Tabs oben am Mac. Logbuch öffnet sich im Kalender-Kopf,
/// Fokus über die Timer-Pille oder den Fokus-Knopf auf Start, Einstellungen über das Zahnrad auf Start.
/// Die Seitenköpfe sind wie am Mac Teil des Inhalts, deshalb ist die Navigationsleiste
/// auf den obersten Seiten ausgeblendet (in Unterseiten wie dem Quest-Detail erscheint sie).
struct PhoneRootView: View {
    enum TabID: Hashable { case today, plan, calendar, quests, review }

    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showAblageSidebar = false

    /// Tabs folgen dem gemeinsamen Bereich, damit z. B. der Rückblick zur Woche springen kann.
    private var tab: Binding<TabID> {
        Binding {
            switch app.section {
            case .today, .focus: .today
            case .plan: .plan
            case .calendar: .calendar
            case .quests: .quests
            case .review: .review
            }
        } set: { new in
            switch new {
            case .today: app.section = .today
            case .plan: app.section = .plan
            case .calendar: app.section = .calendar
            case .quests:
                // Erneutes Tippen auf „Quests“ führt wie Zurück zur Übersicht.
                if app.section == .quests { app.questPath = [] }
                app.section = .quests
            case .review: app.section = .review
            }
        }
    }

    var body: some View {
        @Bindable var app = app
        TabView(selection: tab) {
            Tab("Start", systemImage: Icon.today, value: TabID.today) {
                page { TodayView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .today }
            .springLoadingBehavior(.enabled)
            Tab("Plan", systemImage: Icon.week, value: TabID.plan) {
                page { PlanView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .plan; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Kalender", systemImage: Icon.calendar, value: TabID.calendar) {
                page { CalendarView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .calendar; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Quests", systemImage: Icon.quests, value: TabID.quests) {
                page(path: $app.questPath) { QuestsView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .quests; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Rückblick", systemImage: Icon.review, value: TabID.review) {
                page { ReviewView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .review; app.questPath = [] }
            .springLoadingBehavior(.enabled)
        }
        .tint(.twAccent)
        .tabBarMinimizeBehavior(.never)
        .toolbarVisibility(.visible, for: .tabBar)
        .overlay(alignment: .top) {
            if app.section == .today && app.tray.state == .dragging {
                TargetDock()
                    .padding(.horizontal, TW.Space.m)
                    .padding(.top, TW.Space.xs)
            }
        }
        .onDrop(of: [.plainText], isTargeted: nil) { _, _ in
            if app.tray.isDragging { app.tray.finishDrag(reopen: app.tray.dragStartedInTray) }
            return false
        }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .sheet(isPresented: $app.showFocus) {
            // Tastatur-Toolbar (Formatleiste der Notizen) braucht einen NavigationStack.
            NavigationStack {
                FocusView(platform: .phone)
                    .toolbarVisibility(.hidden, for: .navigationBar)
            }
        }
    }

    private func page<Content: View>(path: Binding<[Quest]>? = nil,
                                     @ViewBuilder _ content: () -> Content) -> some View {
        // Unten Platz für Tab-Leiste und Plus-Knopf, damit die letzte Zeile erreichbar bleibt.
        let root = HStack(spacing: 0) {
            if sizeClass == .regular && showAblageSidebar {
                AblageSidePanel(model: app.tray)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        }
        .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
            if sizeClass == .regular {
                HeaderIconButton(title: showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden",
                                 systemImage: Icon.sidebar) {
                    withAnimation(TW.Motion.standard) { showAblageSidebar.toggle() }
                }
                .foregroundStyle(showAblageSidebar ? Color.twAccent : Color.twTextPrimary)
                .accessibilityValue(showAblageSidebar ? "Ausgeklappt" : "Eingeklappt")
                .padding(.horizontal, TW.Space.l)
                .padding(.vertical, TW.Space.xs)
            }
        }
        .background(Color.twBackground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        return Group {
            if let path {
                NavigationStack(path: path) { root }
            } else {
                NavigationStack { root }
            }
        }
        .safeAreaBar(edge: .bottom) { ControlLayer() }
    }
}
#endif
