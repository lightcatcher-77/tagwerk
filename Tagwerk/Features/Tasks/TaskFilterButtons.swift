import SwiftUI
import SwiftData

/// Quest-Filter, Sichtbarkeitsfilter und Mehrfachauswahl für Start und Plan.
struct TaskFilterButtons: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    /// Im Plan filtert dieser Knopf Erledigtes; auf Start bleibt er der Sonstiges-Filter.
    var completedFilter: Binding<Bool>? = nil
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    private var activeQuest: Quest? {
        quests.first { $0.persistentModelID == app.effectiveQuestFilter }
    }

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            SystemFocusChip()
            Menu {
                Toggle("Alle Visionen", isOn: Binding(
                    get: { !app.isFiltering },
                    set: { _ in showAll() }
                ))
                Button("Aktive Vision") { app.questFilter = nil; app.autoFilterOff = false }
                    .disabled(app.activeQuest == nil)
                Divider()
                ForEach(quests) { q in
                    Toggle(isOn: Binding(
                        get: { app.effectiveQuestFilter == q.persistentModelID },
                        set: { _ in
                            try? context.save()
                            app.questFilter = q.persistentModelID
                        }
                    )) {
                        q.color.menuLabel(q.compactName)
                    }
                }
            } label: {
                Image(systemName: app.isFiltering ? Icon.filterActive : Icon.filter)
                    .foregroundStyle(app.isFiltering ? Color.twOnAccent : Color.twTextPrimary)
                    .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
            }
            .menuIndicator(.hidden)
            .buttonStyle(TaskFilterControlStyle(isActive: app.isFiltering))
            .buttonBorderShape(.circle)
            .help(activeQuest.map { "Filter: \($0.name)" } ?? "Nach Vision filtern")
            .accessibilityLabel("Nach Vision filtern")

            if let activeQuest {
                Button { showAll() } label: {
                    HStack(spacing: TW.Space.xxs) {
                        QuestChip(name: activeQuest.compactName, color: activeQuest.color)
                        Image(systemName: Icon.close).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    }
                }
                .twPlainButtonStyle()
                .accessibilityLabel("Filter zurücksetzen")
            }

            Button {
                if let completedFilter {
                    completedFilter.wrappedValue.toggle()
                } else {
                    app.hideOther.toggle()
                }
            } label: {
                Image(systemName: filterIsActive ? Icon.hidden : Icon.visible)
                    .font(.twBody)
                    .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                    .foregroundStyle(filterIsActive ? Color.twOnAccent : Color.twTextPrimary)
            }
            .buttonStyle(TaskFilterControlStyle(isActive: filterIsActive))
            .buttonBorderShape(.circle)
            .help(completedFilter == nil
                  ? (filterIsActive ? "Sonstige Aufgaben einblenden (V)" : "Sonstige Aufgaben ausblenden (V)")
                  : (filterIsActive ? "Erledigte Aufgaben einblenden" : "Erledigte Aufgaben ausblenden"))
            .accessibilityLabel(completedFilter == nil
                                ? (filterIsActive ? "Sonstiges einblenden" : "Sonstiges ausblenden")
                                : (filterIsActive ? "Erledigte Aufgaben einblenden" : "Erledigte Aufgaben ausblenden"))

            Button {
                if app.selecting { app.endSelection() } else { app.selecting = true }
            } label: {
                Image(systemName: "checklist")
                    .font(.twBody)
                    .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                    .foregroundStyle(app.selecting ? Color.twOnAccent : Color.twTextPrimary)
            }
            .buttonStyle(TaskFilterControlStyle(isActive: app.selecting))
            .buttonBorderShape(.circle)
            .help(app.selecting ? "Auswahl beenden (Esc)" : "Mehrere Aufgaben auswählen (⌘-Klick)")
            .accessibilityLabel(app.selecting ? "Auswahl beenden" : "Mehrere Aufgaben auswählen")
        }
    }

    private var filterIsActive: Bool { completedFilter?.wrappedValue ?? app.hideOther }

    /// Filter aus: auch der Standardfilter auf die aktive Quest ruht, bis er im Menü wieder gewählt wird.
    private func showAll() {
        app.questFilter = nil
        app.autoFilterOff = true
    }
}

/// Explizite Flächen halten den Kontrast auch bei inaktivem Mac-Fenster stabil.
struct TaskFilterControlStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        TaskFilterControlBody(configuration: configuration, isActive: isActive)
    }
}

private struct TaskFilterControlBody: View {
    let configuration: ButtonStyleConfiguration
    let isActive: Bool
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .padding(TW.Space.xxs)
            .background((isActive ? Color.twAccent : (scheme == .dark ? Color.twSurface2 : .twSurface1))
                .opacity(configuration.isPressed ? 0.85 : 1), in: Circle())
            .overlay {
                if !isActive {
                    Circle().strokeBorder(Color.twTextPrimary.opacity(scheme == .dark ? TW.Size.controlBorderDark : TW.Size.controlBorder),
                                          lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                Circle().fill(Color.twTextPrimary.opacity(isEnabled && hovered ? 0.10 : 0))
                    .allowsHitTesting(false)
            }
            .contentShape(Circle())
            #if os(macOS)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : TW.Motion.quick, value: hovered)
            #endif
    }
}
