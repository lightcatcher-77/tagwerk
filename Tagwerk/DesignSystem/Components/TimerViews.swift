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
            Text(TWFormat.stopwatch(timer.elapsedToday()))
        }
    }
}

/// Farbe des laufenden Timers: Akzent, pausiert Warnung, Pomodoro-Pause Erfolg.
extension TimerStore {
    var tint: Color {
        if isPaused { return .twWarning }
        return usesPomodoro && phase == .rest ? .twSuccess : .twAccentText
    }
}

/// Pulsierender Live-Punkt (einzige Daueranimation, 3.6).
/// Das Pulsieren übernimmt der Symbol-Effekt des Systems. Eine eigene Endlos-Animation
/// (.repeatForever) hat in der Mac-Toolbar die ganze Timer-Pille endlos hin und her bewegt.
struct LiveDot: View {
    var color: Color = .twAccent
    var size: CGFloat = TW.Size.chipDot
    var pulsing = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: Icon.liveDot)
            .resizable()
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .symbolEffect(.pulse, options: .repeating, isActive: pulsing && !reduceMotion)
            .accessibilityHidden(true)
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

/// Laufender Timer als Glas-Kapsel (5.6), unten mittig im Fenster.
struct TimerPill: View {
    var compact = false            // Mac-Toolbar
    var alignment = Alignment.center   // rechts, wenn die Ablage daneben steht
    var onOpen: () -> Void = {}
    @Environment(TimerStore.self) private var timer
    #if os(macOS)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    @State private var pauseHovered = false
    #endif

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
                    TimerText()
                        .font(.twTimerInline)
                        .fixedSize()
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
                    #if os(macOS)
                    .overlay {
                        Circle().fill(Color.twTextPrimary.opacity(pauseHovered ? 0.10 : 0))
                            .allowsHitTesting(false)
                    }
                    #endif
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .onHover { pauseHovered = $0 }
            #endif
            .accessibilityLabel(timer.isPaused ? "Fortsetzen" : "Pausieren")
        }
        .padding(.leading, compact ? TW.Space.s : TW.Space.m)
        .padding(.trailing, compact ? TW.Space.xxs : TW.Space.xs)
        .frame(height: compact ? TW.Size.pillMac : TW.Size.pillPhone)
        .twGlass(interactive: true)
        #if os(macOS)
        .overlay {
            Capsule()
                .fill(LinearGradient(colors: [Color.twTextPrimary.opacity(0.09), .clear],
                                     startPoint: .top, endPoint: .bottom))
                .opacity(hovered ? 1 : 0)
                .allowsHitTesting(false)
        }
        .contentShape(Capsule())
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : TW.Motion.quick, value: hovered)
        .animation(reduceMotion ? nil : TW.Motion.quick, value: pauseHovered)
        #endif
        .contextMenu {
            Button("Timer beenden", systemImage: Icon.stop, action: timer.clear)
        }
        .frame(maxWidth: TW.Size.pillMacWidth, alignment: alignment)
        .frame(maxWidth: .infinity, alignment: alignment)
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
