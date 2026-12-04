import SwiftUI
import SwiftData
#if os(macOS)
import MediaPlayer
#endif

/// Der eine Timer der App, aufgebaut wie bei Quest:
/// - Es gibt immer nur eine aktuelle Aufgabe. Startet man eine andere, wird die erste pausiert.
/// - Pausieren bucht den laufenden Block sofort als Zeiteintrag.
/// - Angezeigt wird die heute an der Aufgabe erfasste Zeit plus der laufende Block.
/// Optional (Einstellungen) läuft der Timer im Pomodoro-Modus: Fokus-Phase → Pause → nächste Runde.
@MainActor @Observable
final class TimerStore {
    enum Phase { case focus, rest }

    /// Aktuelle Aufgabe (läuft oder pausiert); nil = kein Timer.
    private(set) var task: TaskItem?
    /// Beginn des laufenden, noch nicht gebuchten Blocks; nil = pausiert oder Pomodoro-Pause.
    private(set) var segmentStart: Date?

    // Pomodoro
    private(set) var usesPomodoro = false
    private(set) var phase: Phase = .focus
    private(set) var round = 1
    /// Ende der laufenden Pomodoro-Phase; nil = pausiert.
    private(set) var phaseEnd: Date?
    /// Restzeit der Phase, solange pausiert.
    private(set) var pausedRemaining: TimeInterval?
    /// Zählt Phasenwechsel hoch (Auslöser für Haptik).
    private(set) var phaseChanges = 0

    private var ticker: Task<Void, Never>?
    private let toasts: ToastCenter

    private enum Stored {
        static let taskUID = "timer.taskUID"
        static let segmentStart = "timer.segmentStart"
    }

    init(toasts: ToastCenter) {
        self.toasts = toasts
        #if os(macOS)
        setUpRemoteCommands()
        #endif
    }

    // MARK: Zustand

    var isActive: Bool { task != nil }
    var isRunning: Bool { segmentStart != nil || phaseEnd != nil }
    var isPaused: Bool { isActive && !isRunning }

    var rounds: Int { Self.setting(SettingKey.rounds, SettingDefault.rounds) }
    var focusLength: TimeInterval { TimeInterval(Self.setting(SettingKey.focusMinutes, SettingDefault.focusMinutes) * 60) }
    var restLength: TimeInterval { TimeInterval(Self.setting(SettingKey.breakMinutes, SettingDefault.breakMinutes) * 60) }
    var phaseLength: TimeInterval { phase == .focus ? focusLength : restLength }

    func isCurrent(_ item: TaskItem) -> Bool {
        task?.persistentModelID == item.persistentModelID
    }

    /// Heute an der aktuellen Aufgabe erfasste Zeit inklusive laufendem Block.
    func elapsedToday(at date: Date = .now) -> TimeInterval {
        guard let task else { return 0 }
        return task.trackedToday + (segmentStart.map { date.timeIntervalSince($0) } ?? 0)
    }

    /// Restzeit der Pomodoro-Phase.
    func remaining(at date: Date = .now) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let phaseEnd else { return phaseLength }
        return max(0, phaseEnd.timeIntervalSince(date))
    }

    func phaseProgress(at date: Date = .now) -> Double {
        1 - remaining(at: date) / phaseLength
    }

    // MARK: Steuerung

    /// Startet den Timer an einer Aufgabe. Läuft schon eine andere, wird sie pausiert.
    func start(_ item: TaskItem) {
        if let current = task, !isCurrent(item), isRunning {
            pause()
            toasts.show("„\(current.title)“ pausiert")
        }
        if !isCurrent(item) { select(item) }
        resume()
    }

    /// Macht eine Aufgabe zur aktuellen, ohne den Timer zu starten.
    func select(_ item: TaskItem) {
        pause()
        task = item
        usesPomodoro = UserDefaults.standard.bool(forKey: SettingKey.pomodoroEnabled)
        phase = .focus
        round = 1
        phaseEnd = nil
        pausedRemaining = nil
        persist()
    }

    func resume() {
        guard isActive, !isRunning else { return }
        if usesPomodoro {
            phaseEnd = Date.now.addingTimeInterval(pausedRemaining ?? phaseLength)
            pausedRemaining = nil
            if phase == .focus { segmentStart = .now }
        } else {
            segmentStart = .now
        }
        persist()
        startTicking()
    }

    /// Pausiert und bucht den laufenden Block sofort.
    func pause() {
        guard isRunning else { return }
        recordSegment()
        if usesPomodoro {
            pausedRemaining = remaining()
            phaseEnd = nil
        }
        ticker?.cancel()
        ticker = nil
        persist()
    }

    func togglePause() {
        isRunning ? pause() : resume()
    }

    /// Beendet den Timer ganz (Zeit wird gebucht).
    func clear() {
        pause()
        task = nil
        phase = .focus
        round = 1
        pausedRemaining = nil
        persist()
    }

    /// Wird aufgerufen, wenn eine Aufgabe erledigt wurde: Zeit buchen und
    /// entweder zur nächsten Aufgabe weitergehen (pausiert) oder den Timer beenden.
    func finish(_ item: TaskItem, next: TaskItem? = nil) {
        guard isCurrent(item) else { return }
        if let next { select(next) } else { clear() }
    }

    /// Pomodoro: springt zur nächsten Phase.
    func skip() {
        guard isActive, usesPomodoro else { return }
        advancePhase()
    }

    /// Stellt nach einem Neustart der App einen laufenden Timer wieder her.
    func restore(from context: ModelContext) {
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: Stored.taskUID), let uid = UUID(uuidString: raw) else { return }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })
        guard let item = try? context.fetch(descriptor).first, !item.isDone else {
            persist()
            return
        }
        task = item
        if let start = defaults.object(forKey: Stored.segmentStart) as? Date {
            segmentStart = start
            startTicking()
        }
        #if os(macOS)
        publishNowPlaying()
        syncVorssaint()
        #endif
    }

    // MARK: Intern

    private static func setting(_ key: String, _ fallback: Int) -> Int {
        let value = UserDefaults.standard.integer(forKey: key)
        return value > 0 ? value : fallback
    }

    private func advancePhase() {
        let wasRunning = isRunning
        recordSegment()
        switch phase {
        case .focus:
            if round >= rounds {
                phase = .focus
                round = 1
                phaseEnd = nil
                pausedRemaining = nil
                ticker?.cancel()
                ticker = nil
                persist()
                phaseChanges += 1
                toasts.show("Alle \(rounds) Runden beendet")
                return
            }
            phase = .rest
        case .rest:
            round += 1
            phase = .focus
        }
        if wasRunning {
            phaseEnd = Date.now.addingTimeInterval(phaseLength)
            pausedRemaining = nil
            if phase == .focus { segmentStart = .now }
        } else {
            phaseEnd = nil
            pausedRemaining = phaseLength
        }
        persist()
        phaseChanges += 1
    }

    private func recordSegment() {
        defer { segmentStart = nil }
        guard let start = segmentStart, let task, let context = task.modelContext else { return }
        let end = Date.now
        guard end.timeIntervalSince(start) >= 5 else { return }
        let entry = TimeEntry(start: start, end: end)
        context.insert(entry)
        entry.task = task
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(task?.uid.uuidString, forKey: Stored.taskUID)
        defaults.set(segmentStart, forKey: Stored.segmentStart)
        #if os(macOS)
        publishNowPlaying()
        syncVorssaint()
        #endif
    }

    #if os(macOS)
    // MARK: Vorssaint-Insel (braucht Daniels Vorssaint-Build mit vorssaint://timer-Links)

    /// Aufgabe, für die Vorssaints Stoppuhr gerade läuft; nil = gestoppt.
    private var vorssaintTaskUID: UUID?

    /// Startet bzw. stoppt die Stoppuhr in Vorssaints Insel, sobald sich etwas ändert.
    /// Sie läuft ab der heute erfassten Zeit weiter. Pomodoro-Pausen zählen nicht.
    private func syncVorssaint() {
        let running = segmentStart != nil ? task?.uid : nil
        guard running != vorssaintTaskUID else { return }
        if vorssaintTaskUID != nil { openVorssaint("stop") }
        if running != nil { openVorssaint("start?mode=stopwatch&elapsed=\(Int(elapsedToday()))") }
        vorssaintTaskUID = running
    }

    private func openVorssaint(_ command: String) {
        guard let url = URL(string: "vorssaint://timer/\(command)") else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration)
    }

    // MARK: Now Playing (Test: Anzeige in der Notch von Vorssaint und im Kontrollzentrum)

    /// Meldet die aktuelle Aufgabe bei macOS als „Now Playing“. Notch-Apps wie
    /// Vorssaint zeigen dann Titel, Quest und Zeit an.
    private func publishNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard let task else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: task.title,
            MPMediaItemPropertyArtist: task.quest?.name ?? "Tagwerk",
            MPNowPlayingInfoPropertyPlaybackRate: isRunning ? 1.0 : 0.0
        ]
        if usesPomodoro {
            info[MPMediaItemPropertyPlaybackDuration] = phaseLength
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = phaseLength - remaining()
        } else {
            // Ohne Dauer zeigt Vorssaint weder Balken noch Zeit. Dauer = Schätzung,
            // sonst (oder wenn überschritten) die nächste volle Stunde.
            let elapsed = elapsedToday()
            let estimate = TimeInterval(task.estimatedMinutes * 60)
            let nextHour = (floor(elapsed / 3600) + 1) * 3600
            info[MPMediaItemPropertyPlaybackDuration] = estimate > elapsed ? estimate : nextHour
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }
        center.nowPlayingInfo = info
        center.playbackState = isRunning ? .playing : .paused
    }

    /// Play/Pause-Taste und die Knöpfe in der Notch steuern den Timer.
    private func setUpRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePause() }
            return .success
        }
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
    }
    #endif

    private func startTicking() {
        ticker?.cancel()
        guard usesPomodoro else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.tick()
            }
        }
    }

    private func tick() {
        if let phaseEnd, Date.now >= phaseEnd { advancePhase() }
    }
}
