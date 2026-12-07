import SwiftUI
import SwiftData
#if os(iOS)
import ActivityKit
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

    /// Ziel für den Fortschritt ohne Pomodoro: die Schätzung, sonst (oder wenn
    /// überschritten) die nächste volle Stunde.
    private func progressGoal(for task: TaskItem, elapsed: TimeInterval) -> TimeInterval {
        let estimate = TimeInterval(task.estimatedMinutes * 60)
        return estimate > elapsed ? estimate : (floor(elapsed / 3600) + 1) * 3600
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
        syncVorssaint()
        #else
        syncLiveActivity()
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
        syncVorssaint()
        #else
        syncLiveActivity()
        #endif
    }

    #if os(macOS)
    // MARK: Vorssaint-Insel (Feature „Focus“ in Vorssaint, vorssaint://focus-Links)

    private enum VorssaintState: Equatable { case stopped, paused(UUID), running(UUID) }

    /// Zuletzt an Vorssaint gemeldeter Zustand; gesendet wird nur, was sich ändert.
    private var vorssaintState = VorssaintState.stopped

    /// Antwort auf die Knöpfe in Vorssaints Insel: tagwerk://focus/pause, /resume, /stop
    /// (Timer beenden, Zeit gebucht) und /done (Aufgabe erledigt).
    /// Tagwerk bleibt Herr über den Timer und meldet den neuen Zustand über syncVorssaint zurück.
    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "tagwerk", url.host?.lowercased() == "focus" else { return }
        switch url.path.lowercased() {
        case "/pause": pause()
        case "/resume": resume()
        case "/stop": clear()
        case "/done": if let task { TaskActions.toggleDone(task, timer: self, toasts: toasts) }
        default: break
        }
    }

    /// Meldet Vorssaint die Fokus-Sitzung, sobald sich etwas ändert: läuft (ab der heute
    /// erfassten Zeit), pausiert oder beendet. Pomodoro-Pausen zählen als pausiert. Eine
    /// Aufgabe, die nur ausgewählt und nie gestartet wurde, erscheint nicht in der Insel.
    private func syncVorssaint() {
        let state: VorssaintState
        if let task, segmentStart != nil {
            state = .running(task.uid)
        } else if let task, vorssaintState == .running(task.uid) || vorssaintState == .paused(task.uid) {
            state = .paused(task.uid)
        } else {
            state = .stopped
        }
        guard state != vorssaintState else { return }
        switch state {
        case .running: if let task { openVorssaint(startCommand(for: task)) }
        case .paused: openVorssaint("pause")
        case .stopped: openVorssaint("stop")
        }
        vorssaintState = state
    }

    /// Stoppuhr ab der heute erfassten Zeit, dazu Aufgabe, Quest (Name und Farbe) und Ziel für den Fortschritt.
    /// Die Zeit geht mit Nachkommastellen und dem Sendezeitpunkt (`sent`) raus: So rechnet
    /// Vorssaint die Laufzeit des Links mit ein, und beide Uhren springen in derselben Sekunde.
    private func startCommand(for task: TaskItem) -> String {
        let now = Date.now
        let elapsed = elapsedToday(at: now)
        let goal = progressGoal(for: task, elapsed: elapsed)
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+?#"))
        let title = task.title.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let elapsedText = String(format: "%.3f", elapsed)
        let sentText = String(format: "%.3f", now.timeIntervalSince1970)
        var command = "start?elapsed=\(elapsedText)&sent=\(sentText)&goal=\(Int(goal))&title=\(title)"
            + "&source=Tagwerk&callback=tagwerk"
        if let bundleID = Bundle.main.bundleIdentifier { command += "&bundle=\(bundleID)" }
        if let quest = task.quest?.name.addingPercentEncoding(withAllowedCharacters: allowed), !quest.isEmpty {
            command += "&quest=\(quest)"
        }
        if let raw = task.quest?.colorRaw, let color = QuestColor(rawValue: raw) {
            command += "&color=\(color.onBlackHex)"
        }
        return command
    }

    private func openVorssaint(_ command: String) {
        guard let url = URL(string: "vorssaint://focus/\(command)") else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration)
    }
    #endif

    #if os(iOS)
    // MARK: Live-Aktivität (Sperrbildschirm und Dynamic Island)

    /// Startet die Live-Aktivität, sobald der Timer läuft, hält sie bei Pause, Fortsetzen
    /// und Phasenwechsel aktuell und beendet sie, wenn keine Aufgabe mehr aktuell ist.
    private func syncLiveActivity() {
        let activities = Activity<TimerActivityAttributes>.activities
        guard let task else {
            for activity in activities {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        let content = ActivityContent(state: liveActivityState(for: task), staleDate: nil)
        if let activity = activities.first {
            Task { await activity.update(content) }
        } else if isRunning {
            _ = try? Activity.request(attributes: TimerActivityAttributes(), content: content)
        }
    }

    private func liveActivityState(for task: TaskItem) -> TimerActivityAttributes.ContentState {
        let now = Date.now
        let start: Date
        let end: Date
        var phaseLabel: String?
        if usesPomodoro {
            end = now.addingTimeInterval(remaining(at: now))
            start = end.addingTimeInterval(-phaseLength)
            phaseLabel = phase == .focus ? "Fokus \(round) von \(rounds)" : "Pause"
        } else {
            let elapsed = elapsedToday(at: now)
            start = now.addingTimeInterval(-elapsed)
            end = start.addingTimeInterval(progressGoal(for: task, elapsed: elapsed))
        }
        return TimerActivityAttributes.ContentState(
            title: task.title,
            questName: task.quest?.name,
            questColorHex: task.quest?.color.onBlackHex,
            phaseLabel: phaseLabel,
            start: start,
            end: end,
            countsDown: usesPomodoro,
            pausedAt: isRunning ? nil : now
        )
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
