#if os(iOS)
import SwiftUI

/// iPhone/iPad: Tab-Leiste Start · Plan · Kalender · Quests und separates Plus (5.7),
/// dieselben Bereiche wie die Tabs oben am Mac. Rückblick und Logbuch öffnen sich im Kalender-Kopf,
/// Fokus über die Timer-Pille oder den Fokus-Knopf auf Start, Einstellungen über das Zahnrad auf Start.
/// Die Seitenköpfe sind wie am Mac Teil des Inhalts, deshalb ist die Navigationsleiste
/// auf den obersten Seiten ausgeblendet (in Unterseiten wie dem Quest-Detail erscheint sie).
struct PhoneRootView: View {
    enum TabID: Hashable { case today, plan, calendar, quests, new }

    @Environment(AppState.self) private var app

    /// Tabs folgen dem gemeinsamen Bereich, damit z. B. der Rückblick zur Woche springen kann.
    private var tab: Binding<TabID> {
        Binding {
            switch app.section {
            case .today, .focus: .today
            case .plan: .plan
            case .calendar, .review: .calendar
            case .quests: .quests
            }
        } set: { new in
            switch new {
            case .today: app.section = .today
            case .plan: app.section = .plan
            case .calendar: app.section = .calendar
            case .quests: app.section = .quests
            case .new: app.showQuickInput = true   // Plus öffnet die Schnelleingabe statt einer Suche.
            }
        }
    }

    var body: some View {
        @Bindable var app = app
        TabView(selection: tab) {
            Tab("Start", systemImage: Icon.today, value: TabID.today) {
                page { TodayView() }
            }
            Tab("Plan", systemImage: Icon.week, value: TabID.plan) {
                page { PlanView() }
            }
            Tab("Kalender", systemImage: Icon.calendar, value: TabID.calendar) {
                page { CalendarView() }
            }
            Tab("Quests", systemImage: Icon.quests, value: TabID.quests) {
                page { QuestsView() }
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

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let root = content()
        return NavigationStack {
            root.toolbarVisibility(.hidden, for: .navigationBar)
        }
        .safeAreaBar(edge: .bottom) { ControlLayer() }
    }
}
#endif
