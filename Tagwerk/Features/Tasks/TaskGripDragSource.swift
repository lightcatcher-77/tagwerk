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

        /// Die Systemvorschau schrumpft über Ablageflächen und zeichnet einen Schatten.
        /// Darum bleibt sie unsichtbar; eine eigene Kartenkopie folgt dem Finger in voller Größe.
        private var floating: UIImageView?
        private var link: CADisplayLink?
        private var grabOffset = CGSize.zero
        private weak var activeSession: UIDragSession?
        /// Die Systemvorschau ist unsichtbar, darum kommt das Greif-Gefühl von hier.
        private let haptic = UIImpactFeedbackGenerator(style: .medium)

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
            guard let task, let window, !bounds.isEmpty else { return [] }
            let item = UIDragItem(itemProvider: NSItemProvider(object: task.uid.uuidString as NSString))
            let rect = convert(bounds, to: window)
            let image = UIGraphicsImageRenderer(size: bounds.size).image { context in
                context.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            item.localObject = task.uid
            haptic.prepare()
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
            activeSession = session
            let link = CADisplayLink(target: self, selector: #selector(follow))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func follow() {
            guard let window, let floating, let session = activeSession else { return }
            let point = session.location(in: window)
            floating.center = CGPoint(x: point.x - grabOffset.width, y: point.y - grabOffset.height)
        }

        private func stopFloating() {
            link?.invalidate()
            link = nil
            activeSession = nil
            guard let view = floating else { return }
            floating = nil
            UIView.animate(withDuration: 0.15, animations: { view.alpha = 0 }, completion: { _ in
                view.removeFromSuperview()
            })
        }

        func dragInteraction(_ interaction: UIDragInteraction,
                             prefersFullSizePreviewsFor session: UIDragSession) -> Bool { true }

        func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
            guard let task else { return }
            haptic.impactOccurred()
            #if DEBUG
            print("[Tagwerk] Griff: Aufgabe beweglich, Haptik ausgelöst")
            #endif
            startFloating(session)
            tray?.beginGripDrag(task)
        }

        func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession,
                             willEndWith operation: UIDropOperation) {
            stopFloating()
            guard let id = session.items.first?.localObject as? UUID, tray?.draggedTaskID == id else { return }
            tray?.finishDrag(reopen: false)
        }
    }
}
#endif
