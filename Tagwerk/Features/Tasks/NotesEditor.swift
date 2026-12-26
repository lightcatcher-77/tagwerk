import SwiftUI
import CoreText
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// Formatierbare Notiz zur Aufgabe (Fokus), gleich auf Mac und iPhone:
/// Überschrift, fett, kursiv, unterstrichen, Stichpunkte, nummerierte Liste, Checkliste, Ein-/Ausrücken.
/// Checkboxen sind die Zeichen „☐ “ / „☑ “; Tippen auf das Kästchen hakt ab.
/// Die Kopfzeile klappt die Notizen ein und aus. Am iPhone sitzt die Formatleiste über der
/// Tastatur mit einem Knopf zum Ausblenden; am Mac steht sie über dem Text.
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
    /// Fokus: Schriften des Fokus-Screens, als Karte (Fläche, Rand).
    var focusCard = false
    /// Fokus im Querformat: Der Editor füllt die angebotene Höhe, auch bei wenig Text.
    var fillsHeight = false
    /// Meldet Fokuswechsel, damit ein umgebendes Sheet Platz für die Tastatur machen kann.
    var onEditingChange: ((Bool) -> Void)? = nil
    /// Meldet eine andere Cursor-Zeile an die umgebende, scrollbare Ansicht.
    var onCaretChange: (() -> Void)? = nil
    var onCaretFrameChange: ((CGRect) -> Void)? = nil
    var onToolbarChange: ((AnyView?) -> Void)? = nil
    @State private var text = AttributedString()
    @State private var selection = AttributedTextSelection()
    /// Text bei der letzten Cursor-Bewegung: Nur wenn er gleich blieb, war es ein Tippen ins Kästchen.
    @State private var textAtLastSelection = AttributedString()
    @State private var restoringCheckboxSelection = false
    #if os(iOS)
    @State private var observesCheckboxTaps = false
    #endif
    @FocusState private var editing: Bool
    #if os(macOS)
    @State private var tabMonitor: Any?
    #endif
    /// Gemessene Texthöhe (Spiegeltext und Textfeld), damit der Editor mitwächst, und Unterkante des
    /// Cursors im Textfeld, damit die äußere Ansicht der aktuellen Zeile folgt.
    @State private var contentHeight: CGFloat = 0
    @State private var caretBottom: CGFloat = 0
    @State private var realHeight: CGFloat = 0

    private static let caretID = "notesCaret"
    /// iPhone/iPad: Cursor-Zeile direkt über die Tastatur. Mac: nur so weit scrollen, dass sie sichtbar ist.
    #if os(iOS)
    static let caretAnchor: UnitPoint? = .bottom
    #else
    static let caretAnchor: UnitPoint? = nil
    #endif
    private static let verticalInset: CGFloat = 8
    private static let horizontalInset: CGFloat = 5
    private static let checkboxFontRegistered: Void = {
        guard let url = Bundle.main.url(forResource: "TagwerkCheckbox", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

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
        .background(surface)
        .onAppear { load() }
        .onChange(of: text) { old, new in
            #if os(macOS)
            continueList(old: old, new: new)
            #endif
            save()
            DispatchQueue.main.async {
                applyHangingIndent()
                // Auch wenn der Cursor gleich hoch bleibt: Die äußere Ansicht darf nicht wegspringen.
                if editing { onCaretChange?() }
            }
        }
        .onChange(of: selectedOffsets()) { previous, _ in
            DispatchQueue.main.async { applyHangingIndent() }
            #if os(iOS)
            if observesCheckboxTaps { textAtLastSelection = text; return }
            #endif
            if restoringCheckboxSelection {
                restoringCheckboxSelection = false
                textAtLastSelection = text
            } else {
                toggleCheckboxAtCursor(previous: previous)
            }
        }
        // Hier und nicht am Textfeld: Beim Einklappen verschwindet es, bevor es das Ende melden könnte.
        .onChange(of: editing) { _, isEditing in
            onEditingChange?(isEditing)
            DispatchQueue.main.async { applyHangingIndent() }
        }
        #if os(macOS)
        .onChange(of: editing) { _, isEditing in
            if isEditing { installTabMonitor() } else { removeTabMonitor() }
        }
        .onDisappear { removeTabMonitor() }
        #endif
    }

    private var bodyFont: Font { focusCard ? .twFocusBody : .twBody }

    @ViewBuilder private var surface: some View {
        if focusCard {
            RoundedRectangle.tw(22).fill(Color.twSurface1.opacity(0.82))
                .overlay(RoundedRectangle.tw(22).strokeBorder(Color.twHairline, lineWidth: 1))
        } else {
            RoundedRectangle.tw(TW.Radius.field).fill(Color.twTextPrimary.opacity(0.07))
        }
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
                        .font(focusCard ? .twFocusLabel : .twTask)
                    if !isExpanded, let first = notes.split(separator: "\n").first {
                        Text(first)
                            .font(bodyFont)
                            .foregroundStyle(Color.twTextSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: TW.Size.headerButton)
                .contentShape(Rectangle())
            }
            .twPlainButtonStyle()
            .accessibilityHint(isExpanded ? "Einklappen" : "Ausklappen")
        }
    }

    /// Der Editor wächst mit dem Text (kein eigenes Scrollen); die äußere Ansicht scrollt zur Cursor-Zeile.
    private var editor: some View {
        TextEditor(text: $text, selection: $selection)
                // Das Textfeld entsteht erst nach dem Einblenden (Sheet, Aufklappen), je nach Gerät
                // unterschiedlich spät: so lange versuchen, bis es da ist.
                .task {
                    for _ in 0..<50 {
                        try? await Task.sleep(for: .milliseconds(100))
                        if Task.isCancelled || applyHangingIndent() { return }
                    }
                }
                #if os(iOS)
                // Nur direkt nach dem Listenzeichen groß anbieten. Die Umschalttaste bleibt frei bedienbar.
                .onChange(of: Self.isAtListStart(in: text, selection: selection)) { _, atStart in
                    guard let view = Self.textView(showing: String(text.characters)), view.isFirstResponder else { return }
                    view.autocapitalizationType = atStart ? .words : .sentences
                    view.reloadInputViews()
                }
                #endif
                .focused($editing)
                .scrollDisabled(true)
                .font(bodyFont)
                .scrollContentBackground(.hidden)
                .frame(minHeight: editorHeight, maxHeight: fillsHeight ? .infinity : editorHeight)
                .overlay(alignment: .topLeading) {
                    if text.characters.isEmpty && !editing {
                        Text("Notizen")
                            .font(bodyFont)
                            .foregroundStyle(Color.twTextSecondary)
                            .padding(.leading, TW.Space.dot)
                            .padding(.top, TW.Space.xxs)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: max(0, caretBottom))
                        Color.clear.frame(width: 1, height: TW.Space.s)
                            .id(Self.caretID)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                                onCaretFrameChange?(frame)
                            }
                    }
                    .allowsHitTesting(false)
                }
                .background(alignment: .topLeading) { mirror }
                #if os(iOS)
                .overlay {
                    CheckboxTapObserver(isActive: $observesCheckboxTaps) { offset, previous in
                        toggleCheckbox(at: offset, previous: previous)
                    }
                }
                #endif
                .onChange(of: caretBottom) {
                    if editing { onCaretChange?() }
                }
                #if os(iOS)
                .onChange(of: editing ? activeFormats : nil) { _, formats in
                    onToolbarChange?(formats.map { AnyView(keyboardControls(active: $0)) })
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    guard editing else { return }
                    onCaretChange?()
                    // Erst wenn die äußere Ansicht fertig zur Cursor-Zeile gescrollt ist.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        guard editing else { return }
                        Self.textView(showing: String(text.characters)).map(SelectAllMenu.reopen)
                    }
                }
                #endif
    }

    private var editorHeight: CGFloat {
        max(TW.Size.focusNotesMin - TW.Size.headerButton,
            max(contentHeight, realHeight) + 2 * Self.verticalInset + 28)
    }

    /// Unsichtbarer Text in derselben Schrift: liefert die Gesamthöhe.
    private var mirror: some View {
        Text(text)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            .font(bodyFont)
            .padding(.horizontal, Self.horizontalInset)
            .padding(.top, Self.verticalInset)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    #if os(iOS)
    /// Die Leiste liegt außerhalb des Editors. Nur bei einem Formatwechsel aktualisieren.
    private var activeFormats: Set<String> {
        let attributes = selection.typingAttributes(in: text)
        let font: Font? = attributes.font
        let style = Self.style(of: font)
        var active: Set<String> = []
        if style.bold { active.insert(Icon.bold) }
        if style.italic { active.insert(Icon.italic) }
        if style.heading { active.insert(Icon.heading) }
        if attributes.underlineStyle != nil { active.insert(Icon.underline) }

        let chars = text.characters
        let cursor = chars.index(chars.startIndex, offsetBy: selectedOffsets().lowerBound)
        let start = chars[..<cursor].lastIndex(of: "\n").map { chars.index(after: $0) } ?? chars.startIndex
        let end = chars[cursor...].firstIndex(of: "\n") ?? chars.endIndex
        let marker = Self.prefix(of: AttributedString(text[start..<end])).marker
        switch Self.listKind(of: marker) {
        case .bullet: active.insert(Icon.bulletList)
        case .check: active.insert(Icon.checklist)
        case .number: active.insert(Icon.numberList)
        case nil: break
        }
        return active
    }

    private func keyboardControls(active: Set<String>) -> some View {
        func formatButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
            Button {
                action()
                editing = true
            } label: {
                switch symbol {
                case Icon.heading: Text("H").fontWeight(.semibold)
                case Icon.checklist: Icon.formatCheckbox
                case Icon.indent, Icon.outdent: Icon.formatIndent(increase: symbol == Icon.indent)
                default: Image(systemName: symbol)
                }
            }
            .accessibilityLabel(title)
            .buttonStyle(KeyboardFormatButtonStyle(active: active.contains(symbol)))
        }

        return GlassEffectContainer(spacing: TW.Space.xs) {
            HStack(spacing: TW.Space.xs) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        formatButton("Stichpunkte", Icon.bulletList) { toggleList(.bullet) }
                        formatButton("Checkliste", Icon.checklist) { toggleList(.check) }
                        formatButton("Ausrücken", Icon.outdent) { shiftIndent(by: -1) }
                        formatButton("Einrücken", Icon.indent) { shiftIndent(by: 1) }
                        formatButton("Zeile nach oben", "arrow.up") { moveLines(by: -1) }
                        formatButton("Zeile nach unten", "arrow.down") { moveLines(by: 1) }
                        formatButton("Fett", Icon.bold) { toggleInline(\.bold) }
                        formatButton("Überschrift", Icon.heading) { toggleHeading() }
                        formatButton("Kursiv", Icon.italic) { toggleInline(\.italic) }
                        formatButton("Nummerierte Liste", Icon.numberList) { toggleList(.number) }
                        formatButton("Unterstrichen", Icon.underline) { toggleUnderline() }
                    }
                    .padding(.horizontal, TW.Space.xxs)
                }
                .frame(maxWidth: .infinity)
                .clipShape(Capsule())
                .twGlass()

                Button { editing = false } label: {
                    Image(systemName: Icon.hideKeyboard)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .contentShape(Circle())
                }
                .twPlainButtonStyle(in: Circle())
                .accessibilityLabel("Tastatur ausblenden")
                .twGlass(in: Circle(), interactive: true)
            }
            .font(.twFormatIcon)
            .foregroundStyle(Color.twTextPrimary)
            .frame(height: TW.Size.tapTarget)
        }
        .padding([.horizontal, .bottom], TW.Space.xs)
    }

    private struct KeyboardFormatButtonStyle: ButtonStyle {
        let active: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .frame(width: TW.Size.formatButtonWidth, height: TW.Size.tapTarget - 2 * TW.Space.xxs)
                .background(Color.twAccentText.opacity(active || configuration.isPressed ? TW.Size.accentTint : 0),
                            in: RoundedRectangle.tw(TW.Radius.tile))
                .frame(height: TW.Size.tapTarget)
                .contentShape(Rectangle())
                .accessibilityAddTraits(active ? .isSelected : [])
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
            Group {
                if symbol == Icon.heading { Text("H").font(.body.weight(.semibold)) }
                else { Image(systemName: symbol) }
            }
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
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

    static func isAtListStart(in text: AttributedString, selection: AttributedTextSelection) -> Bool {
        guard case .insertionPoint(let cursor) = selection.indices(in: text) else { return false }
        let before = text.characters[..<cursor]
        guard before.last == " " else { return false }
        let start = before.lastIndex(of: "\n").map { before.index(after: $0) } ?? before.startIndex
        let line = AttributedString(text[start..<cursor])
        let (tabs, marker) = prefix(of: line)
        return (marker == bullet || marker == unchecked || marker == checked)
            && line.characters.count == tabs + marker.count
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
    private func toggleCheckboxAtCursor(previous: Range<Int>) {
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
        toggleCheckbox(at: box, previous: previous)
    }

    private func toggleCheckbox(at box: Int, previous: Range<Int>) {
        guard box < text.characters.count, previous.upperBound <= text.characters.count else { return }
        var updated = text
        let start = updated.characters.index(updated.startIndex, offsetBy: box)
        let end = updated.characters.index(after: start)
        let marker = String(updated[start..<end].characters)
        guard marker == "☐" || marker == "☑" else { return }
        let attributes = updated[start..<end].runs.first?.attributes ?? AttributeContainer()
        updated.replaceSubrange(start..<end, with: AttributedString(marker == "☐" ? "☑" : "☐",
                                                                    attributes: attributes))
        text = Self.restyled(updated, bodyFont: bodyFont)
        let lower = text.characters.index(text.startIndex, offsetBy: previous.lowerBound)
        let upper = text.characters.index(text.startIndex, offsetBy: previous.upperBound)
        #if os(macOS)
        restoringCheckboxSelection = previous != selectedOffsets()
        #endif
        selection = previous.isEmpty ? AttributedTextSelection(insertionPoint: lower)
                                     : AttributedTextSelection(range: lower..<upper)
        textAtLastSelection = text
    }

    #if os(iOS)
    /// Erfasst einen echten Tipp auf das Listenzeichen, auch wenn sich der Cursor nicht bewegt.
    private struct CheckboxTapObserver: UIViewRepresentable {
        @Binding var isActive: Bool
        let toggle: (Int, Range<Int>) -> Void

        func makeCoordinator() -> Coordinator { Coordinator(isActive: $isActive, toggle: toggle) }
        func makeUIView(context: Context) -> HitLayer {
            let view = HitLayer()
            view.attach = { [weak coordinator = context.coordinator] view in coordinator?.attach(from: view) }
            return view
        }
        func updateUIView(_ view: HitLayer, context: Context) {
            context.coordinator.toggle = toggle
            DispatchQueue.main.async { context.coordinator.attach(from: view) }
        }

        /// Nur die Kästchen fangen Berührungen ab; alle anderen gehen an den Texteditor.
        final class HitLayer: UIView {
            weak var editor: UITextView?
            var attach: ((UIView) -> Void)?
            override func didMoveToWindow() { super.didMoveToWindow(); attach?(self) }
            override func layoutSubviews() { super.layoutSubviews(); attach?(self) }
            var toggle: ((Int, Range<Int>) -> Void)?
            private var pressedBox: Int?
            private var previousSelection = NSRange(location: 0, length: 0)

            override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
                guard !isHidden, alpha > 0.01, box(at: point) != nil else { return nil }
                return self
            }

            override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
                guard let editor, let touch = touches.first else { return }
                previousSelection = editor.selectedRange
                pressedBox = box(at: touch.location(in: self))
            }

            override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
                defer { pressedBox = nil }
                guard let editor, let touch = touches.first, let pressedBox,
                      box(at: touch.location(in: self)) == pressedBox,
                      let oldRange = Range(previousSelection, in: editor.text),
                      let boxIndex = Range(NSRange(location: pressedBox, length: 1), in: editor.text)?.lowerBound else { return }
                let plain = editor.text ?? ""
                let previous = plain.distance(from: plain.startIndex, to: oldRange.lowerBound)
                    ..< plain.distance(from: plain.startIndex, to: oldRange.upperBound)
                toggle?(plain.distance(from: plain.startIndex, to: boxIndex), previous)
            }

            override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
                pressedBox = nil
            }

            private func box(at point: CGPoint) -> Int? {
                guard let editor else { return nil }
                let location = convert(point, to: editor)
                guard let position = editor.closestPosition(to: location) else { return nil }
                let plain = editor.text ?? ""
                let offset = editor.offset(from: editor.beginningOfDocument, to: position)
                let ns = plain as NSString
                let line = ns.lineRange(for: NSRange(location: min(offset, ns.length), length: 0))
                let tabs = ns.substring(with: line).prefix { $0 == "\t" }.count
                let boxOffset = line.location + tabs
                guard boxOffset < ns.length,
                      ["☐", "☑"].contains(ns.substring(with: NSRange(location: boxOffset, length: 1))),
                      let start = editor.position(from: editor.beginningOfDocument, offset: boxOffset),
                      let end = editor.position(from: start, offset: 1),
                      let range = editor.textRange(from: start, to: end),
                      editor.firstRect(for: range).insetBy(dx: -3, dy: -3).contains(location) else { return nil }
                return boxOffset
            }
        }

        final class Coordinator {
            @Binding var isActive: Bool
            var toggle: (Int, Range<Int>) -> Void {
                didSet { layer?.toggle = toggle }
            }
            weak var editor: UITextView?
            private var layer: HitLayer?

            init(isActive: Binding<Bool>, toggle: @escaping (Int, Range<Int>) -> Void) {
                _isActive = isActive
                self.toggle = toggle
            }

            func attach(from view: UIView) {
                guard let window = view.window, let hitLayer = view as? HitLayer,
                      view.bounds.width > 0, view.bounds.height > 0 else { return }
                var candidates: [UITextView] = []
                func collect(_ node: UIView) {
                    if let textView = node as? UITextView { candidates.append(textView) }
                    node.subviews.forEach(collect)
                }
                collect(window)
                let found = candidates.max { first, second in
                    func overlap(_ textView: UITextView) -> CGFloat {
                        let rect = textView.convert(textView.bounds, to: view).intersection(view.bounds)
                        return rect.isNull ? 0 : rect.width * rect.height
                    }
                    return overlap(first) < overlap(second)
                }
                guard let found,
                      found.convert(found.bounds, to: view).intersects(view.bounds) else { return }
                SelectAllMenu.install(on: found)
                guard editor !== found else { return }
                hitLayer.backgroundColor = .clear
                hitLayer.editor = found
                hitLayer.toggle = toggle
                editor = found
                layer = hitLayer
                DispatchQueue.main.async { self.isActive = true }
            }
        }
    }
    #endif

    /// Hängender Einzug und Zeilenabstände: Die Absatzformatierung wird nicht in den Text geschrieben
    /// (SwiftUI überschreibt das), sondern beim Darstellen jedes Absatzes vom Textspeicher abgefragt.
    /// Danach wird die echte Texthöhe gemessen, weil der unsichtbare Spiegeltext den Einzug nicht kennt.
    @discardableResult
    private func applyHangingIndent() -> Bool {
        guard let view = Self.textView(showing: String(text.characters)) else { return false }
        ListParagraphStyler.install(on: view)
        guard let layout = view.textLayoutManager else { return false }
        layout.ensureLayout(for: layout.documentRange)
        let height = layout.usageBoundsForTextContainer.height
        if abs(height - realHeight) > 0.5 { realHeight = height }
        if let bottom = Self.caretBottom(in: view), abs(bottom - caretBottom) > 0.5 { caretBottom = bottom }
        return true
    }

    /// Unterkante des Cursors im Textfeld. Nur das Textfeld selbst kennt Einzug und Zeilenabstände.
    private static func caretBottom(in view: PlatformTextView) -> CGFloat? {
        #if os(iOS)
        return view.selectedTextRange.map { view.caretRect(for: $0.end).maxY }
        #else
        // Nicht `firstRect`: Das liefert für weggescrollte Zeilen ein leeres Rechteck.
        guard let layout = view.textLayoutManager,
              let end = layout.textSelections.first?.textRanges.last?.endLocation else { return nil }
        var bottom: CGFloat?
        layout.enumerateTextSegments(in: NSTextRange(location: end), type: .selection,
                                     options: .rangeNotRequired) { _, frame, _, _ in
            bottom = frame.maxY + view.textContainerOrigin.y
            return false
        }
        return bottom
        #endif
    }

    // Bewusst Schleifen statt `lazy.compactMap(...).first`: Letzteres wertet jede Ebene doppelt aus
    // (exponentiell in der Tiefe der Ansichtshierarchie) und fror die App ein.
    #if os(iOS)
    private static func textView(showing plain: String) -> PlatformTextView? {
        func find(_ view: UIView) -> PlatformTextView? {
            if let text = view as? UITextView, text.text == plain { return text }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            for window in scene.windows { if let found = find(window) { return found } }
        }
        return nil
    }
    #else
    private static func textView(showing plain: String) -> PlatformTextView? {
        func find(_ view: NSView) -> PlatformTextView? {
            if let text = view as? NSTextView, text.string == plain { return text }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        for window in NSApp.windows { if let content = window.contentView, let found = find(content) { return found } }
        return nil
    }
    #endif

    private func shiftIndent(by delta: Int) {
        let selected = selectedOffsets()
        let original = Self.lines(of: text)
        let first = String(text.characters).prefix(selected.lowerBound).filter { $0 == "\n" }.count
        // A selection ending at the start of the next line does not include that line.
        let end = selected.isEmpty ? selected.upperBound : selected.upperBound - 1
        let last = String(text.characters).prefix(end).filter { $0 == "\n" }.count
        var lines = original
        for index in first...last {
            let prefix = Self.prefix(of: lines[index])
            Self.setPrefix(&lines[index], tabs: max(0, prefix.tabs + delta), marker: prefix.marker)
        }
        func adjusted(_ offset: Int) -> Int {
            var oldStart = 0
            var newStart = 0
            for index in lines.indices {
                let oldLength = original[index].characters.count
                let newLength = lines[index].characters.count
                if offset <= oldStart + oldLength || index == lines.count - 1 {
                    let change = newLength - oldLength
                    return newStart + max(0, min(newLength, offset - oldStart + change))
                }
                oldStart += oldLength + 1
                newStart += newLength + 1
            }
            return newStart
        }
        let lower = adjusted(selected.lowerBound)
        let upper = adjusted(selected.upperBound)
        var joined = AttributedString()
        for (index, line) in lines.enumerated() {
            if index > 0 { joined.append(AttributedString("\n")) }
            joined.append(line)
        }
        text = Self.restyled(joined, bodyFont: bodyFont)
        let start = text.characters.index(text.startIndex, offsetBy: lower)
        let finish = text.characters.index(text.startIndex, offsetBy: upper)
        selection = selected.isEmpty ? AttributedTextSelection(insertionPoint: start)
                                     : AttributedTextSelection(range: start..<finish)
    }

    /// Verschiebt die ausgewählten Zeilen als Block und erhält ihre Formatierung und Auswahl.
    private func moveLines(by delta: Int) {
        let selected = selectedOffsets()
        let plain = String(text.characters)
        let first = plain.prefix(selected.lowerBound).filter { $0 == "\n" }.count
        let end = selected.isEmpty ? selected.upperBound : selected.upperBound - 1
        let last = plain.prefix(end).filter { $0 == "\n" }.count
        var lines = Self.lines(of: text)
        guard (delta < 0 && first > 0) || (delta > 0 && last < lines.count - 1) else { return }
        let displacement = delta < 0 ? -(lines[first - 1].characters.count + 1)
                                     : lines[last + 1].characters.count + 1
        if delta < 0 {
            let neighbor = lines.remove(at: first - 1)
            lines.insert(neighbor, at: last)
        } else {
            let neighbor = lines.remove(at: last + 1)
            lines.insert(neighbor, at: first)
        }
        var joined = AttributedString()
        for (index, line) in lines.enumerated() {
            if index > 0 { joined.append(AttributedString("\n")) }
            joined.append(line)
        }
        text = Self.restyled(joined, bodyFont: bodyFont)
        let start = text.characters.index(text.startIndex, offsetBy: selected.lowerBound + displacement)
        let finish = text.characters.index(text.startIndex,
                                           offsetBy: min(text.characters.count, selected.upperBound + displacement))
        selection = selected.isEmpty ? AttributedTextSelection(insertionPoint: start)
                                     : AttributedTextSelection(range: start..<finish)
        textAtLastSelection = text
    }

    #if os(macOS)
    private func installTabMonitor() {
        guard tabMonitor == nil else { return }
        tabMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard editing, NSApp.keyWindow?.firstResponder is NSTextView,
                  event.keyCode == 48, modifiers.isEmpty || modifiers == .shift else { return event }
            shiftIndent(by: modifiers.contains(.shift) ? -1 : 1)
            return nil
        }
    }

    private func removeTabMonitor() {
        if let tabMonitor { NSEvent.removeMonitor(tabMonitor) }
        tabMonitor = nil
    }
    #endif

    /// Listenzeichen separat färben; größere Kästchen lassen sich leichter antippen.
    private static func restyled(_ text: AttributedString, bodyFont: Font) -> AttributedString {
        var result = AttributedString()
        for (index, var line) in lines(of: text).enumerated() {
            let marker = prefix(of: line)
            if marker.marker == bullet || marker.marker == unchecked || marker.marker == checked {
                let start = line.characters.index(line.startIndex, offsetBy: marker.tabs)
                let range = start..<line.characters.index(after: start)
                if marker.marker == bullet {
                    line[range].font = Font.system(.body, weight: .black)
                } else {
                    line[range].font = Font.custom("TagwerkCheckbox-Regular", size: 17, relativeTo: .body)
                    line[range].baselineOffset = 0
                    if DesignStyle.current == .obsidian {
                        // Offen gedämpft, erledigt Akzent; Text erledigter Zeilen gedämpft statt durchgestrichen.
                        line[range].foregroundColor = marker.marker == checked ? Color.twAccentText : Color.twTextSecondary
                    } else {
                        line[range].foregroundColor = Color.twAccentText
                    }
                    // Offene Zeilen behalten die normale Eingabefarbe, auch nach Enter und erneutem Öffnen.
                    line[range.upperBound..<line.endIndex].foregroundColor =
                        marker.marker == checked ? Color.twCheckedNoteText : nil
                    // Der Cursor hinter dem Marker übernimmt die Schrift des Leerzeichens.
                    let space = range.upperBound
                    if space < line.endIndex {
                        let spaceEnd = line.characters.index(after: space)
                        line[space..<spaceEnd].font = bodyFont
                        line[space..<spaceEnd].baselineOffset = 0
                    }
                }
            }
            if index > 0 { result.append(AttributedString("\n")) }
            result.append(line)
        }
        return result
    }

    private static let bullet = "• "
    private static let unchecked = "☐ "
    fileprivate static let checked = "☑ "

    /// Einzug (Tabulatoren) und Listenzeichen am Zeilenanfang.
    fileprivate static func prefix(of line: AttributedString) -> (tabs: Int, marker: String) {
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
        if old.marker == checked && marker != checked {
            line[end..<line.endIndex].foregroundColor = nil
        }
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
        text = Self.restyled(joined, bodyFont: bodyFont)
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

    #if os(macOS)
    /// Enter in einer Listen- oder eingerückten Zeile: nächste Zeile bekommt dasselbe Zeichen
    /// (Nummer + 1). Enter in einem leeren Punkt nimmt den Punkt weg. Auf iOS macht das `SelectAllMenu`.
    private func continueList(old: AttributedString, new: AttributedString) {
        let before = Array(old.characters)
        let after = Array(new.characters)
        guard after.count == before.count + 1 else { return }
        var changed = before.indices.first { before[$0] != after[$0] } ?? before.count
        guard after[changed] == "\n" else { return }
        // Folgen Leerzeilen, ist die erste Abweichung der letzte Umbruch der Reihe. Welcher neu ist,
        // sagt der Cursor: Er steht direkt dahinter.
        let cursor = selectedOffsets().lowerBound - 1
        if cursor >= 0, cursor < changed, after[cursor..<changed].allSatisfy({ $0 == "\n" }) { changed = cursor }

        let lines = Self.lines(of: new)
        let lineIndex = after[..<changed].filter { $0 == "\n" }.count
        let previous = Self.prefix(of: lines[lineIndex])
        guard previous.tabs > 0 || !previous.marker.isEmpty else { return }

        var updated = new
        let breakIndex = updated.characters.index(updated.startIndex, offsetBy: changed)
        if lines[lineIndex].characters.count == previous.tabs + previous.marker.count {
            // Leerer Punkt: Zeichen und den neuen Umbruch entfernen.
            let lineLength = lines[lineIndex].characters.count
            let lineStart = updated.characters.index(breakIndex, offsetBy: -lineLength)
            updated.removeSubrange(lineStart..<updated.characters.index(after: breakIndex))
            text = updated
            selection = AttributedTextSelection(
                insertionPoint: text.characters.index(text.startIndex, offsetBy: changed - lineLength))
            return
        }
        let insertAt = updated.characters.index(after: breakIndex)
        let prefix = String(repeating: "\t", count: previous.tabs) + Self.nextMarker(after: previous.marker)
        updated.insert(AttributedString(prefix), at: insertAt)
        text = Self.restyled(updated, bodyFont: bodyFont)
        selection = AttributedTextSelection(
            insertionPoint: text.characters.index(text.startIndex, offsetBy: changed + 1 + prefix.count))
    }
    #endif

    /// Listenzeichen der nächsten Zeile: Nummer + 1, nach einem erledigten Kästchen ein offenes.
    fileprivate static func nextMarker(after marker: String) -> String {
        if let number = Int(marker.dropLast(2)) { return "\(number + 1). " }
        return marker == checked ? unchecked : marker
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
        _ = Self.checkboxFontRegistered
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
            text = Self.restyled(loaded, bodyFont: bodyFont)
        } else {
            text = Self.restyled(AttributedString(notes), bodyFont: bodyFont)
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

#if os(iOS)
private typealias PlatformTextView = UITextView
#else
private typealias PlatformTextView = NSTextView
#endif

#if os(iOS)
/// Ergänzt das Textmenü bei markiertem Text um „Alles auswählen“; iOS bietet das nur ohne Markierung an.
/// SwiftUI hat dafür keine Schnittstelle, deshalb sitzt dieses Objekt vor dem Delegate von SwiftUI
/// und reicht alles Übrige unverändert dorthin weiter. Setzt außerdem Listen bei Enter fort.
private final class SelectAllMenu: NSObject, UITextViewDelegate, UIEditMenuInteractionDelegate {
    private static var associationKey = 0
    private weak var original: (any UITextViewDelegate)?
    private lazy var interaction = UIEditMenuInteraction(delegate: self)

    static func install(on view: UITextView) {
        guard let original = view.delegate, !(original is SelectAllMenu) else { return }
        let menu = SelectAllMenu()
        menu.original = original
        objc_setAssociatedObject(view, &associationKey, menu, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        view.delegate = menu
    }

    /// Doppeltipp bei geschlossener Tastatur: Fährt sie hoch, verschiebt sich der Text und iOS schließt
    /// das gerade geöffnete Menü. Danach erscheint es über diese eigene Interaktion wieder; die von
    /// UITextView lässt sich von außen nicht öffnen.
    static func reopen(on view: UITextView) {
        guard let menu = view.delegate as? SelectAllMenu, view.selectedRange.length > 0 else { return }
        if menu.interaction.view == nil { view.addInteraction(menu.interaction) }
        menu.interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: .zero))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        guard let view = interaction.view as? UITextView, let range = view.selectedTextRange else { return .null }
        return view.firstRect(for: range)
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        (interaction.view as? UITextView).flatMap {
            textView($0, editMenuForTextIn: $0.selectedRange, suggestedActions: suggestedActions)
        }
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? { original }

    /// Enter in einer Listen- oder eingerückten Zeile gibt Umbruch und Listenzeichen in einem Zug ein, in
    /// einem leeren Punkt nimmt es den Punkt weg. Nicht erst nach der Änderung über `text`: Dann schreibt
    /// SwiftUI den Text zurück, und eine Taste, die genau dabei kommt, bringt TextKit zum Absturz.
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        let storage = textView.textStorage
        let start = (storage.string as NSString).lineRange(for: NSRange(location: range.location, length: 0)).location
        let line = NSRange(location: start, length: range.location - start)
        let (tabs, marker) = NotesEditor.prefix(of: AttributedString((storage.string as NSString).substring(with: line)))
        let prefixLength = tabs + marker.utf16.count
        guard text == "\n", range.length == 0, prefixLength > 0 else {
            return original?.textView?(textView, shouldChangeTextIn: range, replacementText: text) ?? true
        }
        if line.length == prefixLength {
            textView.selectedRange = line
            textView.deleteBackward()
            return false
        }
        // Aussehen aus der Zeile darüber übernehmen, nach einem erledigten Kästchen in den Farben eines offenen.
        var markerStyle = storage.attributes(at: start + tabs, effectiveRange: nil)
        var style = storage.attributes(at: start + prefixLength - 1, effectiveRange: nil)
        if marker == NotesEditor.checked {
            let swiftUIColor = NSAttributedString.Key("SwiftUI.ForegroundColor")
            markerStyle[swiftUIColor] = nil
            markerStyle[.foregroundColor] = UIColor(DesignStyle.current == .obsidian ? Color.twTextSecondary : .twAccentText)
            style[swiftUIColor] = nil
            style[.foregroundColor] = UIColor.label
        }
        let next = NotesEditor.nextMarker(after: marker)
        let inserted = NSMutableAttributedString(string: "\n" + String(repeating: "\t", count: tabs) + next, attributes: style)
        inserted.setAttributes(markerStyle, range: NSRange(location: 1 + tabs, length: next.isEmpty ? 0 : 1))
        textView.insertAttributedText(inserted)
        return false
    }

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                  suggestedActions: [UIMenuElement]) -> UIMenu? {
        let menu = original?.textView?(textView, editMenuForTextIn: range, suggestedActions: suggestedActions)
        guard range.length > 0, range.length < textView.textStorage.length else { return menu }
        let selectAll = UIAction(title: "Alles auswählen", image: UIImage(systemName: Icon.selectAll)) { [weak textView] _ in
            textView?.selectAll(nil)
        }
        // Vorn, damit der Punkt am iPhone ohne Weiterblättern sichtbar ist.
        return UIMenu(children: [selectAll] + (menu?.children ?? suggestedActions))
    }
}
#endif

/// Setzt Einzug und Abstände für Listenzeilen beim Darstellen, ohne den Text zu verändern.
private final class ListParagraphStyler: NSObject, NSTextContentStorageDelegate {
    private static var associationKey = 0
    private static let tabWidth: CGFloat = 28
    private static let markers = ["• ", "☐ ", "☑ "]

    static func install(on view: PlatformTextView) {
        guard let layout = view.textLayoutManager,
              let storage = layout.textContentManager as? NSTextContentStorage,
              !(storage.delegate is ListParagraphStyler) else { return }
        let styler = ListParagraphStyler()
        storage.delegate = styler
        objc_setAssociatedObject(storage, &associationKey, styler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        // Schon gezeichnete Absätze neu aufbauen, sonst bleibt die Anzeige ohne Einzug.
        if let textStorage = storage.textStorage {
            storage.performEditingTransaction {
                // Ein Hilfsattribut setzen und wieder entfernen; `edited` direkt aufzurufen bringt
                // den Textspeicher von SwiftUI zum Absturz.
                let range = NSRange(location: 0, length: textStorage.length)
                let key = NSAttributedString.Key("twRelayout")
                textStorage.addAttribute(key, value: true, range: range)
                textStorage.removeAttribute(key, range: range)
            }
        }
        layout.invalidateLayout(for: layout.documentRange)
    }

    func textContentStorage(_ storage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
        guard let source = storage.attributedString, range.upperBound <= source.length else { return nil }
        let paragraph = NSMutableAttributedString(attributedString: source.attributedSubstring(from: range))
        let line = paragraph.string
        let tabs = line.prefix { $0 == "\t" }.count
        let rest = line.dropFirst(tabs)
        var markerLength = 0
        if let marker = Self.markers.first(where: { rest.hasPrefix($0) }) {
            markerLength = marker.utf16.count
            #if os(macOS)
            if marker == "☐ " || marker == "☑ " {
                paragraph.addAttribute(.cursor, value: NSCursor.pointingHand, range: NSRange(location: tabs, length: 1))
            }
            #endif
        } else {
            let digits = rest.prefix { $0.isNumber }
            if !digits.isEmpty, rest.dropFirst(digits.count).hasPrefix(". ") { markerLength = digits.utf16.count + 2 }
        }
        let style = NSMutableParagraphStyle()
        // Umbrochene Zeilen eng beieinander, zwischen Absätzen und Listenpunkten mehr Luft.
        style.lineSpacing = 2
        style.paragraphSpacing = 4
        style.defaultTabInterval = Self.tabWidth
        if markerLength > 0 {
            let markerRange = NSRange(location: tabs, length: markerLength)
            style.headIndent = CGFloat(tabs) * Self.tabWidth + paragraph.attributedSubstring(from: markerRange).size().width
        } else {
            style.headIndent = CGFloat(tabs) * Self.tabWidth
        }
        paragraph.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length))
        return NSTextParagraph(attributedString: paragraph)
    }
}
