import SwiftUI
import SwiftData

/// Der eine Fokus-Timer der App (immer nur einer gleichzeitig).
/// Arbeitet nach Pomodoro: Fokus-Phase → Pause → nächste Runde.
/// Nur Fokus-Zeit wird als Zeiteintrag im Logbuch gespeichert.
@MainActor @Observable
final class TimerStore {
    enum Phase { case focus, rest }

    // Einstellungen (später in den Einstellungen änderbar)
    let focusLength: TimeInterval = 25 * 60
    let restLength: TimeInterval = 5 * 60
    let rounds = 4

    private(set) var task: TaskItem?
    private(set) var phase: Phase = .focus
    private(set) var round = 1
    /// Ende der laufenden Phase; nil, wenn pausiert oder kein Timer läuft.
    private(set) var phaseEnd: Date?
    /// Restzeit der Phase, solange pausiert.
    private(set) var pausedRemaining: TimeInterval?
    /// Zählt Phasenwechsel hoch (Auslöser für Haptik).
    private(set) var phaseChanges = 0

    private var segmentStart: Date?
    private var sessionEntries: [TimeEntry] = []
    private var ticker: Task<Void, Never>?
    private let toasts: ToastCenter

    init(toasts: ToastCenter) {
        self.toasts = toasts
    }

    var isActive: Bool { task != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var phaseLength: TimeInterval { phase == .focus ? focusLength : restLength }

    func isRunning(_ item: TaskItem) -> Bool {
        task?.persistentModelID == item.persistentModelID
    }

    func remaining(at date: Date = .now) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let phaseEnd else { return phaseLength }
        return max(0, phaseEnd.timeIntervalSince(date))
    }

    func progress(at date: Date = .now) -> Double {
        1 - remaining(at: date) / phaseLength
    }

    // MARK: Steuerung

    func start(_ item: TaskItem) {
        if isActive { stop() }
        task = item
        phase = .focus
        round = 1
        pausedRemaining = nil
        phaseEnd = Date.now.addingTimeInterval(focusLength)
        segmentStart = .now
        sessionEntries = []
        startTicking()
    }

    func togglePause() {
        guard isActive else { return }
        if let remaining = pausedRemaining {
            pausedRemaining = nil
            phaseEnd = Date.now.addingTimeInterval(remaining)
            if phase == .focus { segmentStart = .now }
        } else {
            pausedRemaining = remaining()
            phaseEnd = nil
            recordSegment()
        }
    }

    /// Beendet die Sitzung und zeigt „42 min erfasst“ mit Widerrufen.
    func stop() {
        guard isActive else { return }
        recordSegment()
        let entries = sessionEntries
        let total = entries.reduce(0) { $0 + $1.duration }
        reset()
        guard !entries.isEmpty else { return }
        toasts.show("\(TWFormat.duration(total)) erfasst") {
            for entry in entries { entry.modelContext?.delete(entry) }
        }
    }

    /// Springt zur nächsten Phase (Fokus → Pause → nächste Runde).
    func skip() {
        guard isActive else { return }
        advancePhase()
    }

    // MARK: Intern

    private func advancePhase() {
        let wasPaused = isPaused
        pausedRemaining = nil
        switch phase {
        case .focus:
            recordSegment()
            if round >= rounds {
                stop()
                return
            }
            phase = .rest
            phaseEnd = Date.now.addingTimeInterval(restLength)
        case .rest:
            round += 1
            phase = .focus
            phaseEnd = Date.now.addingTimeInterval(focusLength)
            segmentStart = .now
        }
        if wasPaused { keepPaused() }
        phaseChanges += 1
    }

    /// Bleibt nach einem Phasenwechsel pausiert, wenn vorher pausiert war.
    private func keepPaused() {
        pausedRemaining = remaining()
        phaseEnd = nil
        segmentStart = nil
    }

    private func recordSegment() {
        defer { segmentStart = nil }
        guard phase == .focus, let start = segmentStart, let task,
              let context = task.modelContext else { return }
        let end = Date.now
        guard end.timeIntervalSince(start) >= 5 else { return }
        let entry = TimeEntry(start: start, end: end)
        context.insert(entry)
        entry.task = task
        sessionEntries.append(entry)
    }

    private func reset() {
        ticker?.cancel()
        ticker = nil
        task = nil
        phase = .focus
        round = 1
        phaseEnd = nil
        pausedRemaining = nil
        segmentStart = nil
        sessionEntries = []
    }

    private func startTicking() {
        ticker?.cancel()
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
