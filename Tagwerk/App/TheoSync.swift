import Foundation
import Security
import CryptoKit
import Observation
import SwiftData

/// Abgleich nur auf dem Gerät, auf dem die Verbindung eingerichtet wurde.
@MainActor @Observable
final class TheoSync {
    static let shared = TheoSync()
    var lastSuccess: Date?
    var hasError = false
    private var openNoteEditors: [UUID: Int] = [:]
    func beginNoteEditing(_ id: UUID) { openNoteEditors[id, default: 0] += 1 }
    func endNoteEditing(_ id: UUID) {
        let count = openNoteEditors[id, default: 0] - 1
        if count <= 0 { openNoteEditors.removeValue(forKey: id) } else { openNoteEditors[id] = count }
    }
    static let urlKey = "theoBridgeURL"
    private static let keychainAccount = "tagwerk-theo-device-key"

    static func secret() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: keychainAccount,
                                    kSecReturnData as String: true]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func setSecret(_ value: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: keychainAccount]
        if value.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    struct RemoteCommand: Decodable { let id: String; let payload: String }
    #if DEBUG
    /// Einmaliger Import einer lokal per Xcode-Geräteverbindung übertragenen Kopplung.
    static func importDebugPairing() {
        let file = URL.documentsDirectory.appending(path: ".theo-pairing")
        guard let data = try? Data(contentsOf: file),
              let pairing = try? JSONDecoder().decode(DebugPairing.self, from: data),
              let url = URL(string: pairing.url), url.scheme == "https", url.host != nil,
              !pairing.secret.isEmpty, setSecret(pairing.secret) else { return }
        UserDefaults.standard.set(pairing.url, forKey: urlKey)
        try? FileManager.default.removeItem(at: file)
    }
    private struct DebugPairing: Decodable { let url: String; let secret: String }
    #endif

    private struct CreateTask: Decodable { let titel: String; let tag: String?; let minuten: Int }
    private struct NoteCommand: Decodable {
        let typ: String; let zielID: UUID; let revision: String
        let text: String?; let checkboxen: [String]?; let suchen: String?; let ersetzen: String?
    }
    private struct TimedCommand: Decodable { let typ: String; let zielID: UUID; let start: String; let ende: String; let bisherStart: String?; let bisherEnde: String? }
    private struct Snapshot: Encodable {
        struct Item: Encodable { let id: String; let titel: String; let tag: String?; let minuten: Int; let quest: String?; let erledigt: Bool; let notizen: String; let notizRevision: String }
        struct QuestItem: Encodable { let id: String; let name: String; let abgeschlossen: Bool }
        struct Block: Encodable { let id: String; let start: String; let ende: String; let aufgabeID: String?; let questID: String? }
        let aufgaben: [Item]
        let quests: [QuestItem]
        let zeitbloecke: [Block]
        let zeiteintraege: [Block]
    }
    struct Failure: Encodable { let id: String; let grund: String }
    private struct Ack: Encodable { let ids: [String]; let fehlgeschlagen: [Failure] }
    private enum SyncError: Error { case invalidURL, invalidResponse, invalidCommand, targetMissing, noteConflict, noteFormat }

    func sync(context: ModelContext) async throws {
        guard let secret = Self.secret(), !secret.isEmpty,
              let rawURL = UserDefaults.standard.string(forKey: Self.urlKey), !rawURL.isEmpty else { return }
        guard let base = URL(string: rawURL), base.scheme == "https", base.host != nil else { throw SyncError.invalidURL }
        let (data, _) = try await request(base, path: "device/commands", method: "GET", secret: secret)
        let commands = try JSONDecoder().decode([RemoteCommand].self, from: data)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        var applied: [String] = []
        var failed: [Failure] = []
        for command in commands {
            if let bytes = command.payload.data(using: .utf8),
               let note = try? JSONDecoder().decode(NoteCommand.self, from: bytes),
               (note.typ == "notiz_ergaenzen" || note.typ == "notiz_ersetzen"),
               openNoteEditors[note.zielID] != nil { continue }
            do { applied += try apply([command], context: context, formatter: formatter) }
            catch SyncError.targetMissing { failed.append(Failure(id: command.id, grund: "Aufgabe oder Vision wurde nicht gefunden oder ist nicht mehr offen.")) }
            catch SyncError.invalidCommand { failed.append(Failure(id: command.id, grund: "Ungültiger Auftrag, Zeitraum oder überlappende Aufzeichnung.")) }
            catch SyncError.noteConflict { failed.append(Failure(id: command.id, grund: "Notiz oder Zeitraum wurde zwischenzeitlich geändert oder Suchtext ist nicht eindeutig. Bitte aktuellen Stand abrufen.")) }
            catch SyncError.noteFormat { failed.append(Failure(id: command.id, grund: "Notizformatierung konnte nicht sicher erhalten werden.")) }
            catch is DecodingError { failed.append(Failure(id: command.id, grund: "Ungültiges Auftragsformat.")) }
        }
        // Erst nach dauerhaftem Speichern bestätigen: bei Verbindungsfehlern ist die Wiederholung idempotent.
        if !applied.isEmpty || !failed.isEmpty {
            _ = try await request(base, path: "device/ack", method: "POST", secret: secret, body: JSONEncoder().encode(Ack(ids: applied, fehlgeschlagen: failed)))
        }
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
        let quests = try context.fetch(FetchDescriptor<Quest>())
        for quest in quests where quest.theoID == nil { quest.theoID = UUID() }
        try context.save()
        let iso = ISO8601DateFormatter()
        let boxes = try context.fetch(FetchDescriptor<Timebox>())
        let entries = try context.fetch(FetchDescriptor<TimeEntry>()).filter { !$0.isTimerPending }
        for box in boxes where box.theoID == nil { box.theoID = UUID() }
        for entry in entries where entry.theoID == nil { entry.theoID = UUID() }
        try context.save()
        let snapshot = Snapshot(aufgaben: tasks.map {
            Snapshot.Item(id: $0.uid.uuidString, titel: $0.title, tag: $0.day.map { formatter.string(from: $0) },
                          minuten: $0.estimatedMinutes, quest: $0.quest?.name, erledigt: $0.isDone,
                          notizen: $0.notes, notizRevision: Self.noteRevision($0.notes, format: $0.notesFormat))
        }, quests: quests.compactMap { quest in
            quest.theoID.map { Snapshot.QuestItem(id: $0.uuidString, name: quest.name, abgeschlossen: !quest.isActive) }
        }, zeitbloecke: boxes.map { box in
            Snapshot.Block(id: box.theoID!.uuidString, start: iso.string(from: box.start), ende: iso.string(from: box.end),
                           aufgabeID: box.task?.uid.uuidString, questID: box.quest?.theoID?.uuidString)
        }, zeiteintraege: entries.map { entry in
            Snapshot.Block(id: entry.theoID!.uuidString, start: iso.string(from: entry.start), ende: iso.string(from: entry.end),
                           aufgabeID: entry.task?.uid.uuidString, questID: entry.task?.quest?.theoID?.uuidString)
        })
        _ = try await request(base, path: "device/snapshot", method: "PUT", secret: secret, body: JSONEncoder().encode(snapshot))
    }

    func apply(_ commands: [RemoteCommand], context: ModelContext, formatter: DateFormatter) throws -> [String] {
        var applied: [String] = []
        for command in commands {
            guard let uid = UUID(uuidString: command.id), let bytes = command.payload.data(using: .utf8) else { throw SyncError.invalidCommand }
            let type = try JSONDecoder().decode(CommandType.self, from: bytes).typ
            if type == "notiz_ergaenzen" || type == "notiz_ersetzen" {
                let note = try JSONDecoder().decode(NoteCommand.self, from: bytes)
                try applyNote(note, commandID: uid, context: context)
                applied.append(command.id)
                continue
            }
            if type != nil {
                let timed = try JSONDecoder().decode(TimedCommand.self, from: bytes)
                try applyTimed(timed, commandID: uid, context: context)
                applied.append(command.id)
                continue
            }
            let input = try JSONDecoder().decode(CreateTask.self, from: bytes)
            guard !input.titel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  (0...1440).contains(input.minuten) else { throw SyncError.invalidCommand }
            let day: Date?
            if let value = input.tag {
                guard let date = formatter.date(from: value), formatter.string(from: date) == value else { throw SyncError.invalidCommand }
                day = date
            } else { day = nil }
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == uid })
            if try context.fetch(descriptor).isEmpty {
                let task = TaskItem(title: input.titel, day: day, estimatedMinutes: input.minuten)
                task.uid = uid
                context.insert(task)
                try context.save()
            }
            applied.append(command.id)
        }
        return applied
    }

    private struct CommandType: Decodable { let typ: String? }

    private func applyTimed(_ input: TimedCommand, commandID: UUID, context: ModelContext) throws {
        let iso = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let start = iso.date(from: input.start) ?? fractional.date(from: input.start),
              let end = iso.date(from: input.ende) ?? fractional.date(from: input.ende), end > start else { throw SyncError.invalidCommand }
        switch input.typ {
        case "zeitblock_aendern", "zeiteintrag_aendern":
            guard let oldStartString = input.bisherStart, let oldEndString = input.bisherEnde,
                  let oldStart = iso.date(from: oldStartString) ?? fractional.date(from: oldStartString),
                  let oldEnd = iso.date(from: oldEndString) ?? fractional.date(from: oldEndString) else { throw SyncError.invalidCommand }
            let target = input.zielID
            if input.typ == "zeitblock_aendern" {
                guard let box = try context.fetch(FetchDescriptor<Timebox>(predicate: #Predicate { $0.theoID == target })).first else { throw SyncError.targetMissing }
                var edits = try box.theoEditCommands.map { try JSONDecoder().decode([UUID].self, from: $0) } ?? []
                if edits.contains(commandID) { return }
                guard abs(box.start.timeIntervalSince(oldStart)) < 1, abs(box.end.timeIntervalSince(oldEnd)) < 1 else { throw SyncError.noteConflict }
                box.start = start; box.end = end
                edits.append(commandID); box.theoEditCommands = try JSONEncoder().encode(edits)
            } else {
                guard let entry = try context.fetch(FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.theoID == target })).first, !entry.isTimerPending else { throw SyncError.targetMissing }
                var edits = try entry.theoEditCommands.map { try JSONDecoder().decode([UUID].self, from: $0) } ?? []
                if edits.contains(commandID) { return }
                guard abs(entry.start.timeIntervalSince(oldStart)) < 1, abs(entry.end.timeIntervalSince(oldEnd)) < 1 else { throw SyncError.noteConflict }
                guard end <= .now, !(entry.task?.entries ?? []).contains(where: { $0 !== entry && !$0.isTimerPending && $0.start < end && $0.end > start }) else { throw SyncError.invalidCommand }
                entry.start = start; entry.end = end
                edits.append(commandID); entry.theoEditCommands = try JSONEncoder().encode(edits)
            }
        case "aufgabe_timebox", "quest_timebox":
            let descriptor = FetchDescriptor<Timebox>(predicate: #Predicate { $0.theoCommandID == commandID })
            if try !context.fetch(descriptor).isEmpty { return }
            let box: Timebox
            if input.typ == "aufgabe_timebox" {
                let target = input.zielID
                let tasks = try context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == target }))
                guard let task = tasks.first, !task.isDone else { throw SyncError.targetMissing }
                box = Timebox(start: start, end: end, quest: task.quest, task: task)
                task.day = Day.label(for: start)
            } else {
                let target = input.zielID
                let quests = try context.fetch(FetchDescriptor<Quest>(predicate: #Predicate { $0.theoID == target }))
                guard let quest = quests.first, quest.isActive else { throw SyncError.targetMissing }
                box = Timebox(start: start, end: end, quest: quest)
            }
            box.theoCommandID = commandID
            context.insert(box)
        case "zeit_nachtragen":
            let descriptor = FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.theoCommandID == commandID })
            if try !context.fetch(descriptor).isEmpty { return }
            guard end <= .now else { throw SyncError.invalidCommand }
            let target = input.zielID
            let tasks = try context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == target }))
            guard let task = tasks.first else { throw SyncError.targetMissing }
            guard !(task.entries ?? []).contains(where: { !$0.isTimerPending && $0.start < end && $0.end > start }) else { throw SyncError.invalidCommand }
            let entry = TimeEntry(start: start, end: end, isPomodoro: false)
            entry.theoCommandID = commandID
            entry.task = task
            context.insert(entry)
        default: throw SyncError.invalidCommand
        }
        try context.save()
    }

    struct NoteRun: Codable {
        var text: String
        var bold = false, italic = false, heading = false, underline = false
    }

    static func noteRevision(_ text: String, format: Data?) -> String {
        var data = Data(text.utf8)
        data.append(0)
        if let format { data.append(format) }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func applyNote(_ input: NoteCommand, commandID: UUID, context: ModelContext) throws {
        let target = input.zielID
        let tasks = try context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { $0.uid == target }))
        guard let task = tasks.first else { throw SyncError.targetMissing }
        let prior: [UUID]
        if let data = task.theoNoteCommands {
            guard let decoded = try? JSONDecoder().decode([UUID].self, from: data) else { throw SyncError.noteFormat }
            prior = decoded
        } else { prior = [] }
        if prior.contains(commandID) { return }
        guard Self.noteRevision(task.notes, format: task.notesFormat) == input.revision else { throw SyncError.noteConflict }
        var runs: [NoteRun]
        if let data = task.notesFormat {
            guard let decoded = try? JSONDecoder().decode([NoteRun].self, from: data),
                  decoded.map(\.text).joined() == task.notes else { throw SyncError.noteFormat }
            runs = decoded
        } else { runs = [NoteRun(text: task.notes)] }
        if input.typ == "notiz_ergaenzen" {
            let paragraphs = ([input.text].compactMap { $0 }.filter { !$0.isEmpty }) +
                (input.checkboxen ?? []).map { "☐ " + $0 }
            guard !paragraphs.isEmpty, (input.checkboxen ?? []).allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.contains("\n") }) else { throw SyncError.invalidCommand }
            let addition = paragraphs.joined(separator: "\n")
            let separator = task.notes.isEmpty || task.notes.hasSuffix("\n") ? "" : "\n"
            runs.append(NoteRun(text: separator + addition))
        } else {
            guard let search = input.suchen, !search.isEmpty, let replacement = input.ersetzen else { throw SyncError.invalidCommand }
            let source = task.notes as NSString
            let range = source.range(of: search)
            guard range.location != NSNotFound,
                  Range(range, in: task.notes) != nil,
                  source.range(of: search, options: .backwards).location == range.location else { throw SyncError.noteConflict }
            var result: [NoteRun] = []
            var offset = 0
            var inserted = false
            for run in runs {
                let value = run.text as NSString
                let end = offset + value.length
                if end <= range.location || offset >= range.upperBound {
                    result.append(run)
                } else {
                    let before = max(0, range.location - offset)
                    let after = max(0, end - range.upperBound)
                    if before > 0 { var part = run; part.text = value.substring(to: before); result.append(part) }
                    if !inserted { var part = run; part.text = replacement; result.append(part); inserted = true }
                    if after > 0 { var part = run; part.text = value.substring(from: value.length - after); result.append(part) }
                }
                offset = end
            }
            runs = result
        }
        task.notes = runs.map(\.text).joined()
        task.notesFormat = runs.allSatisfy { !$0.bold && !$0.italic && !$0.heading && !$0.underline } ? nil : try JSONEncoder().encode(runs)
        task.theoNoteCommands = try JSONEncoder().encode(prior + [commandID])
        try context.save()
    }

    private func request(_ base: URL, path: String, method: String, secret: String, body: Data? = nil) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let result = try await URLSession.shared.data(for: request)
        guard let response = result.1 as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw SyncError.invalidResponse }
        return result
    }
}
