// Ausführen: bash Tests/run-task-drag-regression.sh [DerivedData-Pfad]
import SwiftUI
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
func renderSourcePreview<Preview: View>(_ source: TaskGripDragSource<Preview>) -> NSImage? {
    let host = NSHostingView(rootView: source.frame(width: 400, height: 110))
    host.frame = CGRect(x: 0, y: 0, width: 400, height: 110)
    host.layoutSubtreeIfNeeded()
    func find(_ view: NSView) -> TaskGripDragSource<Preview>.GripView? {
        if let grip = view as? TaskGripDragSource<Preview>.GripView { return grip }
        return view.subviews.lazy.compactMap { find($0) }.first
    }
    return find(host)?.makePreview?(CGSize(width: 400, height: 110))
}

@MainActor
func run() {
    let task = TaskItem(title: "Aufgabe für Vorschau", day: Date())
    let tray = PlannedTrayModel()
    let grip = TaskGripDragSource<Text>.GripView()
    grip.frame = CGRect(x: 0, y: 0, width: 400, height: 110)
    let parent = NSView(frame: grip.frame)
    parent.addSubview(grip)
    assert(grip.hitTest(grip.convert(NSPoint(x: 200, y: 103), to: parent)) === grip)
    assert(grip.hitTest(grip.convert(NSPoint(x: 200, y: 50), to: parent)) == nil)
    assert(grip.hitTest(grip.convert(NSPoint(x: 10, y: 103), to: parent)) == nil)
    assert(grip.acceptsFirstMouse(for: nil))

    let card = TaskCard(task: task, onToggleTimer: {}, showsDragHandle: true)
        .environment(\.colorScheme, .dark)
        .frame(width: 400, height: 110)
    let source = TaskGripDragSource(task: task, tray: tray, preview: card)
    guard let image = renderSourcePreview(source), let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else { fatalError("Leere Vorschau") }
    assert(bitmap.pixelsWide == 800 && bitmap.pixelsHigh == 220)
    assert(bitmap.colorAt(x: 400, y: 100)!.alphaComponent > 0.9)
    let png = bitmap.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "Tagwerk-task-drag-preview.png"))

    let destination = TodayListDropSurface.DropView()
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
    drag.draggingPasteboard.clearContents()
    assert(destination.draggingUpdated(drag).isEmpty)
    drag.draggingPasteboard.releaseGlobally()
    assert(tray.draggedTaskID == task.uid && tray.isDragging)
    tray.finishDrag(reopen: false)
    assert(!tray.isDragging && tray.draggedTaskID == nil)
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
MainActor.assumeIsolated { run() }
