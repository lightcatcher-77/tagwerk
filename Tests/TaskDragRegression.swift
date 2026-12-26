// Ausführen: bash Tests/run-task-drag-regression.sh [DerivedData-Pfad]
import SwiftUI
import SwiftData
import AppKit
@testable import Tagwerk

final class FakeDrag: NSObject, NSDraggingInfo {
    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .move }
    var draggingLocation = NSPoint(x: 200, y: 80)
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    let draggingPasteboard = NSPasteboard.withUniqueName()
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    let item = NSDraggingItem(pasteboardWriter: "task" as NSString)
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    override func namesOfPromisedFilesDropped(atDestination dropDestination: URL) -> [String]? { nil }
    func resetSpringLoading() {}
    func enumerateDraggingItems(options enumOpts: NSDraggingItemEnumerationOptions, for view: NSView?,
        classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop: ObjCBool = false
        block(item, 0, &stop)
    }
}

@MainActor
func run() {
    let app = AppState()
    app.showQuickInput = true
    assert(MacTextInput.isEditing(in: app))
    app.showQuickInput = false
    app.focusedTaskInput = UUID()
    assert(MacTextInput.isEditing(in: app))
    app.focusedTaskInput = nil
    let first = TaskItem(title: "Erste", day: Day.today)
    let middle = TaskItem(title: "Mitte", day: Day.today)
    let last = TaskItem(title: "Letzte", day: Day.today)
    first.sortIndex = 0
    middle.sortIndex = 1
    last.sortIndex = 2
    app.beginSelection(with: last)
    app.toggleSelection(first)
    app.tray.beginGripDrag(middle)
    assert(app.tray.tasksForDrop(middle) == [middle])
    app.tray.finishDrag(reopen: false)
    app.tray.beginGripDrag(last)
    app.section = .plan
    let group = app.tray.tasksForDrop(last)
    assert(group == [first, last])
    TaskActions.place(group, on: Day.today, in: [first, middle, last], at: 3)
    assert([middle, first, last].map(\.sortIndex) == [0, 1, 2])
    TaskActions.place(group, on: Day.adding(1), in: [], at: 0)
    assert(group.allSatisfy { $0.day == Day.adding(1) } && middle.day == Day.today)
    let toasts = ToastCenter()
    app.tray.moveTasks(last, to: nil, toasts: toasts)
    assert(group.allSatisfy { $0.day == nil })
    toasts.undoCurrent()
    assert(group.allSatisfy { $0.day == Day.adding(1) } && group.map(\.sortIndex) == [0, 1])
    app.tray.finishDrag(reopen: false)
    assert(app.tray.tasksForDrop(last) == [last])

    let list = CGRect(x: 0, y: 200, width: 390, height: 480)
    func speed(_ y: CGFloat, x: CGFloat = 195) -> CGFloat {
        TaskListAutoScroll.speed(at: CGPoint(x: x, y: y), in: list)
    }
    assert(speed(440) == 0 && speed(720, x: 410) == 0)
    assert(speed(636) == 0 && speed(647) == 31.5 && speed(658) == 84)
    assert(speed(680) == 252 && speed(720) == speed(680))
    assert(speed(160) == -speed(720))
    for distance in 0...44 {
        let y = 680 - CGFloat(distance)
        assert(speed(200 + CGFloat(distance)) == -speed(y))
        if distance > 0 { assert(speed(y) < speed(y + 1)) }
    }

    let task = TaskItem(title: "Aufgabe für Vorschau", day: Date())
    let tray = PlannedTrayModel()
    let reminder = DeviceReminder(id: "test", title: "Test", due: Date(), list: "Test", color: .blue,
                                  editable: true, isCompleted: false, completedAt: nil, hasTime: true)
    tray.beginReminderDrag(reminder, inTray: false)
    let targetY = tray.hourHeight * 3.25
    let day = Day.today
    var dropped = false
    let timeline = TimelineDropDelegate(tray: tray, day: day) { raw, y in
        dropped = raw == ReminderDrag.prefix + reminder.id && y == targetY
        return dropped
    }
    tray.updateHover(locationY: targetY, day: day)
    assert(tray.hoverStart == Day.start(of: day).addingTimeInterval(195 * 60))
    // Der Block folgt dem Finger stufenlos, die Startzeit rastet auf die nächste Viertelstunde ein.
    for (hours, minutes) in [(3.1, 180.0), (3.15, 195), (3.37, 195), (3.38, 210), (-1, 0), (30, 1425)] as [(CGFloat, Double)] {
        tray.updateHover(locationY: tray.hourHeight * hours, day: day)
        assert(tray.hoverY == tray.hourHeight * min(max(hours, 0), 23.75))
        assert(tray.hoverStart == Day.start(of: day).addingTimeInterval(minutes * 60))
    }
    // Beim Verschieben im Kalender darf ein kurzer Umweg außerhalb des Rasters
    // weder die Erinnerung verlieren noch die Ablage öffnen.
    tray.exitHover()
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    assert(tray.draggedReminder?.id == reminder.id && tray.state == .dragging)
    tray.updateHover(locationY: targetY, day: day)
    assert(timeline.dropReminder(at: targetY) == true && dropped)
    assert(tray.state == .closed && tray.draggedReminder == nil && tray.hoverStart == nil)
    assert(timeline.dropReminder(at: targetY) == nil)

    let grip = TaskGripDragSource.GripView()
    let parent = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 1000))
    parent.addSubview(grip)
    // Der Mac-Griff liegt direkt auf dem Symbol, auch bei höheren Karten weiter unten.
    for offset in [120, 480, 960] {
        grip.frame = CGRect(x: 150, y: offset, width: 80, height: 24)
        assert(grip.hitTest(NSPoint(x: 190, y: offset + 12)) === grip)
        assert(grip.hitTest(NSPoint(x: 190, y: offset + 22)) === grip)
        assert(parent.hitTest(NSPoint(x: 190, y: offset - 1)) !== grip)
        assert(parent.hitTest(NSPoint(x: 10, y: offset + 12)) !== grip)
    }
    assert(grip.acceptsFirstMouse(for: nil))

    let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)
    let left = TaskDragPreview.frame(at: CGPoint(x: 700, y: 400), in: screen)
    assert(left.maxX < 700 && left.midY == 400 && screen.contains(left))
    let right = TaskDragPreview.frame(at: CGPoint(x: 20, y: 5), in: screen)
    assert(right.minX > 20 && screen.contains(right))
    tray.hoverStart = Calendar.current.date(bySettingHour: 17, minute: 15, second: 0, of: Date())
    let renderer = ImageRenderer(content: TaskDragPreview(task: task, tray: tray)
        .environment(\.colorScheme, .light))
    renderer.scale = 2
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else { fatalError("Leere Vorschau") }
    assert(image.size == left.size)
    assert(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)!.alphaComponent > 0.9)
    tray.exitHover()
    let png = bitmap.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "Tagwerk-task-drag-preview.png"))

    let destination = TaskListDropSurface.DropView()
    destination.frame = CGRect(x: 0, y: 0, width: 400, height: 500)
    destination.tray = tray
    let parentOfDestination = NSView(frame: destination.frame)
    parentOfDestination.addSubview(destination)
    assert(destination.hitTest(NSPoint(x: 200, y: 80)) == nil)
    var hoverY: CGFloat?
    var received: String?
    destination.hover = { hoverY = $0 }
    destination.commit = { raw, _ in received = raw; return true }
    destination.rowFramesForDrag = { _ in CGRect(x: 0, y: 0, width: 400, height: 110) }
    let drag = FakeDrag()
    drag.draggingPasteboard.setString(task.uid.uuidString, forType: .string)
    assert(destination.draggingEntered(drag).isEmpty)
    assert(!destination.prepareForDragOperation(drag))
    tray.beginGripDrag(task)
    assert(destination.hitTest(NSPoint(x: 200, y: 80)) === destination)
    drag.item.draggingFrame = CGRect(x: 100, y: 100, width: 80, height: 22)
    assert(destination.draggingEntered(drag) == .move)
    assert(drag.item.draggingFrame.size == CGSize(width: 400, height: 110))
    assert(drag.item.draggingFrame.midX == 140 && drag.item.draggingFrame.midY == 111)
    assert(hoverY != nil)
    drag.draggingLocation = destination.convert(NSPoint(x: 200, y: 120), to: nil)
    _ = destination.draggingUpdated(drag)
    assert(hoverY == 120)
    assert(destination.draggingUpdated(drag) == .move)
    assert(destination.prepareForDragOperation(drag))
    assert(destination.performDragOperation(drag))
    assert(received == task.uid.uuidString && hoverY == nil)
    destination.draggingExited(drag)
    assert(hoverY == nil)
    assert(destination.draggingEntered(drag) == .move && hoverY != nil)
    destination.draggingEnded(drag)
    assert(hoverY == nil)
    assert(destination.draggingEntered(drag) == .move && hoverY != nil)
    // Ruhender Zeiger am Rand, Richtungswechsel, Stopp und Abbruch.
    let window = NSWindow(contentRect: destination.frame, styleMask: .borderless, backing: .buffered, defer: false)
    let scroll = NSScrollView(frame: destination.frame)
    let document = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 2000))
    scroll.documentView = document
    window.contentView = parentOfDestination
    parentOfDestination.addSubview(scroll, positioned: .below, relativeTo: destination)
    scroll.contentView.scroll(to: CGPoint(x: 0, y: 500))
    func hold(_ y: CGFloat) -> CGFloat {
        drag.draggingLocation = destination.convert(CGPoint(x: 200, y: y), to: nil)
        assert(destination.draggingUpdated(drag) == .move)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        return scroll.contentView.bounds.minY
    }
    let down = hold(499)
    assert(down > 500 && hold(250) == down)
    let up = hold(1)
    assert(up < down)
    destination.draggingExited(drag)
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    assert(scroll.contentView.bounds.minY == up)
    assert(destination.draggingEntered(drag) == .move)
    drag.draggingPasteboard.clearContents()
    assert(destination.draggingUpdated(drag).isEmpty)
    assert(hoverY == nil, "Ungültiger Drag lässt die Einfügelinie stehen")
    drag.draggingPasteboard.releaseGlobally()
    assert(tray.draggedTaskID == task.uid && tray.isDragging)
    tray.finishDrag(reopen: false)
    assert(!tray.isDragging && tray.draggedTaskID == nil)
    // Horizontales Scrollen im Plan, auch nachdem der Inhalt schon verschoben wurde.
    let board = NSScrollView(frame: CGRect(x: 0, y: 0, width: 900, height: 500))
    let tracker = PlanHorizontalScroll.Tracker()
    tracker.frame = CGRect(x: 0, y: 0, width: 3000, height: 500)
    board.documentView = tracker
    func moveBoard(_ x: CGFloat, _ y: CGFloat = 250) -> CGFloat {
        tracker.step(at: board.convert(CGPoint(x: x, y: y), to: nil), seconds: 0.1)
        return board.contentView.bounds.minX
    }
    let rightOffset = moveBoard(899)
    assert(rightOffset > 0 && moveBoard(899) > rightOffset)
    let stopped = moveBoard(450)
    assert(moveBoard(899, -10) == stopped)
    assert(moveBoard(1) < stopped)
    assert(moveBoard(0) == 0 && moveBoard(0) == 0)

    let tasks = [TaskItem(title: "A", day: Date()), TaskItem(title: "B", day: Date()),
                 TaskItem(title: "C", day: Date())]
    TaskActions.place([tasks[2]], on: Date(), in: tasks, at: 0)
    assert(tasks.map(\.sortIndex) == [1, 2, 0])
    TaskActions.place([tasks[0]], on: Date(), in: tasks, at: 3)
    assert(tasks.map(\.sortIndex) == [2, 0, 1])
    TaskActions.place([tasks[1]], on: Date(), in: tasks, at: 1)
    assert(tasks.map(\.sortIndex) == [0, 1, 2])
    print("Native Prüfungen bestanden: Griff-Trefferfläche, erster Klick, sichtbare Vorschau mit korrekter Größe, Drag-Beginn und Abbruch sowie native Ablage mit Hover, UUID-Transfer und unverdeckten Klicks.")
}
// Die untere Leiste darf sichtbare Griffe in der Heute-Liste nicht verdecken.
@MainActor
private func checkScrolledToday() throws {
    let db = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                Timebox.self, Habit.self, WeekReflection.self, TimerCommand.self,
                                configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    for index in 0..<16 {
        let task = TaskItem(title: "Test \(index)", day: Day.today)
        task.sortIndex = index
        db.mainContext.insert(task)
    }
    try db.mainContext.save()
    let app = AppState()
    app.section = .today
    let toast = ToastCenter()
    let host = NSHostingView(rootView: MacRootView().modelContainer(db)
        .environment(app).environment(toast).environment(TimerStore(toasts: toast))
        .frame(width: 973, height: 685))
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 973, height: 685),
                          styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants($0) }
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    let table = descendants(host).compactMap { $0 as? NSTableView }.first!
    table.scrollRowToVisible(15)
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    var checked = 0
    for case let grip as TaskGripDragSource.GripView in descendants(table) {
        let point = grip.convert(CGPoint(x: grip.bounds.midX, y: grip.bounds.midY), to: host)
        guard point.y > host.bounds.height - 150, host.bounds.contains(point) else { continue }
        assert(host.hitTest(host.convert(point, to: host.superview)) === grip)
        checked += 1
    }
    assert(checked > 0)
}

MainActor.assumeIsolated {
    run()
    try! checkScrolledToday()
}
