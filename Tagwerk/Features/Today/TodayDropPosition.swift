import CoreGraphics

/// Positionen behalten ihren vollständigen Listenindex, auch wenn nur einige Zeilen geladen sind.
enum TodayDropPosition {
    struct Row {
        let index: Int
        let frame: CGRect
    }

    static func insertion(at y: CGFloat, rows: [Row], margin: CGFloat) -> Int? {
        guard let first = rows.first, let last = rows.last,
              y >= first.frame.minY - margin, y <= last.frame.maxY + margin else { return nil }
        return rows.first(where: { y < $0.frame.midY })?.index ?? last.index + 1
    }

    static func line(at index: Int, rows: [Row], gap: CGFloat) -> CGFloat? {
        if let next = rows.first(where: { $0.index == index }) { return next.frame.minY - gap }
        if let previous = rows.last(where: { $0.index == index - 1 }) { return previous.frame.maxY + gap }
        return nil
    }
}
