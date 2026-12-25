import Foundation

enum TWFormat {
    /// "0:45", "1:05", "12:30" (Stunden:Minuten), für alle Dauern außer dem laufenden Timer
    static func duration(_ seconds: TimeInterval) -> String { duration(minutes: Int(seconds) / 60) }
    static func duration(minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
    /// Dauer zwischen zwei Uhrzeiten, gerechnet aus den angezeigten Minuten ("14:40–16:15" = 95 min),
    /// damit Zeitraum und Dauer im Kalender immer zusammenpassen.
    static func span(from start: Date, to end: Date) -> TimeInterval {
        func minutes(_ d: Date) -> Double { (d.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 }
        return max(0, minutes(end) - minutes(start))
    }
    /// "Mittwoch, 2. Dezember"
    static func dayTitle(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
    /// Wie die Plan-Überschriften: "Heute", "Morgen", "Di. 8. Dez." oder "Irgendwann" (nil)
    static func planDay(_ day: Date?) -> String {
        guard let day else { return "Irgendwann" }
        switch Calendar.current.dateComponents([.day], from: Day.today, to: day).day {
        case -1: return "Gestern"
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2: return "Übermorgen"
        default: return shortDay(day)
        }
    }
    /// "Do. 24. Dez.", in anderen Jahren mit Jahr
    static func shortDay(_ day: Date) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        return day.formatted(Calendar.current.isDate(day, equalTo: .now, toGranularity: .year) ? style : style.year())
    }
    /// "31. Jan.", in anderen Jahren mit Jahr
    static func dayMonth(_ date: Date) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return date.formatted(Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) ? style : style.year())
    }
    /// "09:12"
    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }
    /// "14:32" bzw. "1:02:05"
    static func countdown(_ seconds: TimeInterval) -> String {
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(Int(seconds.rounded(.up))).formatted(.time(pattern: pattern))
    }
    /// Wie `countdown`, aber für hochzählende Zeit abgerundet, wie `Text(timerInterval:)` und Vorssaints Insel.
    static func stopwatch(_ seconds: TimeInterval) -> String {
        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(Int(max(0, seconds).rounded(.down))).formatted(.time(pattern: pattern))
    }
    /// "62 %" mit schmalem Leerzeichen
    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))\u{202F}%" }
}
