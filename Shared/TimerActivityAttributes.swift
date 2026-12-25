#if os(iOS)
import ActivityKit
import Foundation

/// Live-Aktivität des laufenden Timers (Sperrbildschirm und Dynamic Island, Design-System 5.18).
/// Gehört zur App und zur Widget-Extension „TagwerkLiveActivity“.
struct TimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var questName: String?
        /// Dunkel-Variante der Quest-Farbe als Hex-Text („5AE0CF“).
        var questColorHex: String?
        /// „Fokus 2 von 4“ bzw. „Pause“ im Pomodoro-Modus, sonst nil.
        var phaseLabel: String?
        /// Die Zeit läuft ab `start`; `end` ist das Ziel für den Fortschrittsbalken
        /// und bei `countsDown` (Pomodoro) das Ende der Phase.
        var start: Date
        var end: Date
        /// Gesetzt = ohne (offene) geplante Dauer: Der Balken geht ab hier bis `end` eine Stunde
        /// und beginnt danach für die nächste neu.
        var hourStart: Date?
        var countsDown: Bool
        /// Gesetzt = pausiert, die Zeit steht auf diesem Zeitpunkt.
        var pausedAt: Date?
    }
}
#endif
