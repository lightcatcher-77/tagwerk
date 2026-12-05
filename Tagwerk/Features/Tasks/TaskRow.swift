import SwiftUI
import SwiftData

/// Aufgabenkarte mit Gesten, Kontextmenü und Detail-Sheet (5.3, 5.14).
/// Als Listenzeile (Start, Quest-Detail) und als Karte im Wochen-Board.
struct TaskRow: View {
    let task: TaskItem
    var accessory: AnyView? = nil
    var showsDate = false
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var pickingDate = false

    var body: some View {
        TaskCard(task: task, isActive: timer.isCurrent(task),
                 onToggleDone: { TaskActions.toggleDone(task, timer: timer, toasts: toasts) },
                 onToggleTimer: { timer.isCurrent(task) ? timer.togglePause() : TaskActions.startTimer(task, timer: timer, toasts: toasts) },
                 isRunning: timer.isRunning, accessory: accessory,
                 selection: app.selecting ? app.selected.contains(task.uid) : nil,
                 showsDate: showsDate)
        .onTapGesture {
            if app.selecting {
                app.toggleSelection(task)
            } else if startsSelectionByModifier {
                app.beginSelection(with: task)
            } else {
                editing = true
            }
        }
        .onHover { inside in
            if inside { app.hoveredTask = task } else if app.hoveredTask === task { app.hoveredTask = nil }
        }
        .popover(isPresented: $pickingDate) {
            TWDatePopover(selection: Binding(
                get: { task.day ?? Day.today },
                set: { TaskActions.move(task, to: $0, toasts: toasts) }
            )) { pickingDate = false }
            .presentationCompactAdaptation(.popover)
        }
        .swipeActions(edge: .leading) {
            // Erste Aktion = volles Wischen nach rechts. In der Mehrfachauswahl gibt es keine Wisch-Aktionen.
            if !app.selecting {
            Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
            }
            .tint(.twDanger)
            }
            if !task.isDone && !app.selecting {
                Button("Datum", systemImage: Icon.week) { pickingDate = true }
                    .tint(.twAccent)
            }
        }
        .swipeActions(edge: .trailing) {
            if !app.selecting {
            Button(task.isDone ? "Nicht erledigt" : "Erledigt", systemImage: Icon.done) {
                TaskActions.toggleDone(task, timer: timer, toasts: toasts)
            }
            .tint(.twSuccess)
            }
            if !task.isDone && !app.selecting {
                Button("Auf morgen", systemImage: Icon.tomorrow) {
                    TaskActions.move(task, to: Day.adding(1), toasts: toasts)
                }
                if task.day != nil {
                    Button("Irgendwann", systemImage: Icon.backlog) {
                        TaskActions.move(task, to: nil, toasts: toasts)
                    }
                    .tint(.twWarning)
                }
            }
        }
        .contextMenu { TaskMenu(task: task) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Timer starten") { TaskActions.startTimer(task, timer: timer, toasts: toasts) }
        .accessibilityAction(named: "Datum wählen") { pickingDate = true }
        .accessibilityAction(named: task.isDone ? "Nicht erledigt" : "Erledigt") {
            TaskActions.toggleDone(task, timer: timer, toasts: toasts)
        }
        .accessibilityAction(named: "Auf morgen") { TaskActions.move(task, to: Day.adding(1), toasts: toasts) }
        .accessibilityAction(named: "Irgendwann") { TaskActions.move(task, to: nil, toasts: toasts) }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                  bottom: TW.Space.rowGap, trailing: TW.Space.m))
        .sheet(isPresented: $editing) {
            #if os(macOS)
            TaskDetailSheet(task: task)
            #else
            TaskEditSheet(task: task)
            #endif
        }
    }

    /// Mac: ⌘- oder ⇧-Klick startet die Mehrfachauswahl.
    private var startsSelectionByModifier: Bool {
        #if os(macOS)
        NSEvent.modifierFlags.isDisjoint(with: [.command, .shift]) == false
        #else
        false
        #endif
    }
}

/// Kontextmenü einer Aufgabe (5.14), erweitert um Quests Verschieben-Ziele.
struct TaskMenu: View {
    let task: TaskItem
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]

    var body: some View {
        Button("Auswählen", systemImage: Icon.select) { app.beginSelection(with: task) }
        if !task.isDone {
            Button("Timer starten", systemImage: Icon.play) { TaskActions.startTimer(task, timer: timer, toasts: toasts) }
            Menu {
                Button("Heute") { TaskActions.move(task, to: Day.today, toasts: toasts) }
                Button("Morgen") { TaskActions.move(task, to: Day.adding(1), toasts: toasts) }
                // Die übrigen Tage des Plans (bis +7), damit man auch auf dem iPhone jeden Tag erreicht.
                ForEach(2...7, id: \.self) { offset in
                    let day = Day.adding(offset)
                    Button(day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))) {
                        TaskActions.move(task, to: day, toasts: toasts)
                    }
                }
                Button("Irgendwann") { TaskActions.move(task, to: nil, toasts: toasts) }
            } label: {
                Label("Verschieben", systemImage: Icon.week)
            }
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
        Button("Löschen", systemImage: Icon.delete, role: .destructive) {
            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
        }
    }
}
