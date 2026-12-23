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
        print("CloudSyncRegression OK")
    }
}
