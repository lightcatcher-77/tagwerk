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
struct FocusView: View {
    var platform: TimerHeroFont.Platform = .phone
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @Query private var entries: [TimeEntry]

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
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: Icon.close)
                    .font(.body.weight(.semibold))
                    .frame(width: TW.Size.focusHeader, height: TW.Size.focusHeader)
            }
            .buttonStyle(.plain)
            .twGlass(in: Circle(), interactive: true)
            .keyboardShortcut(.cancelAction)
            .padding(TW.Space.m)
            .accessibilityLabel("Schließen")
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

    private func content(_ task: TaskItem) -> some View {
        ScrollView {
            VStack(spacing: TW.Space.focusStack) {
                if let quest = task.quest {
                    let label = task.deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name
                    QuestChip(name: label, color: quest.color, size: .large, onGlass: true)
                }
                Text(task.title)
                    .font(.twFocusTitle)
                    .multilineTextAlignment(.center)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    clock(task, at: context.date)
                }

                if timer.usesPomodoro {
                    PomodoroDots(done: timer.phase == .rest ? timer.round : timer.round - 1,
                                 current: timer.round, total: timer.rounds, color: questColor)
                }

                controls(task)

                FocusNotes(task: task)
                    .frame(maxWidth: TW.Size.focusRingMac)

                Text("Heute \(TWFormat.duration(trackedToday)) erfasst · \(openToday.count) offen")
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
            }
            .padding(TW.Space.l)
            .padding(.top, TW.Space.xxl)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func clock(_ task: TaskItem, at date: Date) -> some View {
        let ringSize = platform == .phone ? TW.Size.focusRingPhone : TW.Size.focusRingMac
        let pomodoro = timer.usesPomodoro
        let seconds = pomodoro ? timer.remaining(at: date) : timer.elapsedToday(at: date)
        let target = TimeInterval(task.estimatedMinutes * 60)
        let progress: Double? = pomodoro ? timer.phaseProgress(at: date) : (target > 0 ? seconds / target : nil)
        let ringColor: Color = pomodoro && timer.phase == .rest ? .twSuccess : questColor.color

        ZStack {
            if let progress, !typeSize.isAccessibilitySize {
                ProgressRingTW(value: progress, color: ringColor, size: ringSize)
            }
            VStack(spacing: TW.Space.xs) {
                Text(TWFormat.countdown(seconds))
                    .twTimerHero(platform)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: pomodoro))
                    .animation(reduceMotion ? nil : TW.Motion.quick, value: Int(seconds))
                Text(caption(task, pomodoro: pomodoro, target: target))
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
            }
        }
        .frame(minHeight: progress == nil ? nil : ringSize)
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

    private func controls(_ task: TaskItem) -> some View {
        GlassEffectContainer(spacing: TW.Space.focusControls) {
            HStack(spacing: TW.Space.focusControls) {
                Button { complete(task) } label: {
                    Image(systemName: Icon.done)
                        .font(.title3.weight(.semibold))
                        .frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), interactive: true, clear: true)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityLabel("Abschließen")

                Button(action: timer.togglePause) {
                    Image(systemName: timer.isRunning ? Icon.pause : Icon.play)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: TW.Size.focusPrimary, height: TW.Size.focusPrimary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), tint: .twAccent, interactive: true)
                .accessibilityLabel(timer.isRunning ? "Pausieren" : (timer.elapsedToday() > 0 ? "Fortsetzen" : "Starten"))

                Button { skip(task) } label: {
                    Image(systemName: Icon.skip)
                        .font(.title3)
                        .frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), interactive: true, clear: true)
                .disabled(!timer.usesPomodoro && nextTask(after: task) == nil)
                .accessibilityLabel(timer.usesPomodoro ? "Phase überspringen" : "Nächste Aufgabe")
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

    private func skip(_ task: TaskItem) {
        if timer.usesPomodoro {
            timer.skip()
        } else if let next = nextTask(after: task) {
            timer.select(next)
        }
    }
}

/// Notiz zur Aufgabe unter dem Timer (solide Mulde, kein Glas).
private struct FocusNotes: View {
    @Bindable var task: TaskItem
    var body: some View {
        TextField("Notizen", text: $task.notes, axis: .vertical)
            .font(.twBody)
            .lineLimit(3...10)
            .textFieldStyle(.plain)
            .padding(TW.Space.m)
            .background(Color.twTextPrimary.opacity(0.07), in: RoundedRectangle.tw(TW.Radius.field))
    }
}
