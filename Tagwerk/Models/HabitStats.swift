import Foundation

/// Auswertung eines Habits aus den Tagen (Tagesanfang), an denen er erledigt wurde.
struct HabitStats {
    let days: Set<Date>
    /// Ab hier zählt der Habit in den Quoten: Anlagetag oder das früheste Häkchen.
    let start: Date
    let today: Date

    init(days: Set<Date>, created: Date, today: Date = Day.today) {
        self.days = days
        self.today = today
        start = min(days.min() ?? created, created)
    }

    /// Tage in Folge bis heute; ein noch offener heutiger Tag unterbricht die Serie nicht.
    var streak: Int {
        var day = days.contains(today) ? today : Day.adding(-1, to: today)
        var count = 0
        while days.contains(day) {
            count += 1
            day = Day.adding(-1, to: day)
        }
        return count
    }

    /// Häkchen und mögliche Tage innerhalb von `range`.
    func count(in range: [Date]) -> (done: Int, possible: Int) {
        (range.filter(days.contains).count, range.filter { $0 >= start }.count)
    }

    static func monthStart(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .month, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    static func month(_ value: Int, from month: Date) -> Date {
        Calendar.current.date(byAdding: .month, value: value, to: month) ?? month
    }

    /// Vergangene Tage des Monats einschließlich heute.
    static func elapsedDays(of month: Date, today: Date = Day.today) -> [Date] {
        let count = Calendar.current.range(of: .day, in: .month, for: month)?.count ?? 30
        return (0..<count).map { Day.adding($0, to: month) }.filter { $0 <= today }
    }

    /// Vergleichszeitraum im Vormonat: im laufenden Monat nur bis zum selben Tag, sonst der ganze Monat.
    static func comparisonDays(of month: Date, today: Date = Day.today) -> [Date] {
        let previous = elapsedDays(of: self.month(-1, from: month), today: today)
        guard month == monthStart(today) else { return previous }
        return Array(previous.prefix(Calendar.current.component(.day, from: today)))
    }

    /// Sechs volle Wochen ab der Woche des Monatsersten, damit der Kalender beim Blättern nicht springt.
    static func grid(of month: Date) -> [Date] {
        let lead = (Calendar.current.component(.weekday, from: month) - Calendar.current.firstWeekday + 7) % 7
        return (0..<42).map { Day.adding($0 - lead, to: month) }
    }
}
