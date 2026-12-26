import SwiftUI
import AppIntents

/// Fokusfilter von Apple: In den Systemeinstellungen (Fokus › z. B. „Arbeit“ › Fokusfilter › Tagwerk)
/// werden die Quests gewählt, die bei aktivem Fokus sichtbar bleiben. Beim Ende des Fokus ruft
/// das System `perform` mit leerer Auswahl auf.
struct TagwerkFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Visionen filtern"
    static let description: IntentDescription? = "Zeigt in Heute, Plan und Kalender nur die gewählten Visionen."

    @Parameter(title: "Visionen") var quests: [QuestEntity]?

    var displayRepresentation: DisplayRepresentation {
        let names = (quests ?? []).map(\.id)
        return DisplayRepresentation(title: "\(names.isEmpty ? "Alle Visionen" : names.joined(separator: ", "))")
    }

    func perform() async throws -> some IntentResult {
        await SystemFocusFilter.shared.apply((quests ?? []).map(\.id))
        return .result()
    }
}

/// Zustand des Fokusfilters; wirkt zusätzlich zum Quest-Filter der Aufgabenlisten.
@MainActor @Observable
final class SystemFocusFilter {
    static let shared = SystemFocusFilter()
    private static let key = "systemFocusQuests"

    /// Quests des aktiven System-Fokus; leer = kein Filter.
    private(set) var questNames = UserDefaults.standard.stringArray(forKey: key) ?? []
    /// Von Hand abgeschaltet, bis sich der System-Fokus ändert.
    var isOff = false

    func shows(_ quest: Quest?) -> Bool {
        guard !isOff, !questNames.isEmpty else { return true }
        return quest.map { questNames.contains($0.name) } ?? false
    }

    func apply(_ names: [String]) {
        guard names != questNames else { return }
        questNames = names
        isOff = false
        UserDefaults.standard.set(names, forKey: Self.key)
    }

    /// Holt einen Wechsel nach, den das System nicht gemeldet hat, während Tagwerk geschlossen war.
    func refresh() async {
        guard let current = try? await TagwerkFocusFilter.current else { return }
        apply((current.quests ?? []).map(\.id))
    }
}

/// Nur sichtbar, solange der System-Fokus Quests vorgibt; Tippen schaltet den Filter aus und wieder an.
struct SystemFocusChip: View {
    private let filter = SystemFocusFilter.shared

    var body: some View {
        if !filter.questNames.isEmpty {
            Button { filter.isOff.toggle() } label: {
                Image(systemName: filter.isOff ? "moon" : "moon.fill")
                    .font(.twBody)
                    .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                    .foregroundStyle(filter.isOff ? Color.twTextPrimary : Color.twOnAccent)
            }
            .buttonStyle(TaskFilterControlStyle(isActive: !filter.isOff))
            .buttonBorderShape(.circle)
            .help(filter.isOff ? "Fokusfilter einschalten" : "Fokusfilter ausschalten: \(filter.questNames.joined(separator: ", "))")
            .accessibilityLabel(filter.isOff ? "Fokusfilter einschalten" : "Fokusfilter ausschalten")
        }
    }
}

/// Startet den Kurzbefehl aus den Einstellungen. Apps dürfen einen System-Fokus nicht selbst
/// einschalten, ein Kurzbefehl mit „Fokus festlegen“ schon.
@MainActor
enum SystemFocusShortcut {
    static func run() {
        let defaults = UserDefaults.standard
        let name = (defaults.string(forKey: SettingKey.focusShortcutName) ?? "").trimmingCharacters(in: .whitespaces)
        guard defaults.bool(forKey: SettingKey.focusShortcutEnabled), !name.isEmpty else { return }
        #if os(macOS)
        var link = URLComponents(string: "shortcuts://run-shortcut")
        link?.queryItems = [URLQueryItem(name: "name", value: name)]
        guard let url = link?.url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration)
        #else
        // x-success bringt nach dem Kurzbefehl zurück zu Tagwerk.
        var link = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")
        link?.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "x-success", value: "tagwerk://")]
        guard let url = link?.url else { return }
        UIApplication.shared.open(url)
        #endif
    }
}
