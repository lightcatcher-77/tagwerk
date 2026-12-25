import SwiftUI
import EventKit

/// Ein Termin aus einem Kalender des Geräts (Apple-Kalender, iCloud, Google …). Nur zum Anzeigen.
struct DeviceEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
    let calendarTitle: String
    let location: String?
}

/// Liest Termine der Gerätekalender per EventKit, ausschließlich lesend.
/// Aus bis der Nutzer „Gerätekalender“ im Kalender-Tab einschaltet; erst dann fragt das System nach Zugriff.
/// Welche Kalender sichtbar sind, wird als Liste der ausgeblendeten gespeichert, neue Kalender sind also sichtbar.
@MainActor @Observable
final class DeviceCalendarStore {
    static let shared = DeviceCalendarStore()

    private static let enabledKey = "deviceCalendarEnabled"
    private static let hiddenKey = "deviceCalendarHidden"
    private static let lastRefreshKey = "deviceCalendarLastRefresh"
    private static let refreshInterval: TimeInterval = 15 * 60

    private let store = EKEventStore()
    /// Erhöht sich bei jeder Änderung im Kalender, damit Ansichten neu lesen.
    private(set) var revision = 0
    private(set) var hasAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    private(set) var denied = [EKAuthorizationStatus.denied, .restricted].contains(EKEventStore.authorizationStatus(for: .event))

    var isEnabled: Bool = UserDefaults.standard.bool(forKey: DeviceCalendarStore.enabledKey) {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey); revision += 1 }
    }
    private(set) var hidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: DeviceCalendarStore.hiddenKey) ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: Self.hiddenKey); revision += 1 }
    }

    private init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.revision += 1 }
        }
    }

    /// Termine werden angezeigt, wenn eingeschaltet und erlaubt.
    var isActive: Bool { isEnabled && hasAccess }

    var secondsUntilRefresh: TimeInterval {
        guard isActive else { return Self.refreshInterval }
        let lastRefresh = UserDefaults.standard.object(forKey: Self.lastRefreshKey) as? Date ?? .distantPast
        return max(0, Self.refreshInterval - Date.now.timeIntervalSince(lastRefresh))
    }

    func refreshIfNeeded() {
        if isActive && secondsUntilRefresh == 0 { refresh() }
    }

    /// Fordert neue Daten der Kalenderquellen an und liest die sichtbaren Termine erneut.
    func refresh() {
        guard isActive else { return }
        store.refreshSourcesIfNecessary()
        UserDefaults.standard.set(Date.now, forKey: Self.lastRefreshKey)
        revision += 1
    }

    /// Schaltet die Anzeige ein und fragt dabei einmalig nach Zugriff.
    func enable() async {
        if !hasAccess && !denied {
            _ = try? await store.requestFullAccessToEvents()
        }
        let status = EKEventStore.authorizationStatus(for: .event)
        hasAccess = status == .fullAccess
        denied = [.denied, .restricted].contains(status)
        isEnabled = hasAccess
        if hasAccess { refresh() }
    }

    /// Alle Kalender des Geräts, nach Konto (Quelle) und Name sortiert.
    var calendars: [EKCalendar] {
        _ = revision
        guard hasAccess else { return [] }
        return store.calendars(for: .event).sorted {
            ($0.source.title, $0.title) < ($1.source.title, $1.title)
        }
    }

    func isVisible(_ calendar: EKCalendar) -> Bool { !hidden.contains(calendar.calendarIdentifier) }

    func setVisible(_ visible: Bool, _ calendar: EKCalendar) {
        if visible { hidden.remove(calendar.calendarIdentifier) } else { hidden.insert(calendar.calendarIdentifier) }
    }

    /// Termine der sichtbaren Kalender, die diesen Tag berühren, nach Beginn sortiert.
    func events(on day: Date) -> [DeviceEvent] {
        _ = revision
        guard isActive else { return [] }
        let visible = store.calendars(for: .event).filter(isVisible)
        guard !visible.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: Day.adding(0, to: day), end: Day.end(of: day), calendars: visible)
        return store.events(matching: predicate)
            .filter { Day.includes(start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay, in: day) }
            .sorted { $0.startDate < $1.startDate }
            .map {
                DeviceEvent(id: "\($0.eventIdentifier ?? UUID().uuidString)-\($0.startDate.timeIntervalSince1970)",
                            title: $0.title ?? "Termin", start: $0.startDate, end: $0.endDate,
                            isAllDay: $0.isAllDay, color: Color(cgColor: $0.calendar.cgColor),
                            calendarTitle: $0.calendar.title, location: $0.location)
            }
    }
}
