import SwiftUI
@testable import Tagwerk

@main struct NotesCapitalizationRegression {
    @MainActor static func main() {
        func atListStart(_ before: String, _ after: String = "") -> Bool {
            let text = AttributedString(before + after)
            let cursor = text.characters.index(text.startIndex, offsetBy: before.count)
            return NotesEditor.isAtListStart(in: text, selection: AttributedTextSelection(insertionPoint: cursor))
        }

        precondition(atListStart("• Eins\n• "))
        precondition(atListStart("☑ Fertig\n\t☐ "))
        precondition(atListStart("\t• ", "Rest"))
        precondition(!atListStart("☐ a"))
        precondition(!atListStart("• Erstes "))
        precondition(!atListStart("Text • "))
        precondition(!atListStart("1. "))
        precondition(!atListStart("☐ Eins\n"))
        print("Notizen – Großschreibung am Listenanfang: OK")
    }
}
