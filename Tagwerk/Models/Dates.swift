import Foundation

/// Kleine Datumshelfer für Tag und Woche.
enum Day {
    static var startMinutes: Int { UserDefaults.standard.integer(forKey: SettingKey.dayStartMinutes) }

    /// Tagesdatum eines Zeitpunkts; gespeicherte Aufgabentage bleiben bei Mitternacht.
    static func label(for instant: Date) -> Date {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: instant)
        return instant < start(of: midnight) ? adding(-1, to: midnight) : midnight
    }

    static func start(of day: Date) -> Date {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: day)
        return calendar.date(bySettingHour: startMinutes / 60, minute: startMinutes % 60, second: 0, of: midnight) ?? midnight
    }

    static func end(of day: Date) -> Date { start(of: adding(1, to: day)) }
    static func contains(_ instant: Date, in day: Date) -> Bool { instant >= start(of: day) && instant < end(of: day) }
    /// Datumsangaben ohne Uhrzeit bezeichnen den Kalendertag, keinen Zeitpunkt.
    static func reminderDay(for due: Date, hasTime: Bool) -> Date {
        hasTime ? label(for: due) : Calendar.current.startOfDay(for: due)
    }
    /// Gehört ein Termin zu diesem Tag? Ganztägige zählen von Mitternacht bis Mitternacht, auch wenn der Tag später beginnt.
    static func includes(start: Date, end: Date, isAllDay: Bool, in day: Date) -> Bool {
        let from = isAllDay ? adding(0, to: day) : self.start(of: day)
        let to = isAllDay ? adding(1, to: day) : self.end(of: day)
        return start < to && (end > from || start >= from)
    }

    static var today: Date { label(for: .now) }

    static func adding(_ days: Int, to date: Date = today) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.startOfDay(for: date)) ?? date
    }

    static func weekStart(_ date: Date = today) -> Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    static func monday(of date: Date) -> Date {
        let weekday = Calendar.current.component(.weekday, from: date)
        return adding(-((weekday + 5) % 7), to: date)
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
