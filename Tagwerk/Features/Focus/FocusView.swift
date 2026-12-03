import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

/// Fokus-Screen (5.12, 6.3): eine Aufgabe, Pomodoro-Ring, dünne Ziffern.
struct FocusView: View {
    var platform: TimerHeroFont.Platform = .phone
    @Environment(TimerStore.self) private var timer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var entries: [TimeEntry]

    private var questColor: QuestColor { timer.task?.quest?.color ?? .mint }
    private var ringColor: Color {
        timer.phase == .rest ? .twSuccess : (timer.task?.quest?.color.color ?? .twAccent)
    }
    private var trackedToday: TimeInterval {
        let start = Calendar.current.startOfDay(for: .now)
        return entries.filter { $0.start >= start }.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        ZStack {
            if let task = timer.task {
                content(task)
            } else {
                EmptyStateView(symbol: Icon.focus, title: "Kein Timer läuft",
                               message: "Starte einen Timer an einer Aufgabe.")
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
            .padding(TW.Space.m)
            .accessibilityLabel("Schließen")
        }
        .background(AmbientBackground(primary: questColor))
        .sensoryFeedback(.success, trigger: timer.phaseChanges)
        .onChange(of: timer.isActive) { _, active in if !active { dismiss() } }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    private func content(_ task: TaskItem) -> some View {
        VStack(spacing: TW.Space.focusStack) {
            if let quest = task.quest {
                let label = task.deliverable.map { "\(quest.name) · \($0.name)" } ?? quest.name
                QuestChip(name: label, color: quest.color, size: .large, onGlass: true)
            }
            Text(task.title)
                .font(.twFocusTitle)
                .multilineTextAlignment(.center)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = timer.remaining(at: context.date)
                ZStack {
                    if !typeSize.isAccessibilitySize {
                        ProgressRingTW(value: timer.progress(at: context.date), color: ringColor,
                                       size: platform == .phone ? TW.Size.focusRingPhone : TW.Size.focusRingMac)
                    }
                    VStack(spacing: TW.Space.xs) {
                        Text(TWFormat.countdown(remaining))
                            .twTimerHero(platform)
                            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                            .animation(reduceMotion ? nil : TW.Motion.quick, value: Int(remaining))
                        Text(timer.phase == .rest ? "Pause" : "Fokus \(timer.round) von \(timer.rounds)")
                            .font(.twMeta)
                            .foregroundStyle(Color.twTextSecondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Int(remaining) / 60) Minuten \(Int(remaining) % 60) Sekunden verbleibend")
            }

            PomodoroDots(done: timer.phase == .rest ? timer.round : timer.round - 1,
                         current: timer.round, total: timer.rounds, color: questColor)

            controls

            Text("Danach \(TWFormat.duration(timer.phase == .rest ? timer.focusLength : timer.restLength)) \(timer.phase == .rest ? "Fokus" : "Pause") · heute \(TWFormat.duration(trackedToday)) erfasst")
                .font(.twMeta)
                .foregroundStyle(Color.twTextSecondary)
        }
        .padding(TW.Space.l)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: TW.Space.focusControls) {
            HStack(spacing: TW.Space.focusControls) {
                Button(action: timer.stop) {
                    Image(systemName: Icon.stop)
                        .font(.title3)
                        .frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), interactive: true, clear: true)
                .accessibilityLabel("Stoppen")

                Button(action: timer.togglePause) {
                    Image(systemName: timer.isPaused ? Icon.play : Icon.pause)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: TW.Size.focusPrimary, height: TW.Size.focusPrimary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), tint: .twAccent, interactive: true)
                .accessibilityLabel(timer.isPaused ? "Fortsetzen" : "Pausieren")

                Button(action: timer.skip) {
                    Image(systemName: Icon.skip)
                        .font(.title3)
                        .frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary)
                }
                .buttonStyle(.plain)
                .twGlass(in: Circle(), interactive: true, clear: true)
                .accessibilityLabel("Überspringen")
            }
        }
    }
}
