import CloudKit
import Combine
import CoreData
import SwiftData
import OSLog

/// Nur dieser Container spiegelt den gemeinsamen Store. Der Kontext der Oberfläche
/// bleibt bei einer erneuten CloudKit-Einrichtung samt offenen Änderungen erhalten.
@MainActor
final class CloudSync {
    private let makeContainer: () throws -> ModelContainer
    private var mirror: ModelContainer?
    private var events: AnyCancellable?
    private var failures: Set<NSPersistentCloudKitContainer.EventType> = []
    private var retry: Task<Void, Never>?
    private let delay: Duration
    private var nextDelay: Duration
    /// Stand der eigenen Nachfrage bei iCloud und Timer-Befehle, die lokal noch fehlen.
    private var changeToken: CKServerChangeToken?
    private var missing: Set<String> = []
    private var nextReconnect = ContinuousClock.now
    private let log = Logger(subsystem: "com.lightcatcher77.tagwerk", category: "CloudSync")

    init(delay: Duration = .seconds(30), makeContainer: @escaping () throws -> ModelContainer) {
        self.makeContainer = makeContainer
        self.delay = delay
        nextDelay = delay
        events = NotificationCenter.default.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
            .compactMap { $0.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event }
            .filter { $0.endDate != nil }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                if event.succeeded || event.error != nil {
                    self?.finished(event.type, error: event.error)
                }
            }
        connect()
    }

    private func connect() {
        do {
            mirror = try makeContainer()
            log.info("CloudKit-Spiegelung eingerichtet")
        } catch {
            log.error("CloudKit-Einrichtung fehlgeschlagen: \((error as NSError).code)")
            scheduleRetry()
        }
    }

    func finished(_ type: NSPersistentCloudKitContainer.EventType, error: Error?) {
        guard let error else {
            // Ein leerer Export bestätigt keinen erfolgreichen Import.
            failures.remove(type)
            guard failures.isEmpty, mirror != nil else { return }
            retry?.cancel()
            retry = nil
            nextDelay = delay
            return
        }
        // Verbindungsfehler behandelt CloudKit selbst. Nach einem internen Fehler
        // kann die Spiegelung aber auch weitere Push-Nachrichten ablehnen.
        var cause: NSError? = error as NSError
        while let current = cause {
            if current.domain == CKErrorDomain && current.code == CKError.internalError.rawValue {
                failures.insert(type)
                scheduleRetry()
                return
            }
            cause = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
    }

    private func scheduleRetry() {
        guard retry == nil else { return }
        let wait = nextDelay
        nextDelay = min(wait * 2, .seconds(900))
        log.notice("CloudKit wird in \(wait.components.seconds) Sekunden erneut eingerichtet")
        retry = Task { [weak self] in
            do { try await Task.sleep(for: wait) } catch { return }
            guard let self else { return }
            await reconnect()
        }
    }

    private func reconnect() async {
        failures.removeAll()
        mirror = nil
        // Core Data Zeit geben, den bisherigen Store abzumelden.
        await Task.yield()
        retry = nil
        connect()
    }

    /// Core Data holt Änderungen nur nach einer Push-Nachricht, und die stellt Apple nicht garantiert zu.
    /// Solange die App offen ist, fragt sie deshalb selbst nach neuen Timer-Befehlen. Fehlt einer auch
    /// nach kurzer Wartezeit noch, wird die Spiegelung neu eingerichtet; das löst einen Import aus.
    func watchTimer(in context: ModelContext, lastCommand: Date?, active: Bool) async {
        while !Task.isCancelled {
            do {
                try await fetchCommandIDs()
                try removeKnown(in: context)
                if !missing.isEmpty {
                    try await Task.sleep(for: .seconds(2))
                    try removeKnown(in: context)
                    if !missing.isEmpty, retry == nil, .now >= nextReconnect {
                        log.notice("\(self.missing.count) Timer-Befehle fehlen, CloudKit wird neu eingerichtet")
                        nextReconnect = .now + delay
                        await reconnect()
                    }
                }
            } catch let error as CKError where error.code == .changeTokenExpired {
                changeToken = nil
            } catch {
                // Offline oder nicht angemeldet: beim nächsten Durchlauf erneut.
            }
            try? await Task.sleep(for: Self.pollInterval(lastCommand: lastCommand, active: active))
        }
    }

    /// Dicht nachfragen nur, solange der Timer gerade bedient wird; sonst Strom sparen.
    static func pollInterval(lastCommand: Date?, active: Bool) -> Duration {
        guard active else { return .seconds(60) }
        guard let lastCommand, Date.now.timeIntervalSince(lastCommand) < 300 else { return .seconds(30) }
        return .seconds(5)
    }

    private func fetchCommandIDs() async throws {
        let database = CKContainer(identifier: "iCloud.com.lightcatcher77.tagwerk").privateCloudDatabase
        let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone")
        var more = true
        while more {
            let changes = try await database.recordZoneChanges(inZoneWith: zone, since: changeToken,
                                                               desiredKeys: ["CD_tieBreaker"])
            for case .success(let change) in changes.modificationResultsByID.values
            where change.record.recordType == "CD_TimerCommand" {
                if let id = change.record["CD_tieBreaker"] as? String { missing.insert(id) }
            }
            changeToken = changes.changeToken
            more = changes.moreComing
        }
    }

    private func removeKnown(in context: ModelContext) throws {
        guard !missing.isEmpty else { return }
        missing.subtract(try context.fetch(FetchDescriptor<TimerCommand>()).map(\.tieBreaker))
    }
}
