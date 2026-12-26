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
    @Environment(TimerStore.self) private var timer
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAblageSidebar = false
    @State private var phoneLandscape = false
    private var landscapeCalendar: Bool { phoneLandscape && app.section == .calendar }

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
            case .review:
                if app.section == .review { app.habitPath = [] }
                app.section = .review
            }
        }
    }

    var body: some View {
        @Bindable var app = app
        TabView(selection: tab) {
            Tab(value: TabID.today) {
                page(.today) { TodayView(sidebarWidth: sizeClass == .regular && showAblageSidebar
                                 ? TW.Size.ablageSidebarPad + TW.Space.s + TW.Space.xs : 0) }
            } label: {
                Label { Text("Heute") } icon: {
                    Image(uiImage: TabBarColorIcons.sunriseOutline)
                }
            }
            .dropDestination(for: String.self) { _ in app.section = .today }
            .springLoadingBehavior(.enabled)
            Tab("Plan", systemImage: Icon.week, value: TabID.plan) {
                page(.plan) { PlanView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .plan; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Kalender", systemImage: Icon.calendar, value: TabID.calendar) {
                page(.calendar, hasSubpages: !landscapeCalendar) { CalendarView(phoneLandscape: landscapeCalendar) }
            }
            .dropDestination(for: String.self) { _ in app.section = .calendar; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Visionen", systemImage: Icon.quests, value: TabID.quests) {
                page(.quests, path: $app.questPath) { QuestsView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .quests; app.questPath = [] }
            .springLoadingBehavior(.enabled)
            Tab("Rückblick", systemImage: Icon.review, value: TabID.review) {
                page(.review, path: $app.habitPath) { ReviewView() }
            }
            .dropDestination(for: String.self) { _ in app.section = .review; app.questPath = [] }
            .springLoadingBehavior(.enabled)
        }
        .tint(.twAccentText)
        .background(TabBarColorIcons(selection: tab.wrappedValue))
        .tabBarMinimizeBehavior(.never)
        .toolbarVisibility(landscapeCalendar ? .hidden : .visible, for: .tabBar)
        .statusBarHidden(landscapeCalendar)
        .safeAreaInset(edge: .trailing, spacing: 0) {
            if landscapeCalendar { landscapeSections }
        }
        .onGeometryChange(for: Bool.self) {
            UIDevice.current.userInterfaceIdiom == .phone && $0.size.width > $0.size.height
        } action: { phoneLandscape = $0 }
        .onAppear { updatePhoneOrientation() }
        .onChange(of: app.section) { updatePhoneOrientation() }
        .onChange(of: app.showFocus) { updatePhoneOrientation() }
        .onChange(of: app.showSettings) { updatePhoneOrientation() }
        .overlay(alignment: .top) { TargetDockOverlay() }
        .onDrop(of: [.plainText], isTargeted: nil) { _, _ in
            if app.tray.isDragging { app.tray.finishDrag(reopen: app.tray.dragStartedInTray) }
            return false
        }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        // iPhone: Sheet, per Runterwischen schließbar. iPad: füllt das ganze Fenster.
        .sheet(isPresented: showsFocus(on: .phone)) { focusScreen }
        .fullScreenCover(isPresented: showsFocus(on: .pad)) { focusScreen }
    }

    private func showsFocus(on idiom: UIUserInterfaceIdiom) -> Binding<Bool> {
        Binding { app.showFocus && UIDevice.current.userInterfaceIdiom == idiom } set: { app.showFocus = $0 }
    }

    private var focusScreen: some View {
        // Tastatur-Toolbar (Formatleiste der Notizen) braucht einen NavigationStack.
        NavigationStack {
            FocusView(platform: .phone)
                .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private var landscapeSections: some View {
        VStack(spacing: TW.Space.xxs) {
            landscapeSection(.today, title: "Heute", icon: Icon.today)
            landscapeSection(.plan, title: "Plan", icon: Icon.week)
            landscapeSection(.calendar, title: "Kalender", icon: Icon.calendar)
            landscapeSection(.quests, title: "Visionen", icon: Icon.quests)
            landscapeSection(.review, title: "Rückblick", icon: Icon.review)
        }
        .padding(.horizontal, TW.Space.xs)
        .frame(maxHeight: .infinity)
    }

    private func landscapeSection(_ section: TabID, title: String, icon: String) -> some View {
        Button { tab.wrappedValue = section } label: {
            Image(systemName: icon)
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
        }
        .buttonStyle(.glass)
        .foregroundStyle(tab.wrappedValue == section ? Color.twAccentText : Color.twTextSecondary)
        .accessibilityLabel(title)
        .accessibilityAddTraits(tab.wrappedValue == section ? .isSelected : [])
    }

    private func updatePhoneOrientation() {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        let allowLandscape = app.section == .calendar && !app.showFocus && !app.showSettings
        TagwerkAppDelegate.phoneOrientations = allowLandscape ? .allButUpsideDown : .portrait
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
                window.rootViewController?.presentedViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            if !allowLandscape && scene.effectiveGeometry.interfaceOrientation.isLandscape {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        }
    }

    private func page<Content: View, Route: Hashable>(_ id: TabID, path: Binding<[Route]>? = Binding<[Quest]>?.none,
                                                      hasSubpages: Bool = false,
                                                      @ViewBuilder _ content: () -> Content) -> some View {
        // Unten Platz für Tab-Leiste und Plus-Knopf, damit die letzte Zeile erreichbar bleibt.
        let root = HStack(spacing: 0) {
            if sizeClass == .regular && !landscapeCalendar && showAblageSidebar && app.section != .quests && app.section != .review {
                AblageSidePanel(model: app.tray)
                    .zIndex(1)
                    .simultaneousGesture(DragGesture(minimumDistance: TW.Space.xl).onEnded { value in
                        guard !app.tray.isDragging, value.translation.width < -80,
                              abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                        withAnimation(reduceMotion ? nil : TW.Motion.standard) { showAblageSidebar = false }
                    })
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentMargins(.bottom, landscapeCalendar ? 0 : TW.Size.addButton + TW.Space.m, for: .scrollContent)
                .overlay(alignment: .topLeading) {
                    if (sizeClass == .regular && app.section != .quests && app.section != .review) || landscapeCalendar {
                        HeaderIconButton(title: showAblageSidebar ? "Ablage ausblenden" : "Ablage einblenden",
                                         systemImage: Icon.sidebar) {
                            withAnimation(reduceMotion ? nil : TW.Motion.standard) { showAblageSidebar.toggle() }
                        }
                        .foregroundStyle(showAblageSidebar ? Color.twAccentText : Color.twTextPrimary)
                        .accessibilityValue(showAblageSidebar ? "Ausgeklappt" : "Eingeklappt")
                        .padding(.horizontal, landscapeCalendar ? TW.Space.xxs : TW.Space.l)
                        .padding(.top, landscapeCalendar ? 0 : TW.Space.s)
                    }
                }
        }
        .overlay(alignment: .topLeading) {
            if landscapeCalendar && showAblageSidebar {
                AblageSidePanel(model: app.tray, compactLandscape: true)
                    .overlay(alignment: .topTrailing) {
                        Button("Ablage schließen", systemImage: "xmark") {
                            withAnimation(reduceMotion ? nil : TW.Motion.standard) { showAblageSidebar = false }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .padding(TW.Space.m)
                    }
                    .simultaneousGesture(DragGesture(minimumDistance: TW.Space.xl).onEnded { value in
                        guard !app.tray.isDragging, value.translation.width < -80,
                              abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                        withAnimation(reduceMotion ? nil : TW.Motion.standard) { showAblageSidebar = false }
                    })
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .background(app.section == .today ? Color.twTodayBackdrop : Color.twBackground)
        .toolbarVisibility(landscapeCalendar ? .hidden : .visible, for: .tabBar)
        // iPad-Seiten mit Unterseiten behalten die leere Leiste, sonst rutscht ihr Kopf nach „Zurück“ unter die Tab-Leiste.
        .toolbarVisibility(sizeClass == .regular && (path != nil || hasSubpages) ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        return Group {
            if let path {
                NavigationStack(path: path) { root }
            } else {
                NavigationStack { root }
            }
        }
        .safeAreaBar(edge: .bottom) {
            if landscapeCalendar {
                if timer.isActive { TimerPill { app.showFocus = true }.padding(TW.Space.xs) }
            } else { ControlLayer(isActive: tab.wrappedValue == id) }
        }
    }
}

/// Eigene Ansicht, damit beim Auf- und Zuklappen der Ablage nicht die ganze Tab-Ansicht samt Icons neu berechnet wird.
private struct TargetDockOverlay: View {
    @Environment(AppState.self) private var app

    var body: some View {
        if app.section == .today && app.tray.state == .dragging {
            TargetDock()
                .padding(.horizontal, TW.Space.m)
                .padding(.top, TW.Space.xs)
        }
    }
}

/// Tab-Icons einfarbig, bunt nur als gewählter Tab bzw. unter der Glas-Linse: Die Linse zeigt
/// das `selectedImage` jedes Eintrags. SwiftUIs `Tab` kennt das nicht, daher direkt an der `UITabBar`.
private struct TabBarColorIcons: UIViewRepresentable {
    let selection: PhoneRootView.TabID   // nur, damit nach jedem Wechsel neu gesetzt wird

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ view: UIView, context: Context) {
        // Erst nach SwiftUIs eigenem Durchlauf, sonst überschreibt er die Bilder wieder.
        Task { @MainActor in
            guard let items = view.window.flatMap(tabBar(in:))?.items, items.count == 5 else { return }
            let icons = [
                UIImage(named: "SunriseTab")?.withRenderingMode(.alwaysOriginal),
                colored(Icon.week, Color.twTabPlan),
                colored(Icon.calendar, Color.twTabCalendar),
                colored(Icon.quests + ".fill", Color.twTabQuests),
                colored(Icon.review + ".fill", Color.twTabReview),
            ]
            for (item, icon) in zip(items, icons) { item.selectedImage = icon }
        }
    }

    private func tabBar(in view: UIView) -> UITabBar? {
        if let bar = view as? UITabBar { return bar }
        return view.subviews.lazy.compactMap { tabBar(in: $0) }.first
    }

    /// Das Symbol der Leiste mit Verlauf.
    private func colored(_ name: String, _ colors: (Color, Color)) -> UIImage? {
        let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium, scale: .large)
        guard let symbol = UIImage(systemName: name, withConfiguration: config) else { return nil }
        let gradient = CGGradient(colorsSpace: nil,
                                  colors: [UIColor(colors.0).cgColor, UIColor(colors.1).cgColor] as CFArray,
                                  locations: nil)!
        let image = UIGraphicsImageRenderer(size: symbol.size).image { context in
            symbol.draw(at: .zero)
            context.cgContext.setBlendMode(.sourceIn)   // Verlauf nur auf die Symbolform
            context.cgContext.drawLinearGradient(gradient, start: .zero,
                                                 end: CGPoint(x: 0, y: symbol.size.height), options: [])
        }
        return image.withRenderingMode(.alwaysOriginal)
    }

    /// Das Logo einfarbig: Bogen, Sonne und Horizont; Maße wie das farbige `SunriseTab` (34 × 26).
    static let sunriseOutline: UIImage = {
        let size = CGSize(width: 34, height: 26), k = size.width / 71
        let center = CGPoint(x: size.width / 2, y: size.height - ((size.height - 35.5 * k) / 2 + 4 * k))
        return UIGraphicsImageRenderer(size: size).image { _ in
            func dome(_ radius: CGFloat) -> UIBezierPath {
                let path = UIBezierPath(arcCenter: center, radius: radius * k,
                                        startAngle: .pi, endAngle: 2 * .pi, clockwise: true)
                path.close()
                return path
            }
            let ring = dome(31.5)
            ring.append(dome(23))
            ring.usesEvenOddFillRule = true
            ring.fill()
            dome(12).fill()
            UIRectFill(CGRect(x: center.x - 34.5 * k, y: center.y, width: 69 * k, height: 4 * k))
        }.withRenderingMode(.alwaysTemplate)
    }()
}
#endif
