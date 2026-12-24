import CloudKit
import SwiftData
import SwiftUI
@testable import Tagwerk

@Model private final class Sample {
    var title = ""
    init() {}
}

private struct Probe: View {
    @Query var items: [Sample]
    @MainActor static var titles: [String] = []
    var body: some View {
        let _ = Self.titles = items.map(\.title).sorted()
        Text("Test")
    }
}

@main struct CloudSyncRegression {
    @MainActor static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = ModelConfiguration("Test", url: directory.appending(path: "Test.store"), cloudKitDatabase: .none)
        let local = try ModelContainer(for: Sample.self, configurations: config)
        let context = local.mainContext
        let first = Sample()
        first.title = "Mac"
        context.insert(first)
        try context.save()
        _ = NSApplication.shared
        let view = NSHostingView(rootView: Probe().modelContainer(local))
        view.layoutSubtreeIfNeeded()
        var starts = 0
        weak var mirror: ModelContainer?
        let sync = CloudSync(delay: .milliseconds(50)) {
            precondition(mirror == nil)
            starts += 1
            let container = try ModelContainer(for: Sample.self, configurations: config)
            mirror = container
            return container
        }
        sync.finished(.import, error: CKError(.networkUnavailable))
        try await Task.sleep(for: .milliseconds(150))
        precondition(starts == 1)
        sync.finished(.import, error: CKError(.internalError))
        sync.finished(.import, error: nil)
        try await Task.sleep(for: .milliseconds(150))
        precondition(starts == 1)
        let failure = NSError(domain: NSCocoaErrorDomain, code: 134400,
                              userInfo: [NSUnderlyingErrorKey: CKError(.internalError)])
        sync.finished(.import, error: failure)
        sync.finished(.import, error: failure)
        sync.finished(.export, error: nil)
        try await Task.sleep(for: .milliseconds(300))
        precondition(starts == 2 && local.mainContext === context)
        let remote = mirror!.mainContext
        let saved = try remote.fetch(FetchDescriptor<Sample>())
        precondition(saved.count == 1 && saved[0].title == "Mac")
        saved[0].title = "Bearbeitet"
        let second = Sample()
        second.title = "iPhone"
        remote.insert(second)
        try remote.save()
        try await Task.sleep(for: .seconds(1))
        view.layoutSubtreeIfNeeded()
        precondition(Probe.titles == ["Bearbeitet", "iPhone"] && first.title == "Bearbeitet")
        precondition(CloudSync.pollInterval(lastCommand: .now, active: true) == .seconds(5))
        precondition(CloudSync.pollInterval(lastCommand: .now - 299, active: true) == .seconds(5))
        precondition(CloudSync.pollInterval(lastCommand: .now - 301, active: true) == .seconds(30))
        precondition(CloudSync.pollInterval(lastCommand: nil, active: true) == .seconds(30))
        precondition(CloudSync.pollInterval(lastCommand: .now, active: false) == .seconds(60))
        testGap()
        try testRemove(in: directory)
        print("CloudSyncRegression OK")
    }

    @MainActor static func testGap() {
        func record(_ tag: String?, upload: Bool = false) -> MirrorRecord {
            MirrorRecord(entity: "TaskItem", primaryKey: 1, changeTag: tag, needsUpload: upload)
        }
        let before = ["gleich": record("1"), "gelöscht": record("1"), "neu": record(nil), "alt": record("1"),
                      "offline": record(nil), "offline geändert": record("1", upload: true)]
        // „neu“ und „spät“ wurden erst nach der Nachfrage hochgeladen und dürfen nicht als gelöscht gelten.
        var local = before
        local["neu"] = record("1")
        local["spät"] = record("1")
        local["bearbeitet"] = record("1", upload: true)
        let gap = CloudSync.gap(before: before, local: local, cloud: [
            "gleich": "1", "alt": "2", "bearbeitet": "2", "fehlt": "1"])
        precondition(Set(gap.deleted.keys) == ["gelöscht"])
        precondition(gap.outdated == ["alt", "fehlt"])
        precondition(CloudSync.gap(before: ["a": record("1")], local: ["a": record("1")], cloud: ["a": ""]).isEmpty)
    }

    /// Entfernt genau die Aufgabe mit der gemeldeten Zeilennummer samt ihren Zeiteinträgen.
    @MainActor static func testRemove(in directory: URL) throws {
        let config = ModelConfiguration("Remove", url: directory.appending(path: "Remove.store"), cloudKitDatabase: .none)
        let container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self, Timebox.self,
                                           Habit.self, WeekReflection.self, TimerCommand.self, configurations: config)
        let context = container.mainContext
        let keep = TaskItem(title: "Bleibt", day: .now), old = TaskItem(title: "Weg", day: .now)
        context.insert(keep)
        context.insert(old)
        let entry = TimeEntry(start: .now, end: .now)
        context.insert(entry)
        entry.task = old
        try context.save()
        let key = try MirrorRecord.primaryKey(of: old.persistentModelID)
        try CloudSync.remove([MirrorRecord(entity: "TaskItem", primaryKey: key!, changeTag: "1", needsUpload: false)],
                             in: context)
        let titles = try context.fetch(FetchDescriptor<TaskItem>()).map(\.title)
        let entries = try context.fetchCount(FetchDescriptor<TimeEntry>())
        precondition(titles == ["Bleibt"])
        precondition(entries == 0)
    }
}
