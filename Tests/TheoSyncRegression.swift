import Foundation
import SwiftData
@testable import Tagwerk

@main
struct TheoSyncRegression {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                           Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self,
                                           configurations: config)
        let context = container.mainContext
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        let id = "11111111-1111-4111-8111-111111111111"
        let command = TheoSync.RemoteCommand(id: id, payload: #"{"titel":"Testaufgabe","tag":"2026-12-20","minuten":30}"#)
        let first = try TheoSync.shared.apply([command], context: context, formatter: formatter)
        let retry = try TheoSync.shared.apply([command], context: context, formatter: formatter)
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
        assert(first == [id] && retry == [id] && tasks.count == 1)
        assert(tasks[0].title == "Testaufgabe" && tasks[0].estimatedMinutes == 30)
        assert(tasks[0].day.map { formatter.string(from: $0) } == "2026-12-20")
        let invalid = TheoSync.RemoteCommand(id: UUID().uuidString, payload: #"{"titel":"Test","tag":"2026-02-31","minuten":10}"#)
        do { _ = try TheoSync.shared.apply([invalid], context: context, formatter: formatter); fatalError("Ungültiger Tag akzeptiert") }
        catch { }
        let finalTasks = try context.fetch(FetchDescriptor<TaskItem>())
        assert(finalTasks.count == 1)
        let quest = Quest(name: "Testquest", color: .mint)
        quest.theoID = UUID()
        context.insert(quest)
        try context.save()
        let taskID = tasks[0].uid.uuidString
        let questID = quest.theoID!.uuidString
        let boxID = UUID().uuidString
        let questBoxID = UUID().uuidString
        let entryID = UUID().uuidString
        let taskBox = TheoSync.RemoteCommand(id: boxID, payload: "{\"typ\":\"aufgabe_timebox\",\"zielID\":\"\(taskID)\",\"start\":\"2030-01-02T10:00:00+01:00\",\"ende\":\"2030-01-02T11:00:00+01:00\"}")
        let questBox = TheoSync.RemoteCommand(id: questBoxID, payload: "{\"typ\":\"quest_timebox\",\"zielID\":\"\(questID)\",\"start\":\"2030-01-03T10:00:00Z\",\"ende\":\"2030-01-03T11:00:00Z\"}")
        let entry = TheoSync.RemoteCommand(id: entryID, payload: "{\"typ\":\"zeit_nachtragen\",\"zielID\":\"\(taskID)\",\"start\":\"2020-01-02T10:00:00Z\",\"ende\":\"2020-01-02T11:00:00Z\"}")
        _ = try TheoSync.shared.apply([taskBox, questBox, entry], context: context, formatter: formatter)
        _ = try TheoSync.shared.apply([taskBox, questBox, entry], context: context, formatter: formatter)
        let boxes = try context.fetch(FetchDescriptor<Timebox>())
        let entries = try context.fetch(FetchDescriptor<TimeEntry>())
        assert(boxes.count == 2 && entries.count == 1)
        assert(boxes.contains { $0.task?.uid == tasks[0].uid })
        assert(boxes.contains { $0.task == nil && $0.quest?.theoID == quest.theoID })
        assert(entries[0].task?.uid == tasks[0].uid && !entries[0].isPomodoro)
        assert(tasks[0].day.map { formatter.string(from: $0) } == "2030-01-02")
        let overlap = TheoSync.RemoteCommand(id: UUID().uuidString, payload: entry.payload)
        do { _ = try TheoSync.shared.apply([overlap], context: context, formatter: formatter); fatalError("Überlappung akzeptiert") } catch { }
        let missing = TheoSync.RemoteCommand(id: UUID().uuidString, payload: "{\"typ\":\"quest_timebox\",\"zielID\":\"\(UUID().uuidString)\",\"start\":\"2030-01-03T10:00:00Z\",\"ende\":\"2030-01-03T11:00:00Z\"}")
        do { _ = try TheoSync.shared.apply([missing], context: context, formatter: formatter); fatalError("Fehlende Quest akzeptiert") } catch { }
        let futureEntry = TheoSync.RemoteCommand(id: UUID().uuidString, payload: "{\"typ\":\"zeit_nachtragen\",\"zielID\":\"\(taskID)\",\"start\":\"2999-01-02T10:00:00Z\",\"ende\":\"2999-01-02T11:00:00Z\"}")
        do { _ = try TheoSync.shared.apply([futureEntry], context: context, formatter: formatter); fatalError("Zukünftige Aufzeichnung akzeptiert") } catch { }
        let invalidRange = TheoSync.RemoteCommand(id: UUID().uuidString, payload: "{\"typ\":\"aufgabe_timebox\",\"zielID\":\"\(taskID)\",\"start\":\"2030-01-02T11:00:00Z\",\"ende\":\"2030-01-02T10:00:00Z\"}")
        do { _ = try TheoSync.shared.apply([invalidRange], context: context, formatter: formatter); fatalError("Ungültiger Zeitraum akzeptiert") } catch { }
        let editedBox = boxes[0]
        editedBox.theoID = UUID()
        let iso = ISO8601DateFormatter()
        let oldStart = iso.string(from: editedBox.start), oldEnd = iso.string(from: editedBox.end)
        let changedStart = iso.string(from: editedBox.start.addingTimeInterval(3600))
        let changedEnd = iso.string(from: editedBox.end.addingTimeInterval(3600))
        let editPayload = "{\"typ\":\"zeitblock_aendern\",\"zielID\":\"\(editedBox.theoID!.uuidString)\",\"bisherStart\":\"\(oldStart)\",\"bisherEnde\":\"\(oldEnd)\",\"start\":\"\(changedStart)\",\"ende\":\"\(changedEnd)\"}"
        let edit = TheoSync.RemoteCommand(id: UUID().uuidString, payload: editPayload)
        _ = try TheoSync.shared.apply([edit, edit], context: context, formatter: formatter)
        assert(iso.string(from: editedBox.start) == changedStart && iso.string(from: editedBox.end) == changedEnd)
        let staleEdit = TheoSync.RemoteCommand(id: UUID().uuidString, payload: editPayload)
        do { _ = try TheoSync.shared.apply([staleEdit], context: context, formatter: formatter); fatalError("Veraltete Zeitänderung akzeptiert") } catch { }
        tasks[0].notes = "Fett kursiv"
        tasks[0].notesFormat = try JSONEncoder().encode([
            TheoSync.NoteRun(text: "Fett ", bold: true), TheoSync.NoteRun(text: "kursiv", italic: true)
        ])
        let revision = TheoSync.noteRevision(tasks[0].notes, format: tasks[0].notesFormat)
        func noteCommand(_ fields: [String: Any], id: UUID = UUID()) throws -> TheoSync.RemoteCommand {
            let data = try JSONSerialization.data(withJSONObject: fields)
            return TheoSync.RemoteCommand(id: id.uuidString, payload: String(decoding: data, as: UTF8.self))
        }
        let append = try noteCommand(["typ": "notiz_ergaenzen", "zielID": taskID, "revision": revision,
                                      "text": "Vorbereitung", "checkboxen": ["Punkt eins", "Punkt zwei"]])
        _ = try TheoSync.shared.apply([append], context: context, formatter: formatter)
        _ = try TheoSync.shared.apply([append], context: context, formatter: formatter)
        assert(tasks[0].notes == "Fett kursiv\nVorbereitung\n☐ Punkt eins\n☐ Punkt zwei")
        var noteRuns = try JSONDecoder().decode([TheoSync.NoteRun].self, from: tasks[0].notesFormat!)
        assert(noteRuns[0].bold && noteRuns[1].italic && noteRuns.map(\.text).joined() == tasks[0].notes)
        let currentRevision = TheoSync.noteRevision(tasks[0].notes, format: tasks[0].notesFormat)
        let replace = try noteCommand(["typ": "notiz_ersetzen", "zielID": taskID, "revision": currentRevision,
                                       "suchen": "tt kur", "ersetzen": "TEXТ"])
        _ = try TheoSync.shared.apply([replace], context: context, formatter: formatter)
        noteRuns = try JSONDecoder().decode([TheoSync.NoteRun].self, from: tasks[0].notesFormat!)
        assert(noteRuns.map(\.text).joined() == tasks[0].notes && noteRuns.first!.bold && noteRuns.contains { $0.italic })
        let stale = try noteCommand(["typ": "notiz_ergaenzen", "zielID": taskID, "revision": revision, "text": "Veraltet"])
        do { _ = try TheoSync.shared.apply([stale], context: context, formatter: formatter); fatalError("Veraltete Notiz akzeptiert") } catch { }
        let duplicateRevision = TheoSync.noteRevision(tasks[0].notes, format: tasks[0].notesFormat)
        let duplicate = try noteCommand(["typ": "notiz_ersetzen", "zielID": taskID, "revision": duplicateRevision,
                                         "suchen": "Punkt", "ersetzen": "Teil"])
        do { _ = try TheoSync.shared.apply([duplicate], context: context, formatter: formatter); fatalError("Mehrdeutige Änderung akzeptiert") } catch { }
        assert(!tasks[0].notes.contains("Veraltet") && tasks[0].notes.contains("☐ Punkt zwei"))
        tasks[0].notes = "aaa"
        tasks[0].notesFormat = nil
        let overlappingRevision = TheoSync.noteRevision(tasks[0].notes, format: nil)
        let overlappingMatch = try noteCommand(["typ": "notiz_ersetzen", "zielID": taskID, "revision": overlappingRevision,
                                                "suchen": "aa", "ersetzen": "b"])
        do { _ = try TheoSync.shared.apply([overlappingMatch], context: context, formatter: formatter); fatalError("Überlappende Suchtreffer akzeptiert") } catch { }
        print("Theo-Abgleich: Zeitplanung, Notizen, Formatierung, Konflikte und Wiederholungen bestanden.")
    }
}
