import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

/// Fokus-Screen (5.12, 6.3), Abläufe wie bei Quest:
/// - Öffnen startet den Timer nicht, erst „Starten“.
/// - Die große Zahl zeigt die heute an der Aufgabe erfasste Zeit (springt nie auf 0),
///   im Pomodoro-Modus die Restzeit der Phase.
/// - „Abschließen“ bucht die Zeit, hakt ab und springt pausiert zur nächsten offenen Aufgabe.
/// - Aufbau wie Quests Fokus: Zurück-Pfeil, Quest, Titel, Uhr, Symbolknöpfe in einer Reihe: Starten/Pausieren, Abschließen, Stopp (beendet den Fokus).
/// - Bewusst ruhig: nichts steht doppelt. Ob der Timer läuft, zeigen der Knopf und die Ziffern (pausiert gedämpft).
/// - Mac: Zurück sitzt in der Fensterleiste (MacRootView), iPhone: eigene Kopfzeile oben.
///   Darunter beginnt der Inhalt direkt, damit die Notizen möglichst sichtbar bleiben.
struct FocusView: View {
    var platform: TimerHeroFont.Platform = .phone
    /// Mac: Fokus liegt als Bereich im Fenster, Zurück führt zu Start. nil = Sheet/Vollbild schließen.
    var onClose: (() -> Void)? = nil
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    /// Sichtbare Fläche und Höhe des Timer-Blocks ohne Bogen: daraus ergibt sich die Bogengröße,
    /// damit Bogen, Zeit und Knöpfe auch im kleinen Fenster ohne Scrollen sichtbar bleiben.
    @State private var viewport = CGSize(width: CGFloat.infinity, height: .infinity)
    @State private var chromeHeight: CGFloat = 0
    /// Lage des Bogens; Himmel, Horizont und Boden richten sich danach.
    @State private var arcFrame = CGRect.zero
    /// iPhone und iPad hoch: Notizen nur offen, wenn etwas darin steht. Mac und quer: ausgeklappt.
    @State private var notesExpanded: Bool
    @State private var noteEditing = false
    @State private var noteToolbar: AnyView?
    @State private var finishingTask = false

    init(platform: TimerHeroFont.Platform = .phone, onClose: (() -> Void)? = nil) {
        self.platform = platform
        self.onClose = onClose
        _notesExpanded = State(initialValue: platform == .mac)
    }

    /// Offene Aufgaben von heute (inkl. liegengebliebener) in der Reihenfolge der Heute-Liste.
    private var openToday: [TaskItem] {
        allTasks.filter { task in
            guard !task.isDone, let day = task.day else { return false }
            return day <= Day.today
        }
    }
    private var questColor: QuestColor { timer.task?.quest?.color ?? .mint }
    /// Fenster deutlich breiter als hoch und Platz für zwei Spalten: Timer links, Notizen rechts.
    private var isLandscape: Bool {
        viewport.width.isFinite && viewport.width >= TW.Size.wideLayoutMinWidth
            && viewport.width >= viewport.height * TW.Size.focusLandscapeRatio
    }
    /// iPhone und iPad im Hochformat: Beim Tippen gehört der Platz über der Tastatur den Notizen,
    /// Titel und Zeit rücken neben das X.
    private var isTypingNotes: Bool { platform == .phone && noteEditing && !isLandscape }
    private var timerColumnWidth: CGFloat {
        min(viewport.width * TW.Size.focusTimerColumnRatio, viewport.width - TW.Size.focusNotesColumnMin)
    }
    private var arcMax: CGFloat { isLandscape ? TW.Size.focusArcLandscape : TW.Size.focusArcMax }
    /// Innenabstand des Inhalts oben und unten.
    private let verticalInset = TW.Space.m
    /// Breite des Halbkreises; er ist immer halb so hoch.
    private var arcWidth: CGFloat {
        let notesHeight = isLandscape ? 0 : (notesExpanded ? TW.Size.focusNotesMin : TW.Size.tapTarget)
        let fitsHeight = viewport.height - 2 * verticalInset - chromeHeight - notesHeight
        let fitsWidth = (isLandscape ? timerColumnWidth : viewport.width) - 2 * TW.Space.l
        return min(arcMax, 2 * fitsHeight, fitsWidth).clamped(to: TW.Size.focusArcMin...arcMax)
    }
    private var heroScale: CGFloat {
        platform == .phone ? min(1.3, arcWidth / TW.Size.focusArcPhone) : min(1.1, arcWidth / TW.Size.focusArcMax)
    }
    /// Bei sehr großer Schrift gibt es keinen Bogen, nur die Ziffern.
    private var showsArc: Bool { !typeSize.isAccessibilitySize }
    private var restColor: Color? { timer.usesPomodoro && timer.phase == .rest ? .twSuccess : nil }

    var body: some View {
        ZStack {
            if let task = timer.task {
                content(task)
            } else {
                EmptyStateView(symbol: Icon.done, title: openToday.isEmpty ? "Alles erledigt" : "Aufgabe erledigt",
                               message: openToday.isEmpty ? "Für heute ist nichts mehr offen."
                                                          : "Heute noch offen: \(openToday.count)",
                               titleFont: .twFocusTitle, messageFont: .twFocusMeta)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        // Sonst legt macOS über jede Scroll-Spalte eine eigene Leiste, die beim Überfahren mit der Maus aufhellt.
        .scrollEdgeEffectHidden(true, for: .top)
        #endif
        // Notizen laufen beim Scrollen unter der Kopfzeile aus, statt durch ihren Text zu scheinen.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: verticalInset)
                Color.black
            }
            .ignoresSafeArea(edges: [.horizontal, .bottom])
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            #if os(iOS)
            // iPad-Fenster: rückt neben die Fensterknöpfe des Systems, die sonst über dem X liegen.
            topBar.containerCornerOffset(UIDevice.current.userInterfaceIdiom == .pad ? .leading : [], sizeToFit: true)
            #else
            if onClose == nil { topBar }
            #endif
        }
        .background {
            if let task = timer.task, showsArc, !isTypingNotes, arcFrame.width > 0 {
                TimelineView(.periodic(from: tickStart, by: 1)) { context in
                    FocusHorizonBackground(arc: arcFrame, progress: progress(task, at: context.date), restColor: restColor)
                }
            } else {
                AmbientBackground(lightOverride: restColor)
            }
        }
        .coordinateSpace(.named(FocusHorizon.space))
        .sensoryFeedback(.success, trigger: timer.phaseChanges)
        .sensoryFeedback(.success, trigger: finishingTask) { _, new in new }
        .onAppear {
            if timer.task == nil, let first = openToday.first { timer.select(first) }
        }
        // Fokus anderswo beendet (anderes Gerät, Live-Aktivität, Notch): schließen wie beim Stopp-Knopf hier.
        .onChange(of: timer.wasStopped) { _, stopped in
            if stopped { close() }
        }
        #if os(iOS)
        // Beim Tippen soll Herunterziehen die Tastatur schließen, nicht den ganzen Fokus.
        .interactiveDismissDisabled(isTypingNotes)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    /// Oben links schließen (iPhone: Sheet, auch per Runterwischen; iPad: ganzes Fenster).
    private var topBar: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: Icon.close)
                    .font(.body.weight(.semibold))
                    .frame(width: TW.Size.focusHeader, height: TW.Size.focusHeader)
                    .contentShape(Circle())
            }
            .twPlainButtonStyle(in: Circle())
            .twGlass(in: Circle(), interactive: true)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Fokus schließen")
            if isTypingNotes, let task = timer.task {
                typingHeader(task)
            } else {
                Spacer()
            }
        }
        .padding(TW.Space.m)
        .animation(reduceMotion ? nil : TW.Motion.quick, value: isTypingNotes)
    }

    /// Titel und laufende Zeit in einer Zeile, solange der Timer-Block den Notizen Platz macht.
    private func typingHeader(_ task: TaskItem) -> some View {
        HStack(spacing: TW.Space.s) {
            Text(task.title)
                .font(.twFocusLabel)
                .foregroundStyle(Color.twTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            TimelineView(.periodic(from: tickStart, by: 1)) { context in
                Text(timer.usesPomodoro ? TWFormat.countdown(timer.remaining(at: context.date))
                                        : TWFormat.stopwatch(timer.elapsedToday(at: context.date)))
                    .font(.twFocusLabel)
                    .monospacedDigit()
                    .foregroundStyle(Color.twTextPrimary.opacity(timer.isRunning ? 1 : 0.55))
            }
        }
        .lineLimit(1)
        .padding(.leading, TW.Space.xs)
        .accessibilityElement(children: .combine)
    }

    /// Quest als leise Zeile: Farbpunkt und Name, ohne Kapsel.
    @ViewBuilder
    private func questLabel(_ task: TaskItem) -> some View {
        if let quest = task.quest {
            HStack(spacing: TW.Space.dot) {
                Circle().fill(quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(task.deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name)
                    .font(.twFocusMeta)
                    .lineLimit(1)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Vision: \(quest.name)")
        }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func content(_ task: TaskItem) -> some View {
        HStack(spacing: 0) {
        if isLandscape {
            // Scrollt nur, wenn der Block nicht in die Höhe passt (kleines Fenster, große Schrift).
            ScrollView {
                timerBlock(task, landscape: true)
                    .padding(.horizontal, TW.Space.l)
                    .padding(.vertical, verticalInset)
                    .frame(maxWidth: .infinity, minHeight: viewport.height)
                    #if os(macOS)
                    .background(SubtleScroller())
                    #endif
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: timerColumnWidth)
            .ignoresSafeArea(.keyboard)
        }
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: TW.Space.focusStack) {
                if !isLandscape && !isTypingNotes {
                    // Eingeklappte Notizen liegen unten, der Timer schwebt darüber.
                    if !notesExpanded { Spacer(minLength: 0) }
                    timerBlock(task, landscape: false)
                    if !notesExpanded {
                        Spacer(minLength: 0)
                        Spacer(minLength: 0)
                    }
                }

                // Der Bogen lässt Platz für den Anfang der Notizen; der Rest ist scrollbar.
                NotesEditor(notes: Bindable(task).notes, format: Bindable(task).notesFormat,
                            isExpanded: $notesExpanded, focusCard: true,
                            fillsHeight: isLandscape || (notesExpanded && !isTypingNotes),
                            onEditingChange: { isEditing in
                                noteEditing = isEditing
                                if isEditing {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                        proxy.scrollTo("notesCaret", anchor: NotesEditor.caretAnchor)
                                    }
                                }
                            },
                            onCaretChange: {
                                if noteEditing {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                        proxy.scrollTo("notesCaret", anchor: NotesEditor.caretAnchor)
                                    }
                                }
                            },
                            onToolbarChange: { noteToolbar = $0 })
                    .id(task.persistentModelID)
                    .frame(maxWidth: isLandscape ? .infinity : TW.Size.focusArcMax)
                    .onAppear { TheoSync.shared.beginNoteEditing(task.uid) }
                    .onDisappear {
                        TheoSync.shared.endNoteEditing(task.uid)
                        noteEditing = false
                    }
            }
            .padding(.horizontal, TW.Space.l)
            .padding(.vertical, verticalInset)
            #if os(iOS)
            .padding(.bottom, noteEditing ? TW.Size.tapTarget : 0)
            #endif
            .frame(maxWidth: .infinity, minHeight: isTypingNotes ? nil : viewport.height, alignment: .top)
            .animation(reduceMotion ? nil : TW.Motion.quick, value: isTypingNotes)
            #if os(macOS)
            .background(SubtleScroller())
            #endif
        }
        .scrollDismissesKeyboard(.interactively)
        #if os(iOS)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if noteEditing { noteToolbar }
        }
        #endif
        }
        }
        // Ohne Tastatur gemessen, damit der Bogen beim Tippen nicht schrumpft.
        .background {
            Color.clear
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        }
        // Im Querformat haben die Notizen eine eigene Spalte und sind deshalb offen; beim Tippen bleiben sie es auch nach dem Drehen.
        .onChange(of: isLandscape) { _, _ in notesExpanded = opensNotes(task) || noteEditing }
        .onChange(of: task.persistentModelID, initial: true) { notesExpanded = opensNotes(task) }
    }

    private func opensNotes(_ task: TaskItem) -> Bool {
        isLandscape || platform == .mac || !task.notes.isEmpty
    }

    /// Titel, Quest, Uhr mit Bogen und Knöpfe: im Hochformat über den Notizen, im Querformat links daneben.
    private func timerBlock(_ task: TaskItem, landscape: Bool) -> some View {
        VStack(spacing: TW.Space.focusStack) {
            VStack(spacing: TW.Space.xs) {
                Text(task.title)
                    .font(.twFocusTitle)
                    .multilineTextAlignment(.center)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .foregroundStyle(Color.twTextPrimary)
                questLabel(task)
            }

            TimelineView(.periodic(from: tickStart, by: 1)) { context in
                clock(task, at: context.date, landscape: landscape)
            }

            if timer.usesPomodoro {
                PomodoroDots(done: timer.phase == .rest ? timer.round : timer.round - 1,
                             current: timer.round, total: timer.rounds, color: questColor)
            }

            controls(task)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            chromeHeight = height - (showsArc ? arcWidth / 2 : 0)
        }
    }

    private func progress(_ task: TaskItem, at date: Date) -> Double {
        timer.usesPomodoro ? timer.phaseProgress(at: date).clamped(to: 0...1)
            : FocusHorizon.progress(elapsed: timer.elapsedToday(at: date), target: TimeInterval(task.estimatedMinutes * 60))
    }

    /// Takt knapp nach jeder vollen Sekunde der Uhr, damit sie in derselben Sekunde springt
    /// wie der Timer in der Liste und in Vorssaints Insel.
    private var tickStart: Date {
        if timer.usesPomodoro, let end = timer.phaseEnd { return end.addingTimeInterval(0.01) }
        if let start = timer.segmentStart, let task = timer.task {
            return start.addingTimeInterval(0.01 - task.trackedToday)
        }
        return .now
    }

    @ViewBuilder
    private func clock(_ task: TaskItem, at date: Date, landscape: Bool) -> some View {
        let pomodoro = timer.usesPomodoro
        let seconds = pomodoro ? timer.remaining(at: date) : timer.elapsedToday(at: date)
        let target = TimeInterval(task.estimatedMinutes * 60)
        let info = caption(pomodoro: pomodoro, target: target)

        ZStack(alignment: .bottom) {
            if showsArc {
                FocusHorizonArc(progress: progress(task, at: date), width: arcWidth, restColor: restColor)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FocusHorizon.space)) } action: { frame in
                        // Beim Drehen meldet sich der verschwindende Timer-Block noch einmal; nur der sichtbare zählt.
                        if landscape == isLandscape { arcFrame = frame }
                    }
            }
            VStack(spacing: TW.Space.xs) {
                Text(pomodoro ? TWFormat.countdown(seconds) : TWFormat.stopwatch(seconds))
                    .twTimerHero(platform, scale: showsArc ? heroScale : 1)
                    .foregroundStyle(Color.twTextPrimary.opacity(timer.isRunning ? 1 : 0.55))
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: pomodoro))
                    .animation(reduceMotion ? nil : TW.Motion.quick, value: Int(seconds))
                if let info {
                    Text(info)
                        .font(.twFocusMeta)
                        .foregroundStyle(Color.twTextSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: showsArc ? arcWidth * TW.Size.focusArcTextRatio : nil)
            .padding(.bottom, showsArc ? arcWidth * (info == nil ? 0.11 : 0.07) : 0)
        }
        .frame(height: showsArc ? arcWidth / 2 : nil)
        .padding(.bottom, showsArc ? TW.Space.l : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pomodoro
            ? "\(Int(seconds) / 60) Minuten \(Int(seconds) % 60) Sekunden verbleibend"
            : "Heute \(Int(seconds) / 60) Minuten an dieser Aufgabe")
    }

    /// Pomodoro: Phase (die Runde zeigen die Punkte), sonst die geplante Dauer; ohne Ziel nichts.
    private func caption(pomodoro: Bool, target: TimeInterval) -> String? {
        if pomodoro { return timer.phase == .rest ? "Pause" : "Fokus" }
        return target > 0 ? "\(TWFormat.duration(target)) geplant" : nil
    }

    /// Eine Reihe runder Symbolknöpfe: Starten/Pausieren (Akzent, solange pausiert), Abschließen, Stopp.
    /// Im Pomodoro-Modus zusätzlich „Überspringen“ für die nächste Phase.
    @ViewBuilder
    private func controls(_ task: TaskItem) -> some View {
        if DesignStyle.current == .obsidian { obsidianControls(task) } else { classicControls(task) }
    }

    /// Obsidian: Stopp links, Pause/Weiter groß und gefüllt in der Mitte (einzige getönte Aktion), Abschließen rechts.
    private func obsidianControls(_ task: TaskItem) -> some View {
        let toggleTitle = timer.isRunning ? "Pausieren" : (timer.elapsedToday() > 0 ? "Fortsetzen" : "Starten")
        return GlassEffectContainer(spacing: 26) {
            HStack(spacing: 26) {
                obsidianCircle("Fokus beenden", systemImage: "stop.fill", size: 56, action: stop)

                Button(action: timer.togglePause) {
                    Image(systemName: timer.isRunning ? Icon.pause : Icon.play)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: 72, height: 72)
                        .background(Circle().fill(Color.twAccent))
                        .contentShape(Circle())
                }
                .twPlainButtonStyle(in: Circle())
                .accessibilityLabel(toggleTitle)
                .help(toggleTitle)

                obsidianCircle("Abschließen", systemImage: Icon.done, size: 56, completing: finishingTask) { complete(task) }
                    .keyboardShortcut(noteEditing ? nil : KeyboardShortcut(.return, modifiers: .command))

                if timer.usesPomodoro {
                    obsidianCircle("Phase überspringen", systemImage: Icon.skip, size: 56) { timer.skip() }
                }
            }
        }
    }

    private func obsidianCircle(_ title: String, systemImage: String, size: CGFloat, completing: Bool = false,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .opacity(completing ? 0 : 1)
                .overlay { if completing { CompletionMark(color: questColor.color).frame(width: TW.Size.check, height: TW.Size.check) } }
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .twPlainButtonStyle(in: Circle())
        .twGlass(in: Circle(), interactive: true)
        .accessibilityLabel(title)
        .help(title)
    }

    private func classicControls(_ task: TaskItem) -> some View {
        let paused = !timer.isRunning
        let toggleTitle = timer.isRunning ? "Pausieren" : (timer.elapsedToday() > 0 ? "Fortsetzen" : "Starten")
        return GlassEffectContainer(spacing: TW.Space.s) {
            HStack(spacing: TW.Space.m) {
                controlButton(toggleTitle, systemImage: timer.isRunning ? Icon.pause : Icon.play,
                              tint: paused ? Color.twAccent : nil, action: timer.togglePause)
                    .foregroundStyle(paused ? Color.twOnAccent : Color.twTextPrimary)

                controlButton("Abschließen", systemImage: Icon.done, completing: finishingTask) { complete(task) }
                    .keyboardShortcut(noteEditing ? nil : KeyboardShortcut(.return, modifiers: .command))

                controlButton("Fokus beenden", systemImage: Icon.stop, action: stop)

                if timer.usesPomodoro {
                    controlButton("Phase überspringen", systemImage: Icon.skip) { timer.skip() }
                }
            }
        }
    }

    private func controlButton(_ title: String, systemImage: String, tint: Color? = nil, completing: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .opacity(completing ? 0 : 1)
                .overlay { if completing { CompletionMark(color: questColor.color).frame(width: TW.Size.check, height: TW.Size.check) } }
                .frame(width: TW.Size.focusControl, height: TW.Size.focusControl)
                .contentShape(Circle())
        }
        .twPlainButtonStyle(in: Circle())
        .twGlass(in: Circle(), tint: tint, interactive: true)
        .accessibilityLabel(title)
        .help(title)
    }

    /// Stopp: Zeit buchen, keine Aufgabe mehr im Fokus, zurück zur vorherigen Ansicht.
    private func stop() {
        close()
        timer.clear()
    }

    private func nextTask(after task: TaskItem) -> TaskItem? {
        let others = openToday
        guard let index = others.firstIndex(where: { $0.persistentModelID == task.persistentModelID }) else {
            return others.first
        }
        let rest = others[(index + 1)...] + others[..<index]
        return rest.first
    }

    private func complete(_ task: TaskItem) {
        guard !finishingTask else { return }
        CompletionSound.play()
        finishingTask = true
        let next = nextTask(after: task)
        let delay = reduceMotion ? 0 : TW.Motion.completionDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if !task.isDone { TaskActions.toggleDone(task, timer: timer, toasts: toasts, next: next) }
            finishingTask = false
        }
    }
}

#if os(macOS)
/// Mit Maus zeigt macOS dauerhaft einen hellen Scrollbalken; SwiftUI kann ihn nicht einfärben, deshalb hier abgeschwächt.
private struct SubtleScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) { view.dim() }

    final class Finder: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            dim()
        }

        func dim() { enclosingScrollView?.verticalScroller?.alphaValue = 0.3 }
    }
}
#endif
