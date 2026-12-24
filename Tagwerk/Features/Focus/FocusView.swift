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
/// - Aufbau wie Quests Fokus: Zurück-Pfeil, „Fokus · Quest“, Status „Läuft / Pausiert“,
///   Symbolknöpfe in einer Reihe: Starten/Pausieren, Abschließen, Stopp (beendet den Fokus).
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
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var entries: [TimeEntry]
    /// Sichtbare Fläche und Höhe des Timer-Blocks ohne Ring: daraus ergibt sich die Ringgröße,
    /// damit Ring, Zeit und Knöpfe auch im kleinen Fenster ohne Scrollen sichtbar bleiben.
    @State private var viewport = CGSize(width: CGFloat.infinity, height: .infinity)
    @State private var chromeHeight: CGFloat = 0
    /// iPhone: Notizen eingeklappt, damit der Ring groß sein kann. Mac: ausgeklappt.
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
    private var trackedToday: TimeInterval {
        entries.filter { $0.start >= Day.today }.reduce(0) { $0 + $1.duration }
    }
    /// Fenster deutlich breiter als hoch und Platz für zwei Spalten: Timer links, Notizen rechts.
    private var isLandscape: Bool {
        viewport.width.isFinite && viewport.width >= TW.Size.wideLayoutMinWidth
            && viewport.width >= viewport.height * TW.Size.focusLandscapeRatio
    }
    private var timerColumnWidth: CGFloat { viewport.width * TW.Size.focusTimerColumnRatio }
    private var ringBase: CGFloat { platform == .phone ? TW.Size.focusRingPhone : TW.Size.focusRingMac }
    private var ringMax: CGFloat { isLandscape ? TW.Size.focusRingLandscape : ringBase }
    /// Innenabstand des Inhalts oben und unten.
    private let verticalInset = TW.Space.m
    private var ringSize: CGFloat {
        let notesHeight = isLandscape ? 0 : (notesExpanded ? TW.Size.focusNotesMin : TW.Size.tapTarget)
        let fitsHeight = viewport.height - 2 * verticalInset - chromeHeight - notesHeight
        let fitsWidth = (isLandscape ? timerColumnWidth : viewport.width) - 2 * TW.Space.l
        return min(ringMax, fitsHeight, fitsWidth).clamped(to: TW.Size.focusRingMin...ringMax)
    }

    var body: some View {
        ZStack {
            if let task = timer.task {
                content(task)
            } else {
                EmptyStateView(symbol: Icon.done, title: "Alles erledigt",
                               message: "Für heute ist nichts mehr offen.",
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
        .background(AmbientBackground(lightOverride: timer.usesPomodoro && timer.phase == .rest ? Color.twSuccess : nil))
        .sensoryFeedback(.success, trigger: timer.phaseChanges)
        .sensoryFeedback(.success, trigger: finishingTask) { _, new in new }
        .onAppear {
            if timer.task == nil, let first = openToday.first { timer.select(first) }
        }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    /// Oben links schließen (iPhone: Sheet, auch per Runterwischen; iPad: ganzes Fenster), oben rechts „● Fokus · Questname“ wie bei Quest.
    private var topBar: some View {
        if DesignStyle.current == .obsidian { return AnyView(obsidianTopBar) }
        return AnyView(classicTopBar)
    }

    /// Obsidian: Schließen links, „Fokus · Quest“ in der Mitte, Notizen ein-/ausklappen rechts.
    private var obsidianTopBar: some View {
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
            Spacer()
            Text(timer.task?.quest.map { "Fokus · \($0.name)" } ?? "Fokus")
                .font(.twFocusMeta)
                .lineLimit(1)
                .foregroundStyle(Color.twTextSecondary)
            Spacer()
            Button {
                noteEditing = false
                withAnimation(TW.Motion.quick) { notesExpanded.toggle() }
            } label: {
                Image(systemName: "note.text")
                    .font(.body.weight(.semibold))
                    .frame(width: TW.Size.focusHeader, height: TW.Size.focusHeader)
                    .contentShape(Circle())
            }
            .twPlainButtonStyle(in: Circle())
            .twGlass(in: Circle(), interactive: true)
            .accessibilityLabel(notesExpanded ? "Notizen einklappen" : "Notizen ausklappen")
        }
        .padding(TW.Space.m)
    }

    private var classicTopBar: some View {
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
            Spacer()
            if let quest = timer.task?.quest {
                HStack(spacing: TW.Space.dot) {
                    Circle().fill(quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                    Text("Fokus · \(quest.name)").lineLimit(1)
                }
                .font(.twFocusMeta)
                .foregroundStyle(Color.twTextSecondary)
            }
        }
        .padding(TW.Space.m)
    }

    @ViewBuilder
    private func questChip(_ task: TaskItem, onGlass: Bool) -> some View {
        if let quest = task.quest {
            let label = task.deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name
            QuestChip(name: label, color: quest.color, size: .large, onGlass: onGlass)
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
                timerBlock(task)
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
                if !isLandscape { timerBlock(task) }

                // Der Ring lässt Platz für den Anfang der Notizen; der Rest ist scrollbar.
                NotesEditor(notes: Bindable(task).notes, format: Bindable(task).notesFormat,
                            isExpanded: $notesExpanded, focusCard: true, fillsHeight: isLandscape,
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
                    .frame(maxWidth: isLandscape ? .infinity : TW.Size.focusRingMac)
                    .onAppear { TheoSync.shared.beginNoteEditing(task.uid) }
                    .onDisappear { TheoSync.shared.endNoteEditing(task.uid) }

                Text("Heute \(TWFormat.duration(trackedToday)) erfasst · \(openToday.count) offen")
                    .font(.twFocusMeta)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .padding(.horizontal, TW.Space.l)
            .padding(.vertical, verticalInset)
            #if os(iOS)
            .padding(.bottom, noteEditing ? TW.Size.tapTarget : 0)
            #endif
            .frame(maxWidth: .infinity, minHeight: isLandscape ? viewport.height : nil, alignment: .top)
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
        // Ohne Tastatur gemessen, damit der Ring beim Tippen nicht schrumpft.
        .background {
            Color.clear
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        }
        // Im Querformat haben die Notizen eine eigene Spalte und sind deshalb offen; beim Tippen bleiben sie es auch nach dem Drehen.
        .onChange(of: isLandscape) { _, landscape in notesExpanded = landscape || platform == .mac || noteEditing }
    }

    /// Quest, Titel, Uhr mit Ring, Status und Knöpfe: im Hochformat über den Notizen, im Querformat links daneben.
    private func timerBlock(_ task: TaskItem) -> some View {
        VStack(spacing: TW.Space.focusStack) {
            if DesignStyle.current == .obsidian {
                // Titel zuerst, darunter der Quest-Chip (Abstand 10 pt); ab großen Schriftgrößen umbrechen.
                VStack(spacing: 10) {
                    Text(task.title)
                        .font(.twFocusTitle)
                        .multilineTextAlignment(.center)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .foregroundStyle(Color.twTextPrimary)
                    questChip(task, onGlass: false)
                }
            } else {
                questChip(task, onGlass: true)
                Text(task.title)
                    .font(.twFocusTitle)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            TimelineView(.periodic(from: tickStart, by: 1)) { context in
                clock(task, at: context.date)
            }

            Text(timer.isRunning ? "Läuft" : (timer.elapsedToday() > 0 ? "Pausiert" : "Bereit"))
                .font(.twFocusMeta)
                .foregroundStyle(timer.isRunning ? Color.twTextSecondary : Color.twWarning)

            if timer.usesPomodoro {
                PomodoroDots(done: timer.phase == .rest ? timer.round : timer.round - 1,
                             current: timer.round, total: timer.rounds, color: questColor)
            }

            controls(task)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            chromeHeight = height - (hasRing(task) ? ringSize : 0)
        }
    }

    /// Ring nur mit Ziel (geplante Dauer oder Pomodoro); ohne Ring nimmt die Uhr keine Ringhöhe ein.
    private func hasRing(_ task: TaskItem) -> Bool {
        (timer.usesPomodoro || task.estimatedMinutes > 0) && !typeSize.isAccessibilitySize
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
    private func clock(_ task: TaskItem, at date: Date) -> some View {
        let pomodoro = timer.usesPomodoro
        let seconds = pomodoro ? timer.remaining(at: date) : timer.elapsedToday(at: date)
        let target = TimeInterval(task.estimatedMinutes * 60)
        let progress: Double? = pomodoro ? timer.phaseProgress(at: date) : (target > 0 ? seconds / target : nil)
        let ringColor: Color = pomodoro && timer.phase == .rest ? .twSuccess : questColor.color

        ZStack {
            if let progress, hasRing(task) {
                ProgressRingTW(value: progress, color: ringColor, size: ringSize,
                               lineWidth: 6, sunrise: !(pomodoro && timer.phase == .rest))
            }
            VStack(spacing: TW.Space.xs) {
                Text(pomodoro ? TWFormat.countdown(seconds) : TWFormat.stopwatch(seconds))
                    .twTimerHero(platform, scale: ringSize / ringBase)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: pomodoro))
                    .animation(reduceMotion ? nil : TW.Motion.quick, value: Int(seconds))
                Text(caption(task, pomodoro: pomodoro, target: target))
                    .font(.twFocusMeta)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: hasRing(task) ? ringSize * TW.Size.focusRingTextRatio : nil)
        }
        .frame(height: hasRing(task) ? ringSize : nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pomodoro
            ? "\(Int(seconds) / 60) Minuten \(Int(seconds) % 60) Sekunden verbleibend"
            : "Heute \(Int(seconds) / 60) Minuten an dieser Aufgabe")
    }

    private func caption(_ task: TaskItem, pomodoro: Bool, target: TimeInterval) -> String {
        if pomodoro {
            if DesignStyle.current == .obsidian {
                return "Von \(TWFormat.countdown(timer.phaseLength)) · Runde \(timer.round) von \(timer.rounds)"
            }
            return timer.phase == .rest ? "Pause" : "Fokus \(timer.round) von \(timer.rounds)"
        }
        return target > 0 ? "Heute · geplant \(TWFormat.duration(target))" : "Heute an dieser Aufgabe"
    }

    /// Eine Reihe runder Symbolknöpfe: Starten/Pausieren (Akzent, solange pausiert), Abschließen, Stopp.
    /// Im Pomodoro-Modus zusätzlich „Überspringen“ für die nächste Phase.
    @ViewBuilder
    private func controls(_ task: TaskItem) -> some View {
        if DesignStyle.current == .obsidian { obsidianControls(task) } else { classicControls(task) }
    }

    /// Obsidian: Stopp links, Pause/Weiter groß und gefüllt in der Mitte (einzige getönte Aktion), nächste Aufgabe rechts.
    private func obsidianControls(_ task: TaskItem) -> some View {
        let toggleTitle = timer.isRunning ? "Pausieren" : (timer.elapsedToday() > 0 ? "Fortsetzen" : "Starten")
        return GlassEffectContainer(spacing: 26) {
            HStack(spacing: 26) {
                obsidianCircle("Fokus beenden", systemImage: "stop.fill", size: 60, action: stop)

                Button(action: timer.togglePause) {
                    Image(systemName: timer.isRunning ? Icon.pause : Icon.play)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: 84, height: 84)
                        .background(Circle().fill(Color.twAccent))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: Color.twAccent.opacity(0.45), radius: 17, y: 7)
                        .contentShape(Circle())
                }
                .twPlainButtonStyle(in: Circle())
                .accessibilityLabel(toggleTitle)
                .help(toggleTitle)

                obsidianCircle("Abschließen", systemImage: "forward.end.fill", size: 60, completing: finishingTask) { complete(task) }
                    .keyboardShortcut(noteEditing ? nil : KeyboardShortcut(.return, modifiers: .command))

                if timer.usesPomodoro {
                    obsidianCircle("Phase überspringen", systemImage: Icon.skip, size: 60) { timer.skip() }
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
