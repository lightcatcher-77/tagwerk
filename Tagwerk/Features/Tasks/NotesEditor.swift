import SwiftUI

/// Formatierbare Notiz zur Aufgabe (Fokus), gleich auf Mac und iPhone:
/// Überschrift, fett, kursiv, unterstrichen, Stichpunkte, nummerierte Liste, Checkliste, Ein-/Ausrücken.
/// Checkboxen sind die Zeichen „☐ “ / „☑ “; Tippen auf das Kästchen hakt ab.
/// Die Kopfzeile klappt die Notizen ein und aus. Am iPhone sitzt die Formatleiste über der
/// Tastatur (wie in Apple Notizen) mit Fertig-Knopf; am Mac steht sie über dem Text.
/// Listen und Einzüge stehen als Zeichen im Text („• “, „1. “, Tabulator), weil der
/// SwiftUI-TextEditor keine eigenen Listen kennt. Enter setzt eine Liste fort, Enter in
/// einem leeren Punkt beendet sie.
/// Gespeichert wird der reine Text in `notes` (bleibt überall lesbar) und die Zeichen-
/// formatierung als JSON in `notesFormat`. Passt der Text nicht mehr dazu, weil die Notiz
/// anderswo geändert wurde, erscheint sie unformatiert.
struct NotesEditor: View {
    @Binding var notes: String
    @Binding var format: Data?
    @Binding var isExpanded: Bool
    /// false = ohne einklappbare Kopfzeile „Notizen“ (Mac-Aufgabenansicht, dort immer offen).
    var showsHeader = true
    /// Meldet Fokuswechsel, damit ein umgebendes Sheet Platz für die Tastatur machen kann.
    var onEditingChange: ((Bool) -> Void)? = nil
    /// Meldet eine andere Cursor-Zeile an die umgebende, scrollbare Ansicht.
    var onCaretChange: (() -> Void)? = nil
    @State private var text = AttributedString()
    @State private var selection = AttributedTextSelection()
    /// Text bei der letzten Cursor-Bewegung: Nur wenn er gleich blieb, war es ein Tippen ins Kästchen.
    @State private var textAtLastSelection = AttributedString()
    @FocusState private var editing: Bool
    /// Gemessene Texthöhe und Unterkante der Cursor-Zeile (Spiegeltext), damit der Editor mitwächst
    /// und die äußere Ansicht der aktuellen Zeile folgt.
    @State private var contentHeight: CGFloat = 0
    @State private var caretBottom: CGFloat = 0

    private static let caretID = "notesCaret"
    private static let verticalInset: CGFloat = 8
    private static let horizontalInset: CGFloat = 5

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.xxs) {
            if showsHeader { header }
            if isExpanded {
                #if os(macOS)
                formatBar
                #endif
                editor
            }
        }
        .padding(TW.Space.s)
        .background(Color.twTextPrimary.opacity(0.07), in: RoundedRectangle.tw(TW.Radius.field))
        .onAppear(perform: load)
        .onChange(of: text) { old, new in
            continueList(old: old, new: new)
            save()
        }
        .onChange(of: selectedOffsets()) { toggleCheckboxAtCursor() }
    }

    private var header: some View {
        HStack(spacing: TW.Space.xs) {
            Button {
                editing = false
                withAnimation(TW.Motion.quick) { isExpanded.toggle() }
            } label: {
                HStack(spacing: TW.Space.xs) {
                    Image(systemName: Icon.disclosure)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                        .foregroundStyle(Color.twTextSecondary)
                    Text("Notizen")
                        .font(.twTask)
                    if !isExpanded, let first = notes.split(separator: "\n").first {
                        Text(first)
                            .font(.twBody)
                            .foregroundStyle(Color.twTextSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: TW.Size.headerButton)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Einklappen" : "Ausklappen")
        }
    }

    /// Der Editor wächst mit dem Text (kein eigenes Scrollen); die äußere Ansicht scrollt zur Cursor-Zeile.
    private var editor: some View {
        ScrollViewReader { proxy in
            TextEditor(text: $text, selection: $selection)
                .focused($editing)
                #if os(iOS)
                .toolbar {
                    if editing { keyboardBar }
                }
                #endif
                .font(.twBody)
                .scrollContentBackground(.hidden)
                .scrollDisabled(true)
                .frame(height: max(TW.Size.focusNotesMin - TW.Size.headerButton,
                                   contentHeight + 2 * Self.verticalInset + 28))
                .overlay(alignment: .topLeading) {
                    if text.characters.isEmpty {
                        Text("Notizen")
                            .font(.twBody)
                            .foregroundStyle(Color.twTextSecondary)
                            .padding(.leading, TW.Space.dot)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topLeading) {
                    Color.clear
                        .frame(width: 1, height: 44)
                        .offset(y: caretBottom - 16)
                        .id(Self.caretID)
                        .allowsHitTesting(false)
                }
                .background(alignment: .topLeading) { mirror }
                .onChange(of: caretBottom) {
                    scrollToCaret(proxy, after: 0)
                    if editing { onCaretChange?() }
                }
                .onChange(of: contentHeight) { scrollToCaret(proxy, after: 0) }
                .onChange(of: editing) { _, isEditing in
                    onEditingChange?(isEditing)
                    scrollToCaret(proxy, after: 0.35)
                }
        }
    }

    /// Unsichtbarer Text in derselben Schrift: liefert Gesamthöhe und Höhe bis zum Cursor.
    private var mirror: some View {
        let characters = text.characters
        let cursor = min(selectedOffsets().upperBound, characters.count)
        var untilCursor = AttributedString(text[..<characters.index(characters.startIndex, offsetBy: cursor)])
        untilCursor.append(AttributedString("\u{200B}"))
        return ZStack(alignment: .topLeading) {
            Text(text)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            Text(untilCursor)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { caretBottom = $0 }
        }
        .font(.twBody)
        .padding(.horizontal, Self.horizontalInset)
        .padding(.top, Self.verticalInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scrollToCaret(_ proxy: ScrollViewProxy, after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard editing else { return }
            withAnimation(TW.Motion.quick) { proxy.scrollTo(Self.caretID) }
        }
    }

    #if os(iOS)
    /// Glasleiste über der Tastatur: alle Formate einzeln (seitlich wischbar), Fertig fest rechts.
    @ToolbarContentBuilder
    private var keyboardBar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TW.Space.xs) {
                    Button("Überschrift", systemImage: Icon.heading) { toggleHeading(); editing = true }
                    Button("Fett", systemImage: Icon.bold) { toggleInline(\.bold); editing = true }
                    Button("Kursiv", systemImage: Icon.italic) { toggleInline(\.italic); editing = true }
                    Button("Unterstrichen", systemImage: Icon.underline) { toggleUnderline(); editing = true }
                    Button("Checkliste", systemImage: Icon.checklist) { toggleList(.check); editing = true }
                    Button("Stichpunkte", systemImage: Icon.bulletList) { toggleList(.bullet); editing = true }
                    Button("Nummerierte Liste", systemImage: Icon.numberList) { toggleList(.number); editing = true }
                    Button("Ausrücken", systemImage: Icon.outdent) { shiftIndent(by: -1); editing = true }
                    Button("Einrücken", systemImage: Icon.indent) { shiftIndent(by: 1); editing = true }
                }
                .labelStyle(.iconOnly)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity)
            Button("Fertig", systemImage: Icon.done) { editing = false }
                .buttonStyle(.plain)
                .foregroundStyle(Color.twAccent)
        }
    }
    #endif

    #if os(macOS)
    private var formatBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                formatButton("Überschrift", Icon.heading) { toggleHeading(); editing = true }
                formatButton("Fett", Icon.bold, key: "b") { toggleInline(\.bold); editing = true }
                formatButton("Kursiv", Icon.italic, key: "i") { toggleInline(\.italic); editing = true }
                formatButton("Unterstrichen", Icon.underline, key: "u") { toggleUnderline(); editing = true }
                formatButton("Stichpunkte", Icon.bulletList) { toggleList(.bullet); editing = true }
                formatButton("Nummerierte Liste", Icon.numberList) { toggleList(.number); editing = true }
                formatButton("Checkliste", Icon.checklist) { toggleList(.check); editing = true }
                formatButton("Ausrücken", Icon.outdent, key: "[") { shiftIndent(by: -1); editing = true }
                formatButton("Einrücken", Icon.indent, key: "]") { shiftIndent(by: 1); editing = true }
            }
            .foregroundStyle(Color.twTextSecondary)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
    #endif

    #if os(macOS)
    private func formatButton(_ title: String, _ symbol: String, key: KeyEquivalent? = nil,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key.map { KeyboardShortcut($0, modifiers: .command) })
        .accessibilityLabel(title)
        .help(title)
    }
    #endif

    // MARK: Zeichenformat

    struct Style: Hashable {
        var bold = false
        var italic = false
        var heading = false
    }

    private static func font(for style: Style) -> Font {
        let font = Font.system(style.heading ? .title3 : .body,
                               weight: style.bold || style.heading ? .bold : .regular)
        return style.italic ? font.italic() : font
    }

    /// Schrift → Format. Der Editor bekommt nur Schriften aus `font(for:)`; alles andere gilt als normal.
    private static let styles: [Font: Style] = {
        var table: [Font: Style] = [:]
        for heading in [false, true] {
            for bold in [false, true] {
                for italic in [false, true] {
                    let style = Style(bold: bold, italic: italic, heading: heading)
                    if table[font(for: style)] == nil { table[font(for: style)] = style }
                }
            }
        }
        return table
    }()

    private static func style(of font: Font?) -> Style {
        font.flatMap { styles[$0] } ?? Style()
    }

    private func toggleInline(_ flag: WritableKeyPath<Style, Bool>) {
        var target: Bool?
        text.transformAttributes(in: &selection) {
            let current: Font? = $0.font
            var style = Self.style(of: current)
            if target == nil { target = !style[keyPath: flag] }
            style[keyPath: flag] = target ?? true
            $0.font = Self.font(for: style)
        }
    }

    private func toggleUnderline() {
        var target: Text.LineStyle?
        var decided = false
        text.transformAttributes(in: &selection) {
            let current: Text.LineStyle? = $0.underlineStyle
            if !decided {
                target = current == nil ? Text.LineStyle.single : nil
                decided = true
            }
            $0.underlineStyle = target
        }
    }

    // MARK: Zeilen (Überschrift, Listen, Einzug)

    private func toggleHeading() {
        editLines { lines, range in
            let makeHeading = !range.allSatisfy { Self.isHeading(lines[$0]) }
            for index in range {
                var line = lines[index]
                for run in line.runs {
                    let current: Font? = run.font
                    var style = Self.style(of: current)
                    style.heading = makeHeading
                    line[run.range].font = Self.font(for: style)
                }
                if line.characters.isEmpty, makeHeading {
                    line = AttributedString(" ")
                    line.font = Self.font(for: Style(heading: true))
                }
                lines[index] = line
            }
        }
    }

    private static func isHeading(_ line: AttributedString) -> Bool {
        line.runs.contains { run in
            let current: Font? = run.font
            return style(of: current).heading
        }
    }

    private enum ListKind { case bullet, number, check }

    private static func listKind(of marker: String) -> ListKind? {
        if marker == bullet { return .bullet }
        if marker == unchecked || marker == checked { return .check }
        return marker.first?.isNumber == true ? .number : nil
    }

    private func toggleList(_ kind: ListKind) {
        editLines { lines, range in
            let already = range.allSatisfy { Self.listKind(of: Self.prefix(of: lines[$0]).marker) == kind }
            let target: ListKind? = already ? nil : kind
            for (count, index) in range.enumerated() {
                let marker = switch target {
                case .bullet?: Self.bullet
                case .number?: "\(count + 1). "
                case .check?: Self.unchecked
                case nil: ""
                }
                Self.setPrefix(&lines[index], tabs: Self.prefix(of: lines[index]).tabs, marker: marker)
            }
        }
    }

    /// Steht der Cursor nach einem Tippen (Text unverändert) direkt vor oder hinter einem
    /// Kästchen, wird es ab- bzw. wieder angehakt.
    private func toggleCheckboxAtCursor() {
        defer { textAtLastSelection = text }
        let selected = selectedOffsets()
        guard text == textAtLastSelection, selected.isEmpty else { return }
        let offset = selected.lowerBound
        let lines = Self.lines(of: text)
        let lineIndex = String(text.characters).prefix(offset).filter { $0 == "\n" }.count
        let lineStart = lines[..<lineIndex].reduce(lineIndex) { $0 + $1.characters.count }
        let prefix = Self.prefix(of: lines[lineIndex])
        guard Self.listKind(of: prefix.marker) == .check else { return }
        let box = lineStart + prefix.tabs
        // Nur das Kästchen selbst zählt. Hinter dem Leerzeichen steht der Cursor nach Enter;
        // diese Position darf die neue, leere Checkbox nicht sofort wieder abhaken.
        guard (box...box + 1).contains(offset) else { return }
        editLines { lines, range in
            Self.setPrefix(&lines[range.lowerBound], tabs: prefix.tabs,
                           marker: prefix.marker == Self.checked ? Self.unchecked : Self.checked)
        }
    }

    private func shiftIndent(by delta: Int) {
        editLines { lines, range in
            for index in range {
                let prefix = Self.prefix(of: lines[index])
                Self.setPrefix(&lines[index], tabs: max(0, prefix.tabs + delta), marker: prefix.marker)
            }
        }
    }

    /// Listenzeichen separat färben; Kästchen bleiben in der Textgröße, damit Zeilenhöhe,
    /// Grundlinie und Cursor zu ihrem Text passen.
    private static func restyled(_ text: AttributedString) -> AttributedString {
        var result = AttributedString()
        for (index, var line) in lines(of: text).enumerated() {
            let marker = prefix(of: line)
            if marker.marker == bullet || marker.marker == unchecked || marker.marker == checked {
                let start = line.characters.index(line.startIndex, offsetBy: marker.tabs)
                let range = start..<line.characters.index(after: start)
                if marker.marker == bullet {
                    line[range].font = Font.system(.title2, weight: .bold)
                } else {
                    line[range].font = Font.system(.body, weight: .regular)
                    line[range].baselineOffset = 0
                    line[range].foregroundColor = Color.twAccent
                }
            }
            if index > 0 { result.append(AttributedString("\n")) }
            result.append(line)
        }
        return result
    }

    private static let bullet = "• "
    private static let unchecked = "☐ "
    private static let checked = "☑ "

    /// Einzug (Tabulatoren) und Listenzeichen am Zeilenanfang.
    private static func prefix(of line: AttributedString) -> (tabs: Int, marker: String) {
        let plain = String(line.characters)
        let tabs = plain.prefix { $0 == "\t" }.count
        let rest = plain.dropFirst(tabs)
        for marker in [bullet, unchecked, checked] where rest.hasPrefix(marker) { return (tabs, marker) }
        let digits = rest.prefix { $0.isNumber }
        if !digits.isEmpty, rest.dropFirst(digits.count).hasPrefix(". ") {
            return (tabs, String(digits) + ". ")
        }
        return (tabs, "")
    }

    private static func setPrefix(_ line: inout AttributedString, tabs: Int, marker: String) {
        let old = prefix(of: line)
        let end = line.characters.index(line.startIndex, offsetBy: old.tabs + old.marker.count)
        let attributes = end < line.endIndex
            ? line[end..<line.characters.index(after: end)].runs.first?.attributes ?? AttributeContainer()
            : AttributeContainer()
        line.replaceSubrange(line.startIndex..<end,
                             with: AttributedString(String(repeating: "\t", count: tabs) + marker,
                                                    attributes: attributes))
    }

    /// Wendet `change` auf alle Zeilen an, die die Auswahl berührt, und setzt den Cursor ans Ende.
    private func editLines(_ change: (inout [AttributedString], ClosedRange<Int>) -> Void) {
        let selected = selectedOffsets()
        let plain = String(text.characters)
        let first = plain.prefix(selected.lowerBound).filter { $0 == "\n" }.count
        let last = plain.prefix(selected.upperBound).filter { $0 == "\n" }.count
        var lines = Self.lines(of: text)
        change(&lines, first...last)
        var joined = AttributedString()
        for (index, line) in lines.enumerated() {
            if index > 0 { joined.append(AttributedString("\n")) }
            joined.append(line)
        }
        text = Self.restyled(joined)
        let cursor = lines[...last].reduce(last) { $0 + $1.characters.count }
        selection = AttributedTextSelection(
            insertionPoint: text.characters.index(text.startIndex, offsetBy: cursor))
    }

    private static func lines(of text: AttributedString) -> [AttributedString] {
        var lines: [AttributedString] = []
        var start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.characters.index(after: index)
            if text.characters[index] == "\n" {
                lines.append(AttributedString(text[start..<index]))
                start = next
            }
            index = next
        }
        lines.append(AttributedString(text[start..<text.endIndex]))
        return lines
    }

    private func selectedOffsets() -> Range<Int> {
        let characters = text.characters
        let indices = selection.indices(in: text)
        if case .insertionPoint(let point) = indices {
            let offset = characters.distance(from: characters.startIndex, to: point)
            return offset..<offset
        }
        if case .ranges(let set) = indices, let lower = set.ranges.first?.lowerBound,
           let upper = set.ranges.last?.upperBound {
            return characters.distance(from: characters.startIndex, to: lower)
                ..< characters.distance(from: characters.startIndex, to: upper)
        }
        return 0..<0
    }

    /// Enter in einer Listen- oder eingerückten Zeile: nächste Zeile bekommt dasselbe Zeichen
    /// (Nummer + 1). Enter in einem leeren Punkt nimmt den Punkt weg.
    private func continueList(old: AttributedString, new: AttributedString) {
        let before = Array(old.characters)
        let after = Array(new.characters)
        guard after.count == before.count + 1 else { return }
        let changed = before.indices.first { before[$0] != after[$0] } ?? before.count
        guard after[changed] == "\n" else { return }

        let lines = Self.lines(of: new)
        let lineIndex = after[..<changed].filter { $0 == "\n" }.count
        let previous = Self.prefix(of: lines[lineIndex])
        guard previous.tabs > 0 || !previous.marker.isEmpty else { return }

        var updated = new
        let breakIndex = updated.characters.index(updated.startIndex, offsetBy: changed)
        if lines[lineIndex].characters.count == previous.tabs + previous.marker.count,
           previous.marker != Self.unchecked && previous.marker != Self.checked {
            // Leerer Punkt: Zeichen und den neuen Umbruch entfernen.
            let lineLength = lines[lineIndex].characters.count
            let lineStart = updated.characters.index(breakIndex, offsetBy: -lineLength)
            updated.removeSubrange(lineStart..<updated.characters.index(after: breakIndex))
            text = updated
            selection = AttributedTextSelection(
                insertionPoint: text.characters.index(text.startIndex, offsetBy: changed - lineLength))
            return
        }
        var marker = previous.marker
        if let number = Int(marker.dropLast(2)) { marker = "\(number + 1). " }
        if marker == Self.checked { marker = Self.unchecked }
        let insertAt = updated.characters.index(after: breakIndex)
        let prefix = String(repeating: "\t", count: previous.tabs) + marker
        updated.insert(AttributedString(prefix), at: insertAt)
        text = Self.restyled(updated)
        selection = AttributedTextSelection(
            insertionPoint: text.characters.index(text.startIndex, offsetBy: changed + 1 + prefix.count))
    }

    // MARK: Speichern

    private struct Run: Codable {
        var text: String
        var bold = false
        var italic = false
        var heading = false
        var underline = false
        var isPlain: Bool { !bold && !italic && !heading && !underline }
    }

    private func load() {
        if let data = format,
           let runs = try? JSONDecoder().decode([Run].self, from: data),
           runs.map(\.text).joined() == notes {
            var loaded = AttributedString()
            for run in runs {
                var part = AttributedString(run.text)
                part.font = Self.font(for: Style(bold: run.bold, italic: run.italic, heading: run.heading))
                if run.underline { part.underlineStyle = Text.LineStyle.single }
                loaded.append(part)
            }
            text = Self.restyled(loaded)
        } else {
            text = Self.restyled(AttributedString(notes))
        }
        textAtLastSelection = text
    }

    private func save() {
        let runs = text.runs.map { run in
            let font: Font? = run.font
            let underline: Text.LineStyle? = run.underlineStyle
            let style = Self.style(of: font)
            return Run(text: String(text[run.range].characters), bold: style.bold, italic: style.italic,
                       heading: style.heading, underline: underline != nil)
        }
        let plain = String(text.characters)
        let format = runs.allSatisfy(\.isPlain) ? nil : try? JSONEncoder().encode(runs)
        if notes != plain { notes = plain }
        if self.format != format { self.format = format }
    }
}
