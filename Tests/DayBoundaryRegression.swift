import Foundation

enum SettingKey { static let dayStartMinutes = "tagwerkDayBoundaryRegression" }

@main
struct DayBoundaryRegression {
    static func main() {
        let calendar = Calendar.current
        func instant(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        }
        let monday = calendar.startOfDay(for: instant(14, 12))
        for day in 14...20 {
            precondition(Day.monday(of: instant(day, 12)) == monday)
        }
        precondition(Day.monday(of: Day.adding(-1, to: instant(15, 12))) == monday)
        precondition(Day.monday(of: Day.adding(-1, to: instant(20, 12))) == monday)
        precondition(Day.monday(of: Day.adding(-1, to: monday)) == Day.adding(-7, to: monday))
        precondition(Day.adding(7, to: Day.monday(of: instant(17, 12))) == Day.adding(7, to: monday))
        UserDefaults.standard.set(180, forKey: SettingKey.dayStartMinutes)
        precondition(Day.label(for: instant(15, 2, 59)) == monday)
        precondition(Day.label(for: instant(15, 3)) == Day.adding(1, to: monday))
        precondition(Day.contains(instant(15, 2, 59), in: monday))
        precondition(!Day.contains(instant(15, 3), in: monday))
        precondition(Day.reminderDay(for: instant(15, 0), hasTime: false) == Day.adding(1, to: monday))
        precondition(Day.reminderDay(for: instant(15, 0), hasTime: true) == monday)
        precondition(Day.reminderDay(for: instant(15, 3), hasTime: true) == Day.adding(1, to: monday))
        UserDefaults.standard.set(0, forKey: SettingKey.dayStartMinutes)
        precondition(Day.label(for: instant(15, 0)) == Day.adding(1, to: monday))
        UserDefaults.standard.removeObject(forKey: SettingKey.dayStartMinutes)
        print("Tagesgrenze: Regressionen bestanden")
    }
}
