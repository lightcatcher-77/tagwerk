import SwiftUI
import SwiftData

/// Trichter (Quest-Filter) und Knopf „Sonstiges“ mit Auge (ein-/ausblenden) wie auf Quests Start und Plan.
/// Der Zustand liegt in AppState und gilt für beide Ansichten.
struct TaskFilterButtons: View {
    @Environment(AppState.self) private var app
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    private var activeQuest: Quest? {
        quests.first { $0.persistentModelID == app.effectiveQuestFilter }
    }

    var body: some View {
        HStack(spacing: TW.Space.xs) {
            Menu {
                Button("Alle Quests") { showAll() }
                Button("Aktive Quest") { app.questFilter = nil; app.autoFilterOff = false }
                    .disabled(app.activeQuest == nil)
                Divider()
                ForEach(quests) { q in
                    Button {
                        app.questFilter = q.persistentModelID
                    } label: {
                        Label { Text(q.name) } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(q.color.color)
                        }
                    }
                }
            } label: {
                Image(systemName: app.isFiltering ? Icon.filterActive : Icon.filter)
                    .foregroundStyle(app.isFiltering ? Color.twAccent : Color.twTextSecondary)
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help(activeQuest.map { "Filter: \($0.name)" } ?? "Nach Quest filtern")
            .accessibilityLabel("Nach Quest filtern")

            if let activeQuest {
                Button { showAll() } label: {
                    HStack(spacing: TW.Space.xxs) {
                        QuestChip(name: activeQuest.name, color: activeQuest.color)
                        Image(systemName: Icon.close).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Filter zurücksetzen")
            }

            Button {
                app.hideOther.toggle()
            } label: {
                Label("Sonstiges", systemImage: app.hideOther ? Icon.hidden : Icon.visible)
                    .font(.twMeta)
                    .padding(.horizontal, TW.Space.s)
                    .frame(minHeight: TW.Size.chipSmall)
                    .foregroundStyle(app.hideOther ? Color.twOnAccent : Color.twTextSecondary)
                    .background(app.hideOther ? Color.twAccent : Color.twSurface2, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(app.hideOther ? "Sonstige Aufgaben einblenden (V)" : "Sonstige Aufgaben ausblenden (V)")
            .accessibilityLabel(app.hideOther ? "Sonstige Aufgaben einblenden" : "Sonstige Aufgaben ausblenden")

            Button {
                if app.selecting { app.endSelection() } else { app.selecting = true }
            } label: {
                Image(systemName: Icon.select)
                    .font(.twMeta)
                    .padding(.horizontal, TW.Space.s)
                    .frame(minHeight: TW.Size.chipSmall)
                    .foregroundStyle(app.selecting ? Color.twOnAccent : Color.twTextSecondary)
                    .background(app.selecting ? Color.twAccent : Color.twSurface2, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(app.selecting ? "Auswahl beenden (Esc)" : "Mehrere Aufgaben auswählen (⌘-Klick)")
            .accessibilityLabel(app.selecting ? "Auswahl beenden" : "Mehrere Aufgaben auswählen")
        }
    }

    /// Filter aus: auch der Standardfilter auf die aktive Quest ruht, bis er im Menü wieder gewählt wird.
    private func showAll() {
        app.questFilter = nil
        app.autoFilterOff = true
    }
}
