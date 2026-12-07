import Foundation

enum TWFormat {
    /// "00:45", "01:05", "12:30" (Stunden:Minuten)
    static func duration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
    /// "0:30", "2:36" (Stunden:Minuten, Stunde ohne führende Null)
    static func hmm(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        return String(format: "%d:%02d", m / 60, m % 60)
    }
    /// "1 h 30", "2 h 05", unter einer Stunde "45 min"
    static func hm(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        return m < 60 ? "\(m) min" : String(format: "%d h %02d", m / 60, m % 60)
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
        default: return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }
    /// "31. Januar"
    static func dayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide))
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
