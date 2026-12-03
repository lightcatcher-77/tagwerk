#if os(iOS)
import SwiftUI

/// iPhone/iPad: Tab-Leiste mit Heute, Quests, Logbuch und separatem Plus (5.7).
struct PhoneRootView: View {
    enum TabID: Hashable { case today, quests, logbook, new }

    @State private var tab: TabID = .today
    @State private var showNew = false
    @State private var showFocus = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("Heute", systemImage: Icon.today, value: TabID.today) {
                NavigationStack { TodayView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer { showFocus = true } }
            }
            Tab("Quests", systemImage: Icon.quests, value: TabID.quests) {
                NavigationStack { QuestsView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer { showFocus = true } }
            }
            Tab("Logbuch", systemImage: Icon.logbook, value: TabID.logbook) {
                NavigationStack { LogbookView() }
                    .safeAreaInset(edge: .bottom) { ControlLayer { showFocus = true } }
            }
            // Separater Glas-Kreis rechts; öffnet die Eingabe statt einer Suche.
            Tab("Neu", systemImage: Icon.add, value: TabID.new, role: .search) {
                Color.twBackground
            }
        }
        .tint(.twAccent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: tab) { old, new in
            if new == .new {
                tab = old
                showNew = true
            }
        }
        .sheet(isPresented: $showNew) { TaskEditSheet() }
        .fullScreenCover(isPresented: $showFocus) { FocusView(platform: .phone) }
    }
}
#endif
