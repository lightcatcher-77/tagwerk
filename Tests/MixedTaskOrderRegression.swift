import Foundation

@main struct Regression {
    static func main() {
        let values = ["reminder-r", "task-b", "task-a", "task-c"]
        let result = MixedTaskOrder.arrange(values, savedIDs: ["task-a", "reminder-r", "task-b"], id: { $0 }, isTask: { $0.hasPrefix("task-") })
        precondition(result == ["task-b", "reminder-r", "task-a", "task-c"])
        let remoteOrder = ["reminder-r", "task-c", "task-a", "task-b"]
        let synced = MixedTaskOrder.arrange(remoteOrder, savedIDs: ["task-a", "reminder-r", "task-b"], id: { $0 }, isTask: { $0.hasPrefix("task-") })
        precondition(synced.filter { $0.hasPrefix("task-") } == ["task-c", "task-a", "task-b"])
        print("Synchronisierte Aufgabenreihenfolge: OK")
    }
}
