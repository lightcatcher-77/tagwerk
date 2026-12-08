#if os(macOS)
import SwiftUI

/// Mac nutzt dieselbe Schreibfläche wie iPhone und iPad.
struct TaskDetailSheet: View {
    let task: TaskItem

    var body: some View {
        TaskEditSheet(task: task)
    }
}
#endif
