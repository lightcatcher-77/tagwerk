import SwiftUI

/// Laufende Zeit: im Pomodoro-Modus die Restzeit der Phase (zählt herunter),
/// sonst die heute an der Aufgabe erfasste Zeit (zählt hoch, springt nie auf 0).
struct TimerText: View {
    @Environment(TimerStore.self) private var timer
    var body: some View {
        if timer.usesPomodoro {
            if let end = timer.phaseEnd {
                Text(timerInterval: Date.now...max(end, Date.now), countsDown: true)
            } else {
                Text(TWFormat.countdown(timer.remaining()))
            }
        } else if let start = timer.segmentStart, let task = timer.task {
            Text(timerInterval: start.addingTimeInterval(-task.trackedToday)...Date.distantFuture, countsDown: false)
        } else {
            Text(TWFormat.countdown(timer.elapsedToday()))
        }
    }
}

/// Farbe des laufenden Timers: Akzent, pausiert Warnung, Pomodoro-Pause Erfolg.
extension TimerStore {
    var tint: Color {
        if isPaused { return .twWarning }
        return usesPomodoro && phase == .rest ? .twSuccess : .twAccent
    }
}

/// Pulsierender Live-Punkt (einzige Daueranimation, 3.6).
struct LiveDot: View {
    var color: Color = .twAccent
    var size: CGFloat = TW.Size.chipDot
    var pulsing = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        Circle().fill(color)
            .frame(width: size, height: size)
            // Animation nur auf die Deckkraft begrenzen: withAnimation(.repeatForever) hat
            // sonst auch Layout-Änderungen erfasst und die Timer-Pille endlos hin und her bewegt.
            .animation(TW.Motion.pulse) {
                $0.opacity(dim && pulsing && !reduceMotion ? TW.Motion.pulseDim : 1)
            }
            .onAppear { dim = true }
    }
}

/// Live-Kapsel in der aktiven Aufgabenkarte (5.3).
struct LiveTimeCapsule: View {
    @Environment(TimerStore.self) private var timer
    private var tint: Color { timer.tint }
    var body: some View {
        HStack(spacing: TW.Space.dot) {
            LiveDot(color: tint, size: TW.Size.liveDot, pulsing: !timer.isPaused)
            TimerText().font(.twTimerInline)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, TW.Space.s)
        .frame(height: TW.Size.liveCapsule)
        .background(tint.opacity(TW.Size.accentTint), in: Capsule())
    }
}

/// Laufender Timer als Glas-Kapsel (5.6). Unten auf dem iPhone, in der Toolbar auf dem Mac.
struct TimerPill: View {
    var compact = false            // Mac-Toolbar
    var onOpen: () -> Void = {}
    @Environment(TimerStore.self) private var timer

    private var tint: Color { timer.tint }
    private var title: String {
        timer.usesPomodoro && timer.phase == .rest ? "Pause" : (timer.task?.title ?? "")
    }

    var body: some View {
        HStack(spacing: TW.Space.s) {
            Button(action: onOpen) {
                HStack(spacing: TW.Space.s) {
                    LiveDot(color: tint, pulsing: !timer.isPaused)
                    Text(title).font(.twPillTitle).lineLimit(1)
                    Spacer(minLength: TW.Space.xxs)
                    TimerText()
                        .font(.twTimerInline)
                        .foregroundStyle(tint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Timer: \(title). Fokus öffnen")

            Button(action: timer.togglePause) {
                Image(systemName: timer.isPaused ? Icon.play : Icon.pause)
                    .font(.subheadline.weight(.bold))
                    .frame(width: compact ? TW.Size.pillButtonMac : TW.Size.pillButtonPhone,
                           height: compact ? TW.Size.pillButtonMac : TW.Size.pillButtonPhone)
                    .background(Color.twTextPrimary.opacity(TW.Size.pillButtonTint), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(timer.isPaused ? "Fortsetzen" : "Pausieren")
        }
        .padding(.leading, compact ? TW.Space.s : TW.Space.m)
        .padding(.trailing, compact ? TW.Space.xxs : TW.Space.xs)
        .frame(height: compact ? TW.Size.pillMac : TW.Size.pillPhone)
        .twGlass(interactive: true)
        .contextMenu {
            Button("Timer beenden", systemImage: Icon.stop, action: timer.clear)
        }
    }
}

/// Pomodoro-Punkte unter dem Fokus-Timer (5.12).
struct PomodoroDots: View {
    let done: Int, current: Int, total: Int
    let color: QuestColor
    var body: some View {
        HStack(spacing: TW.Space.xs) {
            ForEach(1...total, id: \.self) { i in
                Circle()
                    .fill(i <= done ? color.color : (i == current ? Color.twAccent.opacity(0.35) : Color.clear))
                    .overlay(Circle().strokeBorder(i <= done ? color.color : (i == current ? Color.twAccent : Color.twTextSecondary), lineWidth: 1.5))
                    .frame(width: TW.Size.pomodoroDot, height: TW.Size.pomodoroDot)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Runde \(current) von \(total)")
    }
}
