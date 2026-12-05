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
/// - Aufbau wie Quests Fokus: Zurück-Pfeil, „FOKUS · QUEST“, Status „LÄUFT / PAUSIERT“,
///   Textknöpfe „Pausieren / Fortsetzen“ und „Abschließen“.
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
    @Query private var entries: [TimeEntry]
    /// Sichtbare Fläche und Höhe des Timer-Blocks ohne Ring: daraus ergibt sich die Ringgröße,
    /// damit Ring, Zeit und Knöpfe auch im kleinen Fenster ohne Scrollen sichtbar bleiben.
    @State private var viewport = CGSize(width: CGFloat.infinity, height: .infinity)
    @State private var chromeHeight: CGFloat = 0
    /// iPhone: Notizen eingeklappt, damit der Ring groß sein kann. Mac: ausgeklappt.
    @State private var notesExpanded: Bool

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
    private var ringMax: CGFloat { platform == .phone ? TW.Size.focusRingPhone : TW.Size.focusRingMac }
    /// Innenabstand des Inhalts oben und unten.
    private let verticalInset = TW.Space.m
    private var ringSize: CGFloat {
        let notesHeight = notesExpanded ? TW.Size.focusNotesMin : TW.Size.tapTarget
        let fitsHeight = viewport.height - 2 * verticalInset - chromeHeight - notesHeight
        let fitsWidth = viewport.width - 2 * TW.Space.l
        return min(ringMax, fitsHeight, fitsWidth).clamped(to: TW.Size.focusRingMin...ringMax)
    }

    var body: some View {
        ZStack {
            if let task = timer.task {
                content(task)
            } else {
                EmptyStateView(symbol: Icon.done, title: "Alles erledigt",
                               message: "Für heute ist nichts mehr offen.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            if onClose == nil { topBar }
        }
        .background(AmbientBackground(primary: questColor))
        .sensoryFeedback(.success, trigger: timer.phaseChanges)
        .onAppear {
            if timer.task == nil, let first = openToday.first { timer.select(first) }
        }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    /// Oben links zurück, oben rechts „● FOKUS · QUESTNAME“ wie bei Quest.
    private var topBar: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: Icon.back)
                    .font(.body.weight(.semibold))
                    .frame(width: TW.Size.focusHeader, height: TW.Size.focusHeader)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .twGlass(in: Circle(), interactive: true)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Zurück")
            Spacer()
            if let quest = timer.task?.quest {
                HStack(spacing: TW.Space.dot) {
                    Circle().fill(quest.color.color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                    Text("FOKUS · \(quest.name.uppercased())").lineLimit(1)
                }
                .font(.twCaption)
                .tracking(1)
                .foregroundStyle(Color.twTextSecondary)
            }
        }
        .padding(TW.Space.m)
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func content(_ task: TaskItem) -> some View {
        ScrollView {
            VStack(spacing: TW.Space.focusStack) {
                VStack(spacing: TW.Space.focusStack) {
                    if let quest = task.quest {
                        let label = task.deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name
                        QuestChip(name: label, color: quest.color, size: .large, onGlass: true)
                    }
                    Text(task.title)
                        .font(.twFocusTitle)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        clock(task, at: context.date)
                    }

                    Text(timer.isRunning ? "LÄUFT" : (timer.elapsedToday() > 0 ? "PAUSIERT" : "BEREIT"))
                        .font(.twCaption)
                        .tracking(1)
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

                // Der Ring lässt Platz für den Anfang der Notizen; der Rest ist scrollbar.
                NotesEditor(task: task, isExpanded: $notesExpanded)
                    .id(task.persistentModelID)
                    .frame(maxWidth: TW.Size.focusRingMac)

                Text("Heute \(TWFormat.duration(trackedToday)) erfasst · \(openToday.count) offen")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .padding(.horizontal, TW.Space.l)
            .padding(.vertical, verticalInset)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        // Ohne Tastatur gemessen, damit der Ring beim Tippen nicht schrumpft.
        .background {
            Color.clear
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        }
    }

    /// Ring nur mit Ziel (geplante Dauer oder Pomodoro); ohne Ring nimmt die Uhr keine Ringhöhe ein.
    private func hasRing(_ task: TaskItem) -> Bool {
        (timer.usesPomodoro || task.estimatedMinutes > 0) && !typeSize.isAccessibilitySize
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
                ProgressRingTW(value: progress, color: ringColor, size: ringSize)
            }
            VStack(spacing: TW.Space.xs) {
                Text(TWFormat.countdown(seconds))
                    .twTimerHero(platform, scale: ringSize / ringMax)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: pomodoro))
                    .animation(reduceMotion ? nil : TW.Motion.quick, value: Int(seconds))
                Text(caption(task, pomodoro: pomodoro, target: target))
                    .font(.twMeta)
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
            return timer.phase == .rest ? "Pause" : "Fokus \(timer.round) von \(timer.rounds)"
        }
        return target > 0 ? "heute · geplant \(TWFormat.duration(target))" : "heute an dieser Aufgabe"
    }

    /// Wie bei Quest zwei Textknöpfe; der Primärknopf (Akzent) ist „Fortsetzen“, solange pausiert.
    /// Im Pomodoro-Modus zusätzlich „Überspringen“ für die nächste Phase.
    /// Ist das Fenster zu schmal für die Beschriftungen, zeigen die Knöpfe nur ihr Symbol.
    private func controls(_ task: TaskItem) -> some View {
        ViewThatFits(in: .horizontal) {
            controlButtons(task)
            controlButtons(task).labelStyle(.iconOnly)
        }
    }

    private func controlButtons(_ task: TaskItem) -> some View {
        let paused = !timer.isRunning
        let toggleTitle = timer.isRunning ? "Pausieren" : (timer.elapsedToday() > 0 ? "Fortsetzen" : "Starten")
        return GlassEffectContainer(spacing: TW.Space.s) {
            HStack(spacing: TW.Space.s) {
                Button(action: timer.togglePause) {
                    Label(toggleTitle, systemImage: timer.isRunning ? Icon.pause : Icon.play)
                        .font(.twTask)
                        .foregroundStyle(paused ? Color.twOnAccent : Color.twTextPrimary)
                        .padding(.horizontal, TW.Space.l)
                        .frame(height: TW.Size.tapTarget)
                }
                .buttonStyle(.plain)
                .twGlass(tint: paused ? Color.twAccent : nil, interactive: true)

                Button { complete(task) } label: {
                    Label("Abschließen", systemImage: Icon.done)
                        .font(.twTask)
                        .padding(.horizontal, TW.Space.l)
                        .frame(height: TW.Size.tapTarget)
                }
                .buttonStyle(.plain)
                .twGlass(interactive: true)
                .opacity(paused ? 0.6 : 1)
                .keyboardShortcut(.return, modifiers: .command)

                if timer.usesPomodoro {
                    Button { timer.skip() } label: {
                        Image(systemName: Icon.skip)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    }
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), interactive: true)
                    .accessibilityLabel("Phase überspringen")
                }
            }
        }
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
        TaskActions.toggleDone(task, timer: timer, toasts: toasts, next: nextTask(after: task))
    }
}
