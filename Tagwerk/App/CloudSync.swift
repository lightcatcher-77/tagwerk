import CloudKit
import Combine
import CoreData
import SwiftData
import OSLog
import SQLite3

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
    /// Bestand in iCloud laut eigener Nachfrage: Datensatzname → Änderungsmarke.
    private var changeToken: CKServerChangeToken?
    private var cloud: [String: String] = [:]
    /// Beim letzten Neueinrichten lokal noch vorhanden, in iCloud aber schon gelöscht.
    private var suspects: Set<String> = []
    private var nextRepair = ContinuousClock.now
    private var repairDelay: Duration
    private let log = Logger(subsystem: "com.lightcatcher77.tagwerk", category: "CloudSync")

    init(delay: Duration = .seconds(30), makeContainer: @escaping () throws -> ModelContainer) {
        self.makeContainer = makeContainer
        self.delay = delay
        nextDelay = delay
        repairDelay = delay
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
    /// Nach einer Änderung am Datenmodell lädt es außerdem alles neu und erfährt dabei nicht, was inzwischen
    /// gelöscht wurde. Solange die App offen ist, vergleicht sie deshalb selbst den Bestand mit iCloud.
    func watch(in context: ModelContext, lastCommand: Date?, active: Bool) async {
        while !Task.isCancelled {
            do {
                try await reconcile(in: context)
            } catch let error as CKError where error.code == .changeTokenExpired {
                changeToken = nil
                cloud = [:]
            } catch let error as CocoaError {
                // Verwaltungstabelle nicht lesbar, etwa nach einer Änderung durch Apple: Der Vergleich fällt aus.
                log.error("Bestandsvergleich ausgefallen: \(error.code.rawValue)")
            } catch {
                // Offline oder nicht angemeldet: beim nächsten Durchlauf erneut.
                log.info("Bestandsvergleich nicht möglich: \((error as NSError).domain) \((error as NSError).code)")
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

    /// Fehlt lokal etwas, wird die Spiegelung neu eingerichtet; das löst einen Import aus.
    /// Bleibt danach ein in iCloud gelöschter Datensatz übrig, entfernt ihn die App selbst.
    private func reconcile(in context: ModelContext) async throws {
        guard let store = context.container.configurations.first?.url else { return }
        // Vor der Nachfrage lesen: Was erst danach hochgeladen wird, gilt nicht als gelöscht.
        let before = try MirrorRecord.all(in: store)
        try await fetchChanges()
        var gap = Self.gap(before: before, local: try MirrorRecord.all(in: store), cloud: cloud)
        if !gap.isEmpty {
            // Dem laufenden Import oder Export Zeit geben.
            try await Task.sleep(for: .seconds(5))
            try await fetchChanges()
            gap = Self.gap(before: before, local: try MirrorRecord.all(in: store), cloud: cloud)
        }
        guard !gap.isEmpty else {
            suspects = []
            repairDelay = delay
            return
        }
        guard retry == nil, .now >= nextRepair else { return }
        let leftover = gap.deleted.filter { suspects.contains($0.key) }
        // Fehlt mehr als die Hälfte, ist eher der iCloud-Bestand unvollständig als so viel gelöscht.
        if !leftover.isEmpty, leftover.count * 2 <= before.count {
            log.notice("\(leftover.count) in iCloud gelöschte Datensätze werden lokal entfernt")
            try Self.remove(Array(leftover.values), in: context)
            if gap.outdated.isEmpty, leftover.count == gap.deleted.count { return }
        }
        log.notice("\(gap.outdated.count) Änderungen und \(gap.deleted.count) Löschungen fehlen, CloudKit wird neu eingerichtet")
        suspects = Set(gap.deleted.keys)
        nextRepair = .now + repairDelay
        repairDelay = min(repairDelay * 2, .seconds(900))
        await reconnect()
    }

    struct Gap {
        /// Lokal vorhanden, in iCloud gelöscht.
        var deleted: [String: MirrorRecord]
        /// In iCloud neu oder geändert, lokal noch nicht angekommen.
        var outdated: Set<String>
        var isEmpty: Bool { deleted.isEmpty && outdated.isEmpty }
    }

    static func gap(before: [String: MirrorRecord], local: [String: MirrorRecord], cloud: [String: String]) -> Gap {
        // Ohne Änderungsmarke wurde der Datensatz noch nie hochgeladen; auch was noch hochgeladen wird, bleibt.
        let deleted = local.filter { name, record in
            cloud[name] == nil && record.changeTag != nil && !record.needsUpload && before[name]?.changeTag != nil
        }
        let outdated = cloud.filter { name, tag in
            guard let record = local[name] else { return true }
            return !tag.isEmpty && record.changeTag != tag && !record.needsUpload
        }
        return Gap(deleted: deleted, outdated: Set(outdated.keys))
    }

    static func remove(_ records: [MirrorRecord], in context: ModelContext) throws {
        let types: [any PersistentModel.Type] = [Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                                 Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self]
        for type in types {
            let keys = Set(records.filter { $0.entity == Schema.entityName(for: type) }.map(\.primaryKey))
            if !keys.isEmpty { try remove(type, keys: keys, in: context) }
        }
        try context.save()
    }

    private static func remove<T: PersistentModel>(_ type: T.Type, keys: Set<Int64>, in context: ModelContext) throws {
        for item in try context.fetch(FetchDescriptor<T>()) {
            if let key = try MirrorRecord.primaryKey(of: item.persistentModelID), keys.contains(key) {
                context.delete(item)
            }
        }
    }

    private func fetchChanges() async throws {
        let database = CKContainer(identifier: "iCloud.com.lightcatcher77.tagwerk").privateCloudDatabase
        let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone")
        var more = true
        while more {
            let changes = try await database.recordZoneChanges(inZoneWith: zone, since: changeToken, desiredKeys: [])
            try Task.checkCancellation()
            for (id, result) in changes.modificationResultsByID {
                // Auch ein nicht lesbarer Datensatz ist vorhanden und darf nicht als gelöscht gelten.
                cloud[id.recordName] = (try? result.get().record.recordChangeTag) ?? ""
            }
            for deletion in changes.deletions { cloud[deletion.recordID.recordName] = nil }
            changeToken = changes.changeToken
            more = changes.moreComing
        }
    }
}

/// Was Core Data über einen gespiegelten Datensatz weiß. SwiftData bietet dafür keine Schnittstelle, daher wird
/// die Verwaltungstabelle der Spiegelung nur lesend abgefragt. Ändert Apple sie, entfällt nur der Bestandsvergleich.
struct MirrorRecord {
    var entity: String
    var primaryKey: Int64
    var changeTag: String?
    var needsUpload: Bool

    static func all(in store: URL) throws -> [String: MirrorRecord] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(store.path(percentEncoded: false), &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw CocoaError(.fileReadUnknown)
        }
        sqlite3_busy_timeout(db, 1000)
        var query: OpaquePointer?
        defer { sqlite3_finalize(query) }
        let sql = """
            SELECT m.ZCKRECORDNAME, p.Z_NAME, m.ZENTITYPK, m.ZNEEDSUPLOAD, a.ZBINARYDATA
            FROM ANSCKRECORDMETADATA m JOIN Z_PRIMARYKEY p ON p.Z_ENT = m.ZENTITYID
            LEFT JOIN ANSCKRECORDMETADATAENCODEDRECORDASSET a ON a.Z_PK = m.ZENCODEDRECORDASSET
            """
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK else { throw CocoaError(.fileReadCorruptFile) }
        var records: [String: MirrorRecord] = [:]
        var step = sqlite3_step(query)
        while step == SQLITE_ROW {
            if let name = sqlite3_column_text(query, 0), let entity = sqlite3_column_text(query, 1) {
                var tag: String?
                if let bytes = sqlite3_column_blob(query, 4) {
                    let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(query, 4)))
                    // Core Data legt den ganzen Datensatz komprimiert ab.
                    let archive = try (data as NSData).decompressed(using: .lzfse) as Data
                    tag = try NSKeyedUnarchiver.unarchivedObject(ofClass: CKRecord.self, from: archive)?.recordChangeTag
                }
                records[String(cString: name)] = MirrorRecord(
                    entity: String(cString: entity), primaryKey: sqlite3_column_int64(query, 2),
                    changeTag: tag, needsUpload: sqlite3_column_int(query, 3) != 0)
            }
            step = sqlite3_step(query)
        }
        guard step == SQLITE_DONE else { throw CocoaError(.fileReadUnknown) }
        return records
    }

    /// Zeilennummer aus der Core-Data-Adresse, z. B. x-coredata://…/TaskItem/p12.
    static func primaryKey(of id: PersistentIdentifier) throws -> Int64? {
        struct Encoded: Decodable {
            struct Implementation: Decodable { var uriRepresentation: URL }
            var implementation: Implementation
        }
        let url = try JSONDecoder().decode(Encoded.self, from: JSONEncoder().encode(id)).implementation.uriRepresentation
        return Int64(url.lastPathComponent.dropFirst())
    }
}
