#if os(iOS)
import SwiftUI
import UIKit

/// Eine eigene Hosting-Ansicht begrenzt das Kontextmenü auf den Inhalt.
/// Sonst übernimmt die SwiftUI-List das Menü für die gesamte Zelle inklusive Griff.
struct TaskMenuHost<Content: View>: UIViewControllerRepresentable {
    let content: Content

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: AnyView(content.environment(\.self, context.environment)))
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        return host
    }

    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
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
    let task: TaskItem
    let tray: PlannedTrayModel

    func makeUIView(context: Context) -> GripView { GripView() }

    func updateUIView(_ view: GripView, context: Context) {
        view.task = task
        view.tray = tray
    }

    final class GripView: UIView, UIDragInteractionDelegate {
        var task: TaskItem?
        weak var tray: PlannedTrayModel?

        init() {
            super.init(frame: .zero)
            let drag = UIDragInteraction(delegate: self)
            drag.isEnabled = true
            addInteraction(drag)
        }

        required init?(coder: NSCoder) { nil }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            bounds.contains(point) && abs(point.x - bounds.midX) <= 52 &&
                point.y >= bounds.maxY - 34
        }

        func dragInteraction(_ interaction: UIDragInteraction,
                             itemsForBeginning session: UIDragSession) -> [UIDragItem] {
            guard let task, let window, !bounds.isEmpty else { return [] }
            let item = UIDragItem(itemProvider: NSItemProvider(object: task.uid.uuidString as NSString))
            let rect = convert(bounds, to: window)
            let image = UIGraphicsImageRenderer(size: bounds.size).image { context in
                context.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            item.localObject = task.uid
            item.previewProvider = {
                let parameters = UIDragPreviewParameters()
                parameters.visiblePath = UIBezierPath(roundedRect: CGRect(origin: .zero, size: image.size),
                                                      cornerRadius: TW.Radius.card)
                return UIDragPreview(view: UIImageView(image: image), parameters: parameters)
            }
            return [item]
        }

        func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
                             session: UIDragSession) -> UITargetedDragPreview? {
            guard let preview = item.previewProvider?(), let window else { return nil }
            let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: window)
            let target = UIDragPreviewTarget(container: window, center: center)
            return UITargetedDragPreview(view: preview.view, parameters: preview.parameters, target: target)
        }

        func dragInteraction(_ interaction: UIDragInteraction,
                             prefersFullSizePreviewsFor session: UIDragSession) -> Bool { true }

        func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
            guard let task else { return }
            tray?.beginGripDrag(task)
        }

        func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession,
                             willEndWith operation: UIDropOperation) {
            guard let id = session.items.first?.localObject as? UUID, tray?.draggedTaskID == id else { return }
            tray?.finishDrag(reopen: false)
        }
    }
}
#endif
