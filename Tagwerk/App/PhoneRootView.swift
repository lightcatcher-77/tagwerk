#if os(iOS)
import SwiftUI

/// iPhone/iPad: Tab-Leiste mit Heute, Woche, Quests, Logbuch und separatem Plus (5.7).
/// Rückblick liegt im Logbuch, Fokus öffnet sich über die Timer-Pille oder den Fokus-Knopf.
struct PhoneRootView: View {
    enum TabID: Hashable { case today, plan, quests, logbook, new }

    @Environment(AppState.self) private var app

    /// Tabs folgen dem gemeinsamen Bereich, damit z. B. der Rückblick zur Woche springen kann.
    private var tab: Binding<TabID> {
        Binding {
            switch app.section {
            case .today: .today
            case .plan: .plan
            case .quests, .quest: .quests
            case .logbook, .review: .logbook
            }
        } set: { new in
            switch new {
            case .today: app.section = .today
            case .plan: app.section = .plan
            case .quests: app.section = .quests
            case .logbook: app.section = .logbook
            case .new: app.showQuickInput = true   // Plus öffnet die Schnelleingabe statt einer Suche.
            }
        }
    }

    var body: some View {
        @Bindable var app = app
        TabView(selection: tab) {
            Tab("Heute", systemImage: Icon.today, value: TabID.today) {
                NavigationStack {
                    TodayView().toolbar { todayToolbar }
                }
                .safeAreaInset(edge: .bottom) { ControlLayer() }
            }
            Tab("Woche", systemImage: Icon.week, value: TabID.plan) {
                NavigationStack { PlanView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer() }
            }
            Tab("Quests", systemImage: Icon.quests, value: TabID.quests) {
                NavigationStack { QuestsView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer() }
            }
            Tab("Logbuch", systemImage: Icon.logbook, value: TabID.logbook) {
                NavigationStack { LogbookView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer() }
            }
            Tab("Neu", systemImage: Icon.add, value: TabID.new, role: .search) {
                Color.twBackground
            }
        }
        .tint(.twAccent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .fullScreenCover(isPresented: $app.showFocus) { FocusView(platform: .phone) }
    }

    @ToolbarContentBuilder private var todayToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Einstellungen", systemImage: Icon.settings) { app.showSettings = true }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Fokus", systemImage: Icon.focus) { app.showFocus = true }
        }
    }
}
#endif
