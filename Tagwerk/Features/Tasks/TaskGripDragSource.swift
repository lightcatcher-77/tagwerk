#if os(iOS)
import SwiftUI
import UIKit

/// Eine eigene Hosting-Ansicht begrenzt das Kontextmenü auf den Inhalt.
/// Sonst übernimmt die SwiftUI-List das Menü für die gesamte Zelle inklusive Griff.
struct TaskMenuHost<Content: View>: UIViewControllerRepresentable {
    let content: Content
    let menu: () -> UIMenu

    func makeCoordinator() -> Coordinator { Coordinator(menu: menu) }

    final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var menu: () -> UIMenu
        init(menu: @escaping () -> UIMenu) { self.menu = menu }
        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            UIContextMenuConfiguration(actionProvider: { [weak self] _ in self?.menu() })
        }
    }

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: AnyView(content.environment(\.self, context.environment)))
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        host.view.addInteraction(UIContextMenuInteraction(delegate: context.coordinator))
        return host
    }

    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
        context.coordinator.menu = menu
        host.rootView = AnyView(content.environment(\.self, context.environment))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController host: UIHostingController<AnyView>,
                      context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }
}

/// Die Fläche entspricht der Karte (für die Vorschau), nimmt Berührungen aber nur am Griff an.
struct TaskGripDragSource: UIViewRepresentable {
    let task: TaskItem?
    let reminder: DeviceReminder?
    let tray: PlannedTrayModel

    init(task: TaskItem, tray: PlannedTrayModel) {
        self.task = task
        self.reminder = nil
        self.tray = tray
    }

    init(reminder: DeviceReminder, tray: PlannedTrayModel) {
        self.task = nil
        self.reminder = reminder
        self.tray = tray
    }

    func makeUIView(context: Context) -> GripView { GripView() }

    func updateUIView(_ view: GripView, context: Context) {
        view.task = task
        view.reminder = reminder
        view.tray = tray
    }

    final class GripView: UIView, UIDragInteractionDelegate {
        var task: TaskItem?
        var reminder: DeviceReminder?
        weak var tray: PlannedTrayModel?

        init() {
            super.init(frame: .zero)
            let drag = UIDragInteraction(delegate: self)
            drag.isEnabled = true
            addInteraction(drag)
        }

        required init?(coder: NSCoder) { nil }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard bounds.contains(point) else { return false }
            if reminder != nil { return point.x >= bounds.maxX - TW.Size.tapTarget }
            return abs(point.x - bounds.midX) <= 52 && point.y >= bounds.maxY - TW.Space.m
        }

        /// Die Systemvorschau schrumpft über Ablageflächen und zeichnet einen Schatten.
        /// Darum bleibt sie unsichtbar; eine eigene Kartenkopie folgt dem Finger in voller Größe.
        private var floating: UIImageView?
        private var link: CADisplayLink?
        private var grabOffset = CGSize.zero
        private weak var activeSession: UIDragSession?
        private weak var dragWindow: UIWindow?
        /// Als Eigenschaft gehalten und vorgewärmt: ein frisch erzeugter Generator wird sofort
        /// freigegeben und gibt dann oft keinen Impuls ab. Die Systemvorschau ist unsichtbar,
        /// darum kommt das Greif-Gefühl von hier.
        private let haptic = UIImpactFeedbackGenerator(style: .medium)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { haptic.prepare() }
        }

        private func clearPreview() -> UIDragPreview {
            let blank = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
            blank.backgroundColor = .clear
            let parameters = UIDragPreviewParameters()
            parameters.backgroundColor = .clear
            parameters.shadowPath = UIBezierPath()
            parameters.visiblePath = UIBezierPath()
            return UIDragPreview(view: blank, parameters: parameters)
        }

        func dragInteraction(_ interaction: UIDragInteraction,
                             itemsForBeginning session: UIDragSession) -> [UIDragItem] {
            guard let window, !bounds.isEmpty else { return [] }
            haptic.prepare()
            let item: UIDragItem
            if let task {
                item = UIDragItem(itemProvider: NSItemProvider(object: task.uid.uuidString as NSString))
                item.localObject = task.uid
            } else if let reminder {
                item = UIDragItem(itemProvider: ReminderDrag.provider(reminder))
                item.localObject = reminder.id
            } else { return [] }
            let rect = convert(bounds, to: window)
            // Unterhalb der ScrollView rendern, damit weder Header noch Scroll-Clipping
            // in der Vorschau einer teilweise verdeckten Karte landen.
            var source: UIView = self
            while let parent = source.superview, !(parent is UIScrollView), !(parent is UIWindow) {
                source = parent
            }
            let card = convert(bounds, to: source)
            let image = UIGraphicsImageRenderer(size: bounds.size).image { context in
                context.cgContext.translateBy(x: -card.minX, y: -card.minY)
                source.layer.render(in: context.cgContext)
            }
            item.previewProvider = { [weak self] in self?.clearPreview() }
            let view = UIImageView(image: image)
            view.frame = rect
            view.layer.cornerRadius = TW.Radius.card
            view.layer.masksToBounds = true
            view.isUserInteractionEnabled = false
            floating = view
            let touch = session.location(in: window)
            grabOffset = CGSize(width: touch.x - rect.midX, height: touch.y - rect.midY)
            return [item]
        }

        func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
                             session: UIDragSession) -> UITargetedDragPreview? {
            guard let window else { return nil }
            let preview = clearPreview()
            let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
            let target = UIDragPreviewTarget(container: window, center: center)
            return UITargetedDragPreview(view: preview.view, parameters: preview.parameters, target: target)
        }

        private func startFloating(_ session: UIDragSession) {
            guard let window, let floating else { return }
            window.addSubview(floating)
            dragWindow = window
            activeSession = session
            let link = CADisplayLink(target: self, selector: #selector(follow))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func follow() {
            guard let window = dragWindow, let floating, let session = activeSession else { return }
            let point = session.location(in: window)
            if let link {
                tray?.gripFrame.send((point, link.targetTimestamp - link.timestamp))
            }
            floating.center = CGPoint(x: point.x - grabOffset.width, y: point.y - grabOffset.height)
        }

        private func stopFloating() {
            link?.invalidate()
            link = nil
            activeSession = nil
            dragWindow = nil
            guard let view = floating else { return }
            floating = nil
            UIView.animate(withDuration: 0.15, animations: { view.alpha = 0 }, completion: { _ in
                view.removeFromSuperview()
            })
        }

        func dragInteraction(_ interaction: UIDragInteraction,
                             prefersFullSizePreviewsFor session: UIDragSession) -> Bool { true }

        func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
            haptic.impactOccurred()
            haptic.prepare()
            startFloating(session)
            if let task { tray?.beginGripDrag(task) }
            else if let reminder { tray?.beginReminderDrag(reminder, inTray: false, nativeSession: true) }
        }

        func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession,
                             willEndWith operation: UIDropOperation) {
            stopFloating()
        }

        func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession,
                             didEndWith operation: UIDropOperation) {
            if let id = session.items.first?.localObject as? UUID, tray?.draggedTaskID == id {
                tray?.dragSessionEnded()
            } else if let id = session.items.first?.localObject as? String, tray?.draggedReminder?.id == id {
                tray?.dragSessionEnded()
            }
        }
    }
}
#elseif os(macOS)
import SwiftUI
import AppKit

struct TaskDragPreview: View {
    let task: TaskItem
    let tray: PlannedTrayModel

    var body: some View {
        let color = task.quest?.color.color ?? Color.twAccent
        HStack(spacing: TW.Space.xs) {
            Circle().fill(color).frame(width: TW.Space.xs, height: TW.Space.xs)
            Text(tray.draggedTasks.count > 1 ? "\(tray.draggedTasks.count) Aufgaben" : task.title).lineLimit(1)
            Spacer(minLength: 0)
            if let start = tray.hoverStart {
                let end = start.addingTimeInterval(TimeInterval(PlannedTrayModel.minutes(task) * 60))
                Text("\(TWFormat.clock(start))–\(TWFormat.clock(end))")
                    .monospacedDigit().fontWeight(.semibold).fixedSize()
            }
        }
        .font(.twMeta)
        .foregroundStyle(Color.twTextPrimary)
        .padding(.horizontal, TW.Space.s)
        .frame(width: TW.Size.pillMacWidth, height: TW.Size.tapTarget)
        .background(Color.twSurface1, in: Capsule())
        .overlay(Capsule().strokeBorder(color))
    }

    static func frame(at mouse: CGPoint, in screen: CGRect) -> CGRect {
        let width = TW.Size.pillMacWidth
        let height = TW.Size.tapTarget
        let left = mouse.x - width - TW.Space.l
        let x = left >= screen.minX ? left : mouse.x + TW.Space.l
        let y = min(max(mouse.y - height / 2, screen.minY), screen.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Der Griff startet eine native Drag-Sitzung, unabhängig von Klick- und List-Gesten.
struct TaskGripDragSource: NSViewRepresentable {
    let task: TaskItem
    let tray: PlannedTrayModel

    func makeNSView(context: Context) -> GripView { GripView() }

    func updateNSView(_ view: GripView, context: Context) {
        view.task = task
        view.tray = tray
        view.scheme = context.environment.colorScheme
    }

    final class GripView: NSView, NSDraggingSource {
        var task: TaskItem?
        weak var tray: PlannedTrayModel?
        var scheme: ColorScheme = .light
        private var mouseDownEvent: NSEvent?
        private var draggedID: UUID?
        private var previewPanel: NSPanel?
        private var previewTimer: Timer?

        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(visibleRect, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) { mouseDownEvent = event }
        override func mouseUp(with event: NSEvent) { mouseDownEvent = nil }

        private func showPreview(_ task: TaskItem, tray: PlannedTrayModel) {
            func previewFrame() -> CGRect {
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.first { $0.frame.contains(mouse) }?.visibleFrame ?? .infinite
                return TaskDragPreview.frame(at: mouse, in: screen)
            }
            let rect = previewFrame()
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(rootView: TaskDragPreview(task: task, tray: tray)
                .environment(\.colorScheme, scheme))
            previewPanel = panel
            panel.orderFrontRegardless()
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.previewPanel?.setFrameOrigin(previewFrame().origin)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            previewTimer = timer
        }

        private func hidePreview() {
            previewTimer?.invalidate()
            previewTimer = nil
            previewPanel?.orderOut(nil)
            previewPanel = nil
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = mouseDownEvent, let task, window != nil,
                  hypot(event.locationInWindow.x - start.locationInWindow.x,
                        event.locationInWindow.y - start.locationInWindow.y) >= 3 else { return }
            mouseDownEvent = nil
            guard let tray else { return }
            let item = NSDraggingItem(pasteboardWriter: task.uid.uuidString as NSString)
            // Die sichtbare Vorschau folgt der Maus im eigenen Panel.
            let transparent = NSImage(size: NSSize(width: 1, height: 1))
            item.setDraggingFrame(bounds, contents: transparent)
            draggedID = task.uid
            tray.beginGripDrag(task)
            showPreview(task, tray: tray)
            beginDraggingSession(with: [item], event: start, source: self)
        }

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .move }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint,
                             operation: NSDragOperation) {
            hidePreview()
            if tray?.draggedTaskID == draggedID {
                if operation.isEmpty { tray?.finishDrag(reopen: false) }
                else { tray?.dragSessionEnded() }
            }
            draggedID = nil
        }
    }
}
#endif
