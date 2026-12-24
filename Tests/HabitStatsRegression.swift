import Foundation

enum SettingKey { static let dayStartMinutes = "tagwerkHabitStatsRegression" }

@main
struct HabitStatsRegression {
    static func main() {
        func day(_ month: Int, _ day: Int) -> Date {
            Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day))!
        }
        let today = day(12, 23)
        // Serie: heute noch offen zählt nicht als Unterbrechung, eine Lücke schon.
        let reading = Set([10, 11, 20, 21, 22].map { day(12, $0) })
        precondition(HabitStats(days: reading, created: day(12, 1), today: today).streak == 3)
        precondition(HabitStats(days: reading.union([today]), created: day(12, 1), today: today).streak == 4)
        precondition(HabitStats(days: [day(12, 21)], created: day(12, 1), today: today).streak == 0)
        // Quote zählt ab dem Anlagetag bzw. dem früheren nachgetragenen Häkchen.
        let december = HabitStats.elapsedDays(of: day(12, 1), today: today)
        precondition(december.count == 23)
        let meditation = HabitStats(days: [day(12, 15)], created: today, today: today).count(in: december)
        precondition(meditation.done == 1 && meditation.possible == 9)
        // Vergleich: laufender Monat bis zum selben Tag, vergangener Monat ganz.
        precondition(HabitStats.comparisonDays(of: day(12, 1), today: today).last == day(11, 23))
        precondition(HabitStats.comparisonDays(of: day(11, 1), today: today).count == 31)
        precondition(HabitStats.comparisonDays(of: day(3, 1), today: day(3, 31)).count == 28)
        // Raster: immer 42 Tage, beginnt am ersten Wochentag.
        let grid = HabitStats.grid(of: day(12, 1))
        precondition(grid.count == 42 && grid.contains(day(12, 31)))
        precondition(Calendar.current.component(.weekday, from: grid[0]) == Calendar.current.firstWeekday)
        print("Habit-Serien, Quoten und Monatsraster: OK")
    }
}
