import SwiftUI
import EventKit

struct DeviceReminder: Identifiable {
    let id: String
    let title: String
    let due: Date
    let list: String
    let color: Color
    let editable: Bool
    let isCompleted: Bool
    let completedAt: Date?
    let hasTime: Bool
    var day: Date { Day.reminderDay(for: due, hasTime: hasTime) }
}

@MainActor @Observable
final class DeviceReminderStore {
    static let shared = DeviceReminderStore()
    private let store = EKEventStore()
    private(set) var hasAccess = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    private(set) var denied = [EKAuthorizationStatus.denied, .restricted].contains(EKEventStore.authorizationStatus(for: .reminder))
    private(set) var reminders: [DeviceReminder] = []
    private(set) var completedToday: [DeviceReminder] = []
    private(set) var error: String?
    private var generation = 0
    private(set) var order = UserDefaults.standard.stringArray(forKey: "reminderOrder") ?? []
    private(set) var todayOrder = UserDefaults.standard.stringArray(forKey: "reminderTodayOrder") ?? []
    private(set) var planOrders = UserDefaults.standard.dictionary(forKey: "reminderPlanOrders") as? [String: [String]] ?? [:]
    var isEnabled = UserDefaults.standard.bool(forKey: "deviceRemindersEnabled") {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "deviceRemindersEnabled")
            refresh()
        }
    }
    private(set) var hidden = Set(UserDefaults.standard.stringArray(forKey: "deviceRemindersHidden") ?? []) {
        didSet {
            UserDefaults.standard.set(Array(hidden), forKey: "deviceRemindersHidden")
            refresh()
        }
    }
    var isActive: Bool { isEnabled && hasAccess }
    var lists: [EKCalendar] {
        guard hasAccess else { return [] }
        return store.calendars(for: .reminder).sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
    }

    private init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func enable() async {
        let currentStatus = EKEventStore.authorizationStatus(for: .reminder)
        hasAccess = currentStatus == .fullAccess
        denied = [.denied, .restricted].contains(currentStatus)
        if !hasAccess && !denied { _ = try? await store.requestFullAccessToReminders() }
        let status = EKEventStore.authorizationStatus(for: .reminder)
        hasAccess = status == .fullAccess
        denied = [.denied, .restricted].contains(status)
        isEnabled = hasAccess
    }

    func isVisible(_ list: EKCalendar) -> Bool { !hidden.contains(list.calendarIdentifier) }
    func setVisible(_ visible: Bool, _ list: EKCalendar) {
        if visible { hidden.remove(list.calendarIdentifier) } else { hidden.insert(list.calendarIdentifier) }
    }

    func refresh() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        hasAccess = status == .fullAccess
        denied = [.denied, .restricted].contains(status)
        generation += 1
        let current = generation
        guard isActive else { reminders = []; completedToday = []; return }
        let selected = lists.filter(isVisible)
        guard !selected.isEmpty else { reminders = []; completedToday = []; return }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: selected)
        store.fetchReminders(matching: predicate) { [weak self] values in
            Task { @MainActor in
                guard let self, self.generation == current else { return }
                self.reminders = (values ?? []).compactMap { item in
                    guard let components = item.dueDateComponents, let due = components.date else { return nil }
                    return DeviceReminder(id: item.calendarItemIdentifier, title: item.title ?? "Erinnerung", due: due,
                                          list: item.calendar.title, color: Color(cgColor: item.calendar.cgColor),
                                          editable: item.calendar.allowsContentModifications,
                                          isCompleted: item.isCompleted, completedAt: item.completionDate,
                                          hasTime: components.hour != nil)
                }.sorted { $0.due < $1.due }
            }
        }
        let completed = store.predicateForCompletedReminders(withCompletionDateStarting: Day.start(of: Day.today),
                                                              ending: Day.end(of: Day.today), calendars: selected)
        store.fetchReminders(matching: completed) { [weak self] values in
            Task { @MainActor in
                guard let self, self.generation == current else { return }
                self.completedToday = (values ?? []).compactMap { item in
                    guard let due = item.dueDateComponents?.date, let completedAt = item.completionDate,
                          Day.contains(completedAt, in: Day.today) else { return nil }
                    return DeviceReminder(id: item.calendarItemIdentifier, title: item.title ?? "Erinnerung", due: due,
                                          list: item.calendar.title, color: Color(cgColor: item.calendar.cgColor),
                                          editable: item.calendar.allowsContentModifications,
                                          isCompleted: true, completedAt: completedAt,
                                          hasTime: item.dueDateComponents?.hour != nil)
                }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
            }
        }
    }

    @discardableResult
    func setCompleted(_ reminder: DeviceReminder, to completed: Bool) -> Bool {
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder else {
            error = "Die Erinnerung wurde nicht gefunden. Bitte aktualisieren."
            refresh()
            return false
        }
        guard item.isCompleted != completed else {
            error = "Der Status der Erinnerung hat sich bereits geändert."
            refresh()
            return false
        }
        item.isCompleted = completed
        do { try store.save(item, commit: true); error = nil; refresh(); return true }
        catch { self.error = "Die Erinnerung konnte nicht geändert werden: \(error.localizedDescription)"; refresh(); return false }
    }

    func sorted(_ values: [DeviceReminder]) -> [DeviceReminder] {
        values.sorted {
            let a = order.firstIndex(of: $0.id) ?? Int.max
            let b = order.firstIndex(of: $1.id) ?? Int.max
            return a == b ? $0.due < $1.due : a < b
        }
    }

    func onDay(_ day: Date) -> [DeviceReminder] {
        sorted(reminders.filter { $0.day == Calendar.current.startOfDay(for: day) })
    }

    func setPlanOrder(_ ids: [String], for day: Date) {
        let key = String(Calendar.current.startOfDay(for: day).timeIntervalSince1970)
        planOrders[key] = ids
        UserDefaults.standard.set(planOrders, forKey: "reminderPlanOrders")
    }

    func planOrder(for day: Date) -> [String] {
        let key = String(Calendar.current.startOfDay(for: day).timeIntervalSince1970)
        if let saved = planOrders[key] { return saved }
        if Calendar.current.isDate(day, inSameDayAs: Day.today) {
            return todayOrder.map { id in
                if id.hasPrefix("task:") { return String(id.dropFirst(5)) }
                if id.hasPrefix("reminder:") { return "reminder-" + id.dropFirst(9) }
                return id
            }
        }
        return []
    }

    func setTodayOrder(_ ids: [String]) {
        todayOrder = ids
        UserDefaults.standard.set(ids, forKey: "reminderTodayOrder")
    }

    func move(_ sourceID: String, before targetID: String) {
        guard sourceID != targetID, reminders.contains(where: { $0.id == sourceID }),
              reminders.contains(where: { $0.id == targetID }) else { return }
        var ids = order.filter { $0 != sourceID }
        if !ids.contains(targetID) { ids.append(targetID) }
        ids.insert(sourceID, at: ids.firstIndex(of: targetID)!)
        order = ids
        UserDefaults.standard.set(ids, forKey: "reminderOrder")
    }

    @discardableResult
    func moveToDay(_ reminder: DeviceReminder, day: Date) -> Bool {
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder,
              item.calendar.allowsContentModifications, !item.isCompleted,
              var components = item.dueDateComponents else {
            error = "Die Erinnerung ist nicht mehr bearbeitbar."
            refresh()
            return false
        }
        let date = Calendar.current.dateComponents([.year, .month, .day], from: day)
        components.year = date.year
        components.month = date.month
        components.day = date.day
        item.dueDateComponents = components
        do { try store.save(item, commit: true); error = nil; refresh(); return true }
        catch { self.error = "Das Datum konnte nicht gespeichert werden: \(error.localizedDescription)"; refresh(); return false }
    }

    @discardableResult
    func setDue(_ reminder: DeviceReminder, to date: Date) -> Bool {
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder,
              item.calendar.allowsContentModifications, !item.isCompleted else {
            error = "Die Erinnerung ist nicht mehr bearbeitbar."
            refresh()
            return false
        }
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        components.calendar = Calendar.current
        components.timeZone = Calendar.current.timeZone
        item.dueDateComponents = components
        do { try store.save(item, commit: true); error = nil; refresh(); return true }
        catch { self.error = "Die Uhrzeit konnte nicht gespeichert werden: \(error.localizedDescription)"; refresh(); return false }
    }
}
