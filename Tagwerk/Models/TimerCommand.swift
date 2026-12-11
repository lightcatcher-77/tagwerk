import Foundation
import SwiftData

/// Ein Bedienvorgang pro Datensatz. Auch offline erstellte Befehle haben auf allen
/// Geräten dieselbe Reihenfolge. Der nächste Befehl begrenzt die Laufzeit des vorigen.
@Model
final class TimerCommand {
    var issuedAt: Date = Date.now
    var tieBreaker: String = UUID().uuidString
    var taskUID: UUID?
    var running = false
    var pomodoro = false
    var rest = false
    var round = 1
    var rounds = 4
    var focusLength: Double = 1500
    var restLength: Double = 300
    var remaining: Double?

    @Relationship(deleteRule: .nullify, inverse: \TimeEntry.timerCommand)
    var entries: [TimeEntry]? = []

    init(at date: Date, task: TaskItem?) {
        issuedAt = date
        taskUID = task?.uid
    }

    struct Phase {
        let start: Date
        let end: Date?
        let rest: Bool
        let round: Int
    }

    /// Die Phasengrenzen hängen ausschließlich vom ursprünglichen Befehl ab.
    var phases: [Phase] {
        guard running else { return [] }
        guard pomodoro else { return [Phase(start: issuedAt, end: nil, rest: false, round: 1)] }
        var result: [Phase] = []
        var start = issuedAt
        var isRest = rest
        var number = round
        var length = remaining ?? (rest ? restLength : focusLength)
        while number <= rounds {
            let end = start.addingTimeInterval(length)
            result.append(Phase(start: start, end: end, rest: isRest, round: number))
            if isRest { number += 1 }
            else if number == rounds { break }
            isRest.toggle()
            start = end
            length = isRest ? restLength : focusLength
        }
        return result
    }

    /// Schon beim Start erhält jeder Fokusblock genau einen gemeinsamen Zeiteintrag.
    /// Er erscheint erst nach Abschluss. Zwei Geräte können denselben Block abschließen.
    func reserveEntries(for task: TaskItem, in context: ModelContext) {
        for phase in phases where !phase.rest {
            let entry = TimeEntry(start: phase.start, end: phase.start)
            context.insert(entry)
            entry.isTimerPending = true
            entry.timerLimit = phase.end
            entry.timerCommand = self
            entry.task = task
        }
    }

    func settleEntries(until next: Date?, now: Date, in context: ModelContext) {
        for entry in entries ?? [] {
            guard let end = [entry.timerLimit, next].compactMap({ $0 }).min(), end <= now else { continue }
            if end.timeIntervalSince(entry.start) < 5 {
                context.delete(entry)
            } else {
                if entry.end != end { entry.end = end }
                if entry.isTimerPending { entry.isTimerPending = false }
            }
        }
    }
}
