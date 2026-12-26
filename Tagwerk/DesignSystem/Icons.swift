import SwiftUI

/// SF-Symbol-Namen (Design-System 4).
enum Icon {
    static let today = "sun.max"
    static let week = "calendar"
    static let quests = "flag"
    static let habit = "repeat"
    static let logbook = "book.closed"
    static let focus = "scope"
    static let focusTarget = "target"
    static var todayCalendar: String { "\(Calendar.current.component(.day, from: Day.today)).calendar" }
    static let add = "plus"
    static let play = "play.fill"
    static let pause = "pause.fill"
    static let stop = "stop.fill"
    static let skip = "forward.end"
    static let done = "checkmark"
    static let select = "checkmark.circle"
    static let selected = "checkmark.circle.fill"
    static let unselected = "circle"
    static let undo = "arrow.uturn.backward"
    static let tomorrow = "moon"
    static let changeQuest = "tag"
    static let note = "note.text"
    static let close = "xmark"
    static let delete = "trash"
    static let liveDot = "circle.fill"
    static let more = "ellipsis"
    static let send = "arrow.up"
    static let settings = "gearshape"
    static let review = "chart.bar"
    static let backlog = "tray"
    static let sidebar = "sidebar.left"
    static let nextWeek = "calendar.badge.clock"
    static let reopen = "arrow.counterclockwise"
    static let completeQuest = "trophy"
    static let calendar = "calendar.day.timeline.left"
    static let resetZoom = "arrow.down.right.and.arrow.up.left"
    static let month = "calendar"
    static let back = "chevron.left"
    static let filter = "line.3.horizontal.decrease"
    static let filterActive = "line.3.horizontal.decrease.circle.fill"
    static let visible = "eye"
    static let hidden = "eye.slash"
    static let insertTop = "arrow.up.to.line"
    static let insertBottom = "arrow.down.to.line"
    static let edit = "pencil"
    static let heading = "h"
    static let bold = "bold"
    static let italic = "italic"
    static let underline = "underline"
    static let bulletList = "list.bullet"
    static let numberList = "list.number"
    static let indent = "increase.indent"
    static let outdent = "decrease.indent"
    static let checklist = "checklist"
    static let hideKeyboard = "keyboard.chevron.compact.down"
    static let selectAll = "selection.pin.in.out"
    static let disclosure = "chevron.down"
}

#if os(iOS)
/// Konturen der Notizleiste im 20-Punkt-Raster.
extension Icon {
    static func formatIndent(increase: Bool) -> some View {
        Path { path in
            let tip: CGFloat = increase ? 5 : 1
            path.move(to: CGPoint(x: 6 - tip, y: 6))
            path.addLine(to: CGPoint(x: tip, y: 10))
            path.addLine(to: CGPoint(x: 6 - tip, y: 14))
            for y in [3, 10, 17] {
                path.move(to: CGPoint(x: 9, y: y))
                path.addLine(to: CGPoint(x: 19, y: y))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        .frame(width: 20, height: 20)
    }

    static var formatCheckbox: some View {
        Path { path in
            path.move(to: CGPoint(x: 15, y: 1))
            path.addLine(to: CGPoint(x: 3, y: 1))
            path.addQuadCurve(to: CGPoint(x: 1, y: 3), control: CGPoint(x: 1, y: 1))
            path.addLine(to: CGPoint(x: 1, y: 17))
            path.addQuadCurve(to: CGPoint(x: 3, y: 19), control: CGPoint(x: 1, y: 19))
            path.addLine(to: CGPoint(x: 17, y: 19))
            path.addQuadCurve(to: CGPoint(x: 19, y: 17), control: CGPoint(x: 19, y: 19))
            path.addLine(to: CGPoint(x: 19, y: 9))
            path.move(to: CGPoint(x: 7, y: 9))
            path.addLine(to: CGPoint(x: 10, y: 12))
            path.addLine(to: CGPoint(x: 20, y: 2))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        .frame(width: 20, height: 20)
    }
}
#endif
