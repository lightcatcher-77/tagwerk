import Foundation

@main struct Regression {
    static func main() {
        let visible = [TodayDropPosition.Row(index: 3, frame: CGRect(x: 0, y: 40, width: 300, height: 60)),
                       TodayDropPosition.Row(index: 4, frame: CGRect(x: 0, y: 110, width: 300, height: 60))]
        precondition(TodayDropPosition.insertion(at: 45, rows: visible, margin: 44) == 3)
        precondition(TodayDropPosition.insertion(at: 105, rows: visible, margin: 44) == 4)
        precondition(TodayDropPosition.insertion(at: 160, rows: visible, margin: 44) == 5)
        precondition(TodayDropPosition.line(at: 3, rows: visible, gap: 2) == 38)
        precondition(TodayDropPosition.line(at: 4, rows: visible, gap: 2) == 108)
        precondition(TodayDropPosition.line(at: 5, rows: visible, gap: 2) == 172)
        precondition(TodayDropPosition.insertion(at: 250, rows: visible, margin: 44) == nil)
        print("Einfügepositionen für teilweise geladene Liste: OK")
    }
}
