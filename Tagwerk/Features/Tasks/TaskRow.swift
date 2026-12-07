import SwiftUI
import SwiftData

/// Aufgabenkarte mit Gesten, Kontextmenü und Detail-Sheet (5.3, 5.14).
/// Als Listenzeile (Start, Quest-Detail) und als Karte im Wochen-Board.
struct TaskRow: View {
    let task: TaskItem
    var accessory: AnyView? = nil
    var showsDate = false
    var showsPlannedTimebox = false
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var pickingDate = false

    private var showsDragHandle: Bool {
        !task.isDone && (app.section == .today || app.section == .plan)
    }

    private var taskDayBinding: Binding<Date> {
        Binding<Date>(
            get: { task.day ?? Day.today },
            set: { TaskActions.move(task, to: $0, toasts: toasts) }
        )
    }

    /// Nächste noch laufende oder kommende Timebox. Bereits vergangene Blöcke werden nicht angezeigt.
    private var nextTimeboxLabel: String? {
        guard showsPlannedTimebox else { return nil }
        let now = Date.now
        guard let next = (task.timeboxes ?? [])
            .filter({ $0.end > now })
            .min(by: { lhs, rhs in
                let lhsIsActive = lhs.start <= now
                let rhsIsActive = rhs.start <= now
                if lhsIsActive != rhsIsActive { return lhsIsActive }
                if lhsIsActive { return lhs.end < rhs.end }
                return lhs.start < rhs.start
            })
        else { return nil }
        let day = Calendar.current.startOfDay(for: next.start)
        let dayPrefix = task.day.map { Calendar.current.isDate($0, inSameDayAs: day) } == true
            ? ""
            : "\(TWFormat.planDay(day)), "
        return "\(dayPrefix)\(TWFormat.clock(next.start))–\(TWFormat.clock(next.end)) geplant"
    }

    private func dismissDatePicker() { pickingDate = false }

    private var card: some View {
        TaskCard(task: task, isActive: timer.isCurrent(task),
                 onToggleDone: { TaskActions.toggleDone(task, timer: timer, toasts: toasts) },
                 onToggleTimer: { timer.isCurrent(task) ? timer.togglePause() : TaskActions.startTimer(task, timer: timer, toasts: toasts) },
                 isRunning: timer.isRunning, accessory: accessory,
                 selection: app.selecting ? app.selected.contains(task.uid) : nil,
                 showsDate: showsDate, plannedTimebox: nextTimeboxLabel,
                 showsDragHandle: showsDragHandle)
        .clipShape(RoundedRectangle.tw(TW.Radius.card))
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
    }

    private var popoverCard: some View {
        card
        .popover(isPresented: $pickingDate) {
            TWDatePopover(selection: taskDayBinding, onPick: dismissDatePicker)
            .presentationCompactAdaptation(.popover)
        }
        .swipeActions(edge: .leading) { leadingSwipeActions }
        .swipeActions(edge: .trailing) { trailingSwipeActions }
    }

    private var accessibleCard: some View {
        popoverCard
        .contextMenu { TaskMenu(task: task) { pickingDate = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Timer starten") { TaskActions.startTimer(task, timer: timer, toasts: toasts) }
        .accessibilityAction(named: "Datum wählen") { pickingDate = true }
        .accessibilityAction(named: task.isDone ? "Nicht erledigt" : "Erledigt") {
            TaskActions.toggleDone(task, timer: timer, toasts: toasts)
        }
        .accessibilityAction(named: task.day.map(Calendar.current.isDateInToday) == true ? "Auf morgen" : "Auf heute") {
            let isToday = task.day.map(Calendar.current.isDateInToday) == true
            TaskActions.move(task, to: isToday ? Day.adding(1) : Day.today, toasts: toasts)
        }
        .accessibilityAction(named: "Irgendwann") { TaskActions.move(task, to: nil, toasts: toasts) }
    }

    private var row: some View {
        accessibleCard
        .overlay(alignment: .bottom) {
            if showsDragHandle {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(width: TW.Size.tapTarget, height: 22)
                    .contentShape(Rectangle())
                    .onDrag {
                        app.tray.beginTaskDrag(task)
                        return NSItemProvider(object: task.uid.uuidString as NSString)
                    } preview: {
                        Text(task.title)
                            .font(.twTask)
                            .lineLimit(1)
                            .frame(maxWidth: 240)
                            .padding(.horizontal, TW.Space.m)
                            .padding(.vertical, TW.Space.s)
                            .background(Color.twSurface1, in: Capsule())
                            .contentShape(.dragPreview, Capsule())
                            .onDisappear { app.tray.dragSessionEnded() }
                    }
                    .accessibilityLabel("Aufgabe verschieben")
                    .offset(y: -TW.Space.m)
            }
        }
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

    var body: some View {
        #if os(macOS)
        if task.isDone {
            row
        } else {
            row.draggable(task.uid.uuidString)
                .onDragSessionUpdated { session in
                    guard session.draggedItemIDs(for: String.self).contains(task.uid.uuidString) else { return }
                    switch session.phase {
                    case .active: app.tray.beginTaskDrag(task)
                    case .ended: app.tray.dragSessionEnded()
                    default: break
                    }
                }
        }
        #else
        row
        #endif
    }

    @ViewBuilder private var leadingSwipeActions: some View {
            // Erste Aktion = volles Wischen nach rechts. In der Mehrfachauswahl gibt es keine Wisch-Aktionen.
            if !app.selecting {
            Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
            }
            .tint(.twDanger)
            }
            if !task.isDone && !app.selecting {
                Button { pickingDate = true } label: { Label("Datum", systemImage: Icon.week) }
                    .tint(.twAccent)
            }
    }

    @ViewBuilder private var trailingSwipeActions: some View {
            if !app.selecting {
            Button(task.isDone ? "Nicht erledigt" : "Erledigt", systemImage: Icon.done) {
                TaskActions.toggleDone(task, timer: timer, toasts: toasts)
            }
            .tint(.twSuccess)
            }
            if !task.isDone && !app.selecting {
                let isToday = task.day.map(Calendar.current.isDateInToday) == true
                Button(isToday ? "Auf morgen" : "Auf heute", systemImage: isToday ? Icon.tomorrow : Icon.today) {
                    TaskActions.move(task, to: isToday ? Day.adding(1) : Day.today, toasts: toasts)
                }
                if task.day != nil {
                    Button("Irgendwann", systemImage: Icon.backlog) {
                        TaskActions.move(task, to: nil, toasts: toasts)
                    }
                    .tint(.twWarning)
                }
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

/// Kontextmenü einer Aufgabe mit Datumsauswahl und Quest-Zuordnung.
struct TaskMenu: View {
    let task: TaskItem
    let chooseDate: () -> Void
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
            Button("Datum", systemImage: Icon.week, action: chooseDate)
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
