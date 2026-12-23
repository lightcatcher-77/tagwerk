import SwiftUI

struct TaskListAutoScroll: ViewModifier {
    let tray: PlannedTrayModel
    let headerHeight: CGFloat
    @State private var position = ScrollPosition()
    @State private var offset: CGFloat = 0
    @State private var direction: CGFloat = 0
    @State private var target: CGFloat?
    @State private var limit: CGFloat = 0
    #if os(iOS)
    @State private var viewport = CGRect.zero
    #endif

    #if os(macOS)
    private static let baseSpeed: CGFloat = 84
    #else
    private static let baseSpeed: CGFloat = 72
    #endif

    static func speed(at point: CGPoint, in list: CGRect) -> CGFloat {
        guard !list.isEmpty, point.x >= list.minX, point.x <= list.maxX else { return 0 }
        return edgeSpeed(position: point.y - list.minY, length: list.height)
    }

    static func edgeSpeed(position: CGFloat, length: CGFloat) -> CGFloat {
        guard length > 0 else { return 0 }
        let zone = min(TW.Size.tapTarget, length / 2)
        let distance = min(position, length - position)
        let fraction = min(1, max(0, 1 - distance / zone))
        // Am Griff fein anfahren, auf halber Strecke Grundtempo, am Rand dreifaches Tempo.
        let speed = baseSpeed * fraction * (1 + 2 * fraction)
        return position < length / 2 ? -speed : speed
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentOffset.y + $0.contentInsets.top
            } action: { _, value in offset = value }
            .onScrollGeometryChange(for: CGFloat.self) {
                max(0, $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height)
            } action: { _, value in limit = value }
            #if os(iOS)
            .onGeometryChange(for: CGRect.self) { proxy in
                var frame = proxy.frame(in: .global)
                frame.size.height -= TW.Size.addButton + TW.Space.l
                return frame
            } action: { viewport = $0 }
            .onReceive(tray.gripFrame) { frame in
                guard tray.isDragging else { return }
                let speed = Self.speed(at: frame.point, in: viewport)
                scroll(speed: speed, seconds: frame.seconds)
            }
            #endif
            .overlay(alignment: .top) { edge(-1).padding(.top, headerHeight) }
            .overlay(alignment: .bottom) { edge(1) }
            .task(id: direction) {
                while direction != 0 && tray.isDragging && !Task.isCancelled {
                    scroll(speed: Self.baseSpeed * direction, seconds: 0.016)
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
            .onChange(of: direction) { if direction == 0 { target = nil } }
            .onChange(of: tray.isDragging) {
                target = nil
                direction = 0
            }
            .onDisappear { direction = 0 }
    }

    private func scroll(speed: CGFloat, seconds: TimeInterval) {
        guard speed != 0 else { target = nil; return }
        // Kleine Schritte bleiben erhalten, auch wenn SwiftUI die Position verzögert meldet.
        let next = min(limit, max(0, (target ?? offset) + speed * seconds))
        target = next
        position.scrollTo(y: next)
    }

    // Mac und Ablage verwenden die normalen Drop-Zonen ohne UIKit-Griff.
    @ViewBuilder private func edge(_ sign: CGFloat) -> some View {
        #if os(iOS)
        let enabled = tray.dragStartedInTray
        #else
        let enabled = true
        #endif
        if enabled && tray.isDragging {
            Color.clear.frame(height: TW.Size.tapTarget)
                .contentShape(Rectangle())
                .onDrop(of: [.plainText], delegate: ScrollEdgeDelegate { inside in
                    if inside { direction = sign }
                    else if direction == sign { direction = 0 }
                })
        }
    }
}

private struct ScrollEdgeDelegate: DropDelegate {
    let hover: (Bool) -> Void
    func dropEntered(info: DropInfo) { hover(true) }
    func dropExited(info: DropInfo) { hover(false) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { hover(false); return false }
}
