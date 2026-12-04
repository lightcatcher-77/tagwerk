import Foundation

/// Kleine Datumshelfer für Tag und Woche.
enum Day {
    static var today: Date { Calendar.current.startOfDay(for: .now) }

    static func adding(_ days: Int, to date: Date = today) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.startOfDay(for: date)) ?? date
    }

    static func weekStart(_ date: Date = .now) -> Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    /// Montag der nächsten Woche.
    static var nextWeek: Date { adding(7, to: weekStart()) }

    /// Gestern, heute und die folgenden sieben Tage: der Zeitraum von Plan und Kalender.
    static var planDays: [Date] { (-1...7).map { adding($0) } }

    static func days(ofWeek start: Date) -> [Date] {
        (0..<7).map { adding($0, to: start) }
    }

    static func weekNumber(_ date: Date) -> Int {
        Calendar.current.component(.weekOfYear, from: date)
    }
}
