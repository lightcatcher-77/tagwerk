import SwiftUI
import SwiftData

/// Aufgabenkarte als Listenzeile mit Gesten, Kontextmenü und Detail-Sheet (5.3, 5.14).
struct TaskRow: View {
    let task: TaskItem
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @Query(sort: \Quest.createdAt) private var quests: [Quest]
    @State private var editing = false

    var body: some View {
        TaskCard(task: task, isActive: timer.isRunning(task), onToggleDone: toggleDone)
            .onTapGesture { editing = true }
            .swipeActions(edge: .leading) {
                if !task.isDone {
                    Button("Timer starten", systemImage: Icon.play) { timer.start(task) }
                        .tint(.twAccent)
                }
            }
            .swipeActions(edge: .trailing) {
                Button(task.isDone ? "Nicht erledigt" : "Erledigt", systemImage: Icon.done, action: toggleDone)
                    .tint(.twSuccess)
                if !task.isDone {
                    Button("Auf morgen", systemImage: Icon.tomorrow, action: moveToTomorrow)
                }
            }
            .contextMenu { menu }
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: "Timer starten") { timer.start(task) }
            .accessibilityAction(named: task.isDone ? "Nicht erledigt" : "Erledigt") { toggleDone() }
            .accessibilityAction(named: "Auf morgen") { moveToTomorrow() }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                      bottom: TW.Space.rowGap, trailing: TW.Space.m))
            .sheet(isPresented: $editing) { TaskEditSheet(task: task) }
    }

    @ViewBuilder private var menu: some View {
        if !task.isDone {
            Button("Timer starten", systemImage: Icon.play) { timer.start(task) }
            Button("Auf morgen", systemImage: Icon.tomorrow, action: moveToTomorrow)
        }
        Menu {
            Button("Sonstiges") { task.quest = nil; task.deliverable = nil }
            ForEach(quests) { q in
                Button {
                    task.quest = q
                    task.deliverable = nil
                } label: {
                    Label { Text(q.name) } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(q.color.color)
                    }
                }
            }
        } label: {
            Label("Quest ändern", systemImage: Icon.changeQuest)
        }
        Divider()
        Button("Löschen", systemImage: Icon.delete, role: .destructive, action: delete)
    }

    private func toggleDone() {
        if task.isDone {
            task.isDone = false
            task.doneAt = nil
            return
        }
        if timer.isRunning(task) { timer.stop() }
        withAnimation(TW.Motion.quick) {
            task.isDone = true
            task.doneAt = .now
        }
        let item = task
        toasts.show("„\(task.title)“ erledigt") {
            item.isDone = false
            item.doneAt = nil
        }
    }

    private func moveToTomorrow() {
        let previous = task.day
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1,
                                             to: Calendar.current.startOfDay(for: .now)) ?? previous
        task.day = tomorrow
        let item = task
        toasts.show("Auf morgen verschoben") { item.day = previous }
    }

    private func delete() {
        if timer.isRunning(task) { timer.stop() }
        let title = task.title
        context.delete(task)
        toasts.show("„\(title)“ gelöscht")
    }
}
