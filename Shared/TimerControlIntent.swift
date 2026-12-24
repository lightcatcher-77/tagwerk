#if os(iOS)
import AppIntents

/// Knöpfe der Live-Aktivität (Start/Pause, Stopp, Abschließen).
/// Als LiveActivityIntent läuft `perform` im Prozess der App; die App setzt `handler`
/// beim Start. In der Widget-Extension bleibt er leer. `perform` wartet auf ihn, weil iOS die
/// App danach sofort wieder anhält und die Anzeige sonst auf dem alten Stand bliebe.
struct TimerControlIntent: LiveActivityIntent {
    enum Action: String { case togglePause, stop, complete }

    static let title: LocalizedStringResource = "Timer steuern"
    static let isDiscoverable = false
    @MainActor static var handler: ((Action) async -> Void)?

    @Parameter(title: "Aktion") var action: String

    init() {}

    init(_ action: Action) {
        self.action = action.rawValue
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let action = Action(rawValue: action) { await Self.handler?(action) }
        return .result()
    }
}
#endif
