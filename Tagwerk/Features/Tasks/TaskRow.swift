import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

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
    #if os(iOS)
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var menuQuests: [Quest]
    #endif
    @State private var editing = false
    @State private var pickingDate = false
    #if os(macOS)
    @State private var cardWidth: CGFloat = 320
    #endif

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

    private var cardMenuContent: AnyView? {
        #if os(iOS)
        if showsDragHandle { return nil }
        #endif
        return AnyView(TaskMenu(task: task) { pickingDate = true })
    }

    #if os(iOS)
    private func nativeMenu() -> UIMenu {
        var items: [UIMenuElement] = [UIAction(title: "Auswählen", image: UIImage(systemName: Icon.select)) { _ in
            app.beginSelection(with: task)
        }]
        if !task.isDone {
            items.append(UIAction(title: "Timer starten", image: UIImage(systemName: Icon.play)) { _ in
                TaskActions.startTimer(task, timer: timer, toasts: toasts)
            })
            items.append(UIAction(title: "Datum", image: UIImage(systemName: Icon.week)) { _ in pickingDate = true })
        }
        let choices: [UIMenuElement] = [UIAction(title: "Sonstiges") { _ in
            task.quest = nil; task.deliverable = nil
        }] + menuQuests.map { quest in
            UIAction(title: quest.name, image: UIImage(systemName: "circle.fill")) { _ in
                task.quest = quest; task.deliverable = nil
            }
        }
        items.append(UIMenu(title: "Quest ändern", image: UIImage(systemName: Icon.changeQuest), children: choices))
        let delete = UIAction(title: "Löschen", image: UIImage(systemName: Icon.delete), attributes: .destructive) { _ in
            TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
        }
        items.append(UIMenu(options: .displayInline, children: [delete]))
        return UIMenu(children: items)
    }
    #endif

    private var card: some View {
        TaskCard(task: task, isActive: timer.isCurrent(task),
                 onToggleDone: { TaskActions.toggleDone(task, timer: timer, toasts: toasts) },
                 onToggleTimer: { timer.isCurrent(task) ? timer.togglePause() : TaskActions.startTimer(task, timer: timer, toasts: toasts) },
                 isRunning: timer.isRunning, accessory: accessory,
                 selection: app.selecting ? app.selected.contains(task.uid) : nil,
                 showsDate: showsDate, plannedTimebox: nextTimeboxLabel,
                 showsDragHandle: false,
                 drawsSurface: !showsDragHandle,
                 contextMenuContent: cardMenuContent)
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
        #if os(macOS)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
        #endif
    }

    @ViewBuilder private var cardContent: some View {
        #if os(iOS)
        if showsDragHandle {
            TaskMenuHost(content: card, menu: nativeMenu)
        } else {
            card
        }
        #else
        card
        #endif
    }

    private var popoverCard: some View {
        cardContent
        .popover(isPresented: $pickingDate) {
            TWDatePopover(selection: taskDayBinding, onPick: dismissDatePicker)
            .presentationCompactAdaptation(.popover)
        }
        .swipeActions(edge: .leading) { leadingSwipeActions }
        .swipeActions(edge: .trailing) { trailingSwipeActions }
    }

    private var accessibleCard: some View {
        popoverCard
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
        VStack(spacing: 0) {
            accessibleCard
            if showsDragHandle {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(maxWidth: .infinity)
                    // Gleicher Platz wie das ursprüngliche Griff-Padding:
                    // die Kartenhöhe wächst ausschließlich mit ihrem Inhalt.
                    .frame(height: TW.Space.m)
                    .contentShape(Rectangle())
                    .background(Color.clear)
                    .accessibilityLabel("Aufgabe verschieben")
            }
        }
        .background {
            if showsDragHandle {
                RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1)
                if task.habit != nil {
                    RoundedRectangle.tw(TW.Radius.card)
                        .fill((task.quest?.color.color ?? Color.twTextSecondary).opacity(0.16))
                }
            }
        }
        .overlay {
            if showsDragHandle {
                if timer.isCurrent(task) || (app.selecting && app.selected.contains(task.uid)) {
                    RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twAccent, lineWidth: 2)
                } else if task.habit != nil {
                    RoundedRectangle.tw(TW.Radius.card)
                        .strokeBorder((task.quest?.color.color ?? Color.twTextSecondary).opacity(0.6), lineWidth: 1.5)
                }
            }
        }
        .overlay {
            if showsDragHandle {
                #if os(macOS)
                TaskGripDragSource(task: task, tray: app.tray, preview: gripPreview)
                #else
                TaskGripDragSource(task: task, tray: app.tray)
                #endif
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

    #if os(macOS)
    /// Reine SwiftUI-Karte ohne native Overlays für eine verlässliche Drag-Vorschau.
    private var gripPreview: some View {
        VStack(spacing: 0) {
            TaskCard(task: task, isActive: timer.isCurrent(task),
                     onToggleTimer: {}, isRunning: timer.isRunning, accessory: accessory,
                     selection: app.selecting ? app.selected.contains(task.uid) : nil,
                     showsDate: showsDate, plannedTimebox: nextTimeboxLabel, drawsSurface: false)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.twTextSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: TW.Space.m)
        }
        .background(task.habit != nil
                    ? (task.quest?.color.color ?? Color.twTextSecondary).opacity(0.16)
                    : Color.clear)
        .background(Color.twSurface1)
        .clipShape(RoundedRectangle.tw(TW.Radius.card))
    }
    #endif

    var body: some View {
        #if os(macOS)
        if task.isDone || showsDragHandle {
            row
        } else {
            row.onDrag {
                app.tray.beginTaskDrag(task)
                return NSItemProvider(object: task.uid.uuidString as NSString)
            } preview: {
                card
                    .frame(width: cardWidth)
                    .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.card))
                    .clipShape(RoundedRectangle.tw(TW.Radius.card))
                    .contentShape(.dragPreview, RoundedRectangle.tw(TW.Radius.card))
                    .onDisappear { app.tray.dragSessionEnded() }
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
