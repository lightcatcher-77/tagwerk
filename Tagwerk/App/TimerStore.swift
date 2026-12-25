import SwiftUI
import SwiftData
import CoreData
import Combine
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
    /// Letzter Befehl war ein Stopp, auch von einem anderen Gerät; Abschließen einer Aufgabe zählt nicht.
    private(set) var wasStopped = false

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
    /// Aufgabe, für die der System-Fokus schon gestartet wurde; Fortsetzen löst ihn nicht erneut aus.
    private var systemFocusTask: UUID?

    private var ticker: Task<Void, Never>?
    private let toasts: ToastCenter

    private var context: ModelContext?
    private var latest: TimerCommand?
    private var imports: AnyCancellable?

    init(toasts: ToastCenter) {
        self.toasts = toasts
    }

    // MARK: Zustand

    var isActive: Bool { task != nil }
    var isRunning: Bool { segmentStart != nil || phaseEnd != nil }
    var isPaused: Bool { isActive && !isRunning }

    private(set) var rounds = SettingDefault.rounds
    private(set) var focusLength = Double(SettingDefault.focusMinutes * 60)
    private(set) var restLength = Double(SettingDefault.breakMinutes * 60)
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

    func start(_ item: TaskItem) {
        if isCurrent(item) {
            resume()
        } else {
            if let task, isRunning { toasts.show("„\(task.title)“ pausiert") }
            let wasRunning = isRunning
            select(item, running: true)
            startSystemFocus(for: item, wasRunning: wasRunning)
        }
    }

    private func startSystemFocus(for item: TaskItem, wasRunning: Bool) {
        if !wasRunning && systemFocusTask != item.uid { SystemFocusShortcut.run() }
        systemFocusTask = item.uid
    }

    func select(_ item: TaskItem) { select(item, running: false) }

    private func select(_ item: TaskItem, running: Bool) {
        let command = newCommand(for: item)
        command.running = running
        command.pomodoro = UserDefaults.standard.bool(forKey: SettingKey.pomodoroEnabled)
        command.rounds = Self.setting(SettingKey.rounds, SettingDefault.rounds)
        command.focusLength = Double(Self.setting(SettingKey.focusMinutes, SettingDefault.focusMinutes)) * 60
        command.restLength = Double(Self.setting(SettingKey.breakMinutes, SettingDefault.breakMinutes)) * 60
        commit(command, task: item)
    }

    func resume() {
        guard let task, !isRunning else { return }
        let command = continuation(for: task)
        command.running = true
        commit(command, task: task)
        startSystemFocus(for: task, wasRunning: false)
    }

    func pause() {
        guard let task, isRunning else { return }
        commit(continuation(for: task), task: task)
    }

    func togglePause() { isRunning ? pause() : resume() }

    func clear() {
        guard isActive else { return }
        commit(newCommand(for: nil), task: nil)
        systemFocusTask = nil
    }

    func finish(_ item: TaskItem, next: TaskItem? = nil) {
        guard isCurrent(item) else { return }
        if let next { select(next) } else { clear() }
    }

    func skip() {
        guard let task, usesPomodoro else { return }
        let command = continuation(for: task)
        command.running = isRunning
        command.remaining = nil
        if phase == .rest {
            command.round += 1
            command.rest = false
        } else if round < rounds {
            command.rest = true
        } else {
            command.round = 1
            command.running = false
        }
        commit(command, task: task)
        phaseChanges += 1
    }

    private func newCommand(for item: TaskItem?) -> TimerCommand {
        // Auch bei kleiner Uhrabweichung liegt eine Antwort hinter dem bekannten Befehl.
        let date = max(Date.now, latest?.issuedAt.addingTimeInterval(0.001) ?? .distantPast)
        return TimerCommand(at: date, task: item)
    }

    private func continuation(for item: TaskItem) -> TimerCommand {
        let command = newCommand(for: item)
        command.pomodoro = usesPomodoro
        command.rest = phase == .rest
        command.round = round
        command.rounds = rounds
        command.focusLength = focusLength
        command.restLength = restLength
        if usesPomodoro { command.remaining = remaining(at: command.issuedAt) }
        return command
    }

    private static func setting(_ key: String, _ fallback: Int) -> Int {
        let value = UserDefaults.standard.integer(forKey: key)
        return value > 0 ? value : fallback
    }

    @discardableResult
    private func commit(_ command: TimerCommand, task item: TaskItem?) -> Bool {
        guard let context else { return false }
        // Das Speichern löst über RootView sofort refresh() aus; danach ist `latest` schon dieser Befehl.
        let previous = latest
        do {
            try context.transaction {
                context.insert(command)
                if let item { command.reserveEntries(for: item, in: context) }
                latest?.settleEntries(until: command.issuedAt, now: max(.now, command.issuedAt), in: context)
            }
            wasStopped = try isStop(command, after: previous)
            display(command, task: item, now: .now)
            return true
        } catch {
            toasts.show("Timer konnte nicht gespeichert werden")
            return false
        }
    }

    func restore(from context: ModelContext) {
        self.context = context
        refresh()
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "timer.taskUID"), let uid = UUID(uuidString: raw) {
            do {
                if latest == nil, let item = try findTask(uid), !item.isDone {
                    let start = defaults.object(forKey: "timer.segmentStart") as? Date
                    let command = TimerCommand(at: start ?? item.createdAt, task: item)
                    command.running = start != nil
                    guard commit(command, task: item) else { return }
                }
                defaults.removeObject(forKey: "timer.taskUID")
                defaults.removeObject(forKey: "timer.segmentStart")
            } catch { toasts.show("Vorheriger Timer konnte nicht geladen werden") }
        }
        imports = NotificationCenter.default.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
            .compactMap { $0.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event }
            .filter { $0.type == .import && $0.endDate != nil }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
    }

    private func findTask(_ uid: UUID) throws -> TaskItem? {
        try context?.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })).first
    }

    private func isStop(_ command: TimerCommand?, after previous: TimerCommand?) throws -> Bool {
        guard let command, command.taskUID == nil else { return false }
        return try previous?.taskUID.flatMap { try findTask($0) }?.isDone != true
    }

    /// Ein später importierter Offline-Befehl kann auch einen älteren Block verkürzen.
    func refresh() {
        guard let context else { return }
        do {
            let history = try context.fetch(FetchDescriptor<TimerCommand>(
                sortBy: [SortDescriptor(\.issuedAt), SortDescriptor(\.tieBreaker)]))
            let now = Date.now
            for (index, command) in history.enumerated() {
                let next = index + 1 < history.count ? history[index + 1].issuedAt : nil
                command.settleEntries(until: next, now: now, in: context)
            }
            if context.hasChanges { try context.save() }
            let command = history.last
            let item = try command?.taskUID.flatMap { try findTask($0) }
            wasStopped = try isStop(command, after: history.dropLast().last)
            display(command, task: item?.isDone == false ? item : nil, now: now)
        } catch { toasts.show("Timer konnte nicht geladen werden") }
    }

    private func display(_ command: TimerCommand?, task item: TaskItem?, now: Date) {
        ticker?.cancel()
        latest = command
        task = item
        usesPomodoro = item != nil && command?.pomodoro == true
        rounds = command?.rounds ?? SettingDefault.rounds
        focusLength = command?.focusLength ?? Double(SettingDefault.focusMinutes * 60)
        restLength = command?.restLength ?? Double(SettingDefault.breakMinutes * 60)
        let active = item == nil ? nil : command?.phases.first { ($0.end ?? .distantFuture) > now }
        segmentStart = active?.rest == false ? active?.start : nil
        phaseEnd = active?.end
        let paused = item != nil && command?.running == false
        pausedRemaining = paused ? command?.remaining : nil
        phase = (active?.rest ?? (paused && command?.rest == true)) ? .rest : .focus
        round = active?.round ?? (paused ? command?.round ?? 1 : 1)
        if let phaseEnd {
            ticker = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(0, phaseEnd.timeIntervalSinceNow))) }
                catch { return }
                self?.phaseChanges += 1
                self?.refresh()
                if self?.isPaused == true { self?.toasts.show("Alle \(self?.rounds ?? 1) Runden beendet") }
            }
        }
        #if os(macOS)
        // Tests mit flüchtigen Daten dürfen die echte Dynamic Island nicht steuern.
        if context?.container.configurations.contains(where: { !$0.isStoredInMemoryOnly }) == true {
            syncVorssaint()
        }
        #else
        syncLiveActivity()
        #endif
    }

    #if os(macOS)
    // MARK: Vorssaint-Insel (Feature „Focus“ in Vorssaint, vorssaint://focus-Links)

    private enum VorssaintState: Equatable { case stopped, paused(UUID), running(UUID, String?) }

    /// Zuletzt an Vorssaint gemeldeter Zustand; gesendet wird nur, was sich ändert.
    private var vorssaintState = VorssaintState.stopped

    /// Antwort auf die Knöpfe in Vorssaints Insel: tagwerk://focus/pause, /resume, /stop
    /// (Timer beenden, Zeit gebucht) und /done (Aufgabe erledigt).
    /// Tagwerk bleibt Herr über den Timer und meldet den neuen Zustand über syncVorssaint zurück.
    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "tagwerk", url.host?.lowercased() == "focus" else { return }
        switch url.path.lowercased() {
        case "/toggle":
            if isActive { togglePause(); return }
            // Gleiche Reihenfolge und Tagesgrenze wie FocusView.openToday.
            let query = FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
            let items = try? context?.fetch(query)
            if let first = items?.first(where: { !$0.isDone && ($0.day ?? .distantFuture) <= Day.today }) {
                start(first)
            }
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
            state = .running(task.uid, latest?.tieBreaker)
        } else if let task, case .running(let uid, _) = vorssaintState, uid == task.uid {
            state = .paused(task.uid)
        } else if let task, vorssaintState == .paused(task.uid) {
            state = .paused(task.uid)
        } else {
            state = .stopped
        }
        guard state != vorssaintState else { return }
        switch state {
        case .running: if let task { openVorssaint(startCommand(for: task)) }
        case .paused:
            let elapsed = String(format: "%.3f", elapsedToday())
            openVorssaint("pause?elapsed=\(elapsed)")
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

    /// Letzte Änderung an der Live-Aktivität; die Knöpfe dort warten darauf.
    private(set) var liveActivityUpdate: Task<Void, Never>?

    /// Startet die Live-Aktivität, sobald der Timer läuft, hält sie bei Pause, Fortsetzen
    /// und Phasenwechsel aktuell und beendet sie, wenn keine Aufgabe mehr aktuell ist.
    private func syncLiveActivity() {
        let activities = Activity<TimerActivityAttributes>.activities
        guard let task else {
            liveActivityUpdate = Task {
                for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        let state = liveActivityState(for: task)
        // Nach der vollen Stunde zeichnet iOS die Aktivität neu, dann beginnt der Balken von vorn.
        let content = ActivityContent(state: state, staleDate: isRunning && state.hourStart != nil ? state.end : nil)
        if let activity = activities.first {
            liveActivityUpdate = Task { await activity.update(content) }
        } else if isRunning {
            _ = try? Activity.request(attributes: TimerActivityAttributes(), content: content)
        }
    }

    private func liveActivityState(for task: TaskItem) -> TimerActivityAttributes.ContentState {
        let now = Date.now
        let start: Date
        let end: Date
        var hourStart: Date?
        var phaseLabel: String?
        if usesPomodoro {
            end = now.addingTimeInterval(remaining(at: now))
            start = end.addingTimeInterval(-phaseLength)
            phaseLabel = phase == .focus ? "Fokus \(round) von \(rounds)" : "Pause"
        } else {
            let elapsed = elapsedToday(at: now)
            start = now.addingTimeInterval(-elapsed)
            end = start.addingTimeInterval(progressGoal(for: task, elapsed: elapsed))
            if TimeInterval(task.estimatedMinutes * 60) <= elapsed { hourStart = end.addingTimeInterval(-3600) }
        }
        return TimerActivityAttributes.ContentState(
            title: task.title,
            questName: task.quest?.name,
            questColorHex: task.quest?.color.onBlackHex,
            phaseLabel: phaseLabel,
            start: start,
            end: end,
            hourStart: hourStart,
            countsDown: usesPomodoro,
            pausedAt: isRunning ? nil : now
        )
    }
    #endif

}
