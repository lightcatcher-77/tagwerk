import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct TagwerkLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        TimerLiveActivity()
    }
}

/// Laufender Timer auf dem Sperrbildschirm und in der Dynamic Island (Design-System 5.18).
/// Die App-Tokens liegen nicht in dieser Extension; die Werte stammen aus 5.18
/// (Island immer schwarz, daher die Dunkel-Werte von Akzent und Quest-Farbe).
struct TimerLiveActivity: Widget {

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            let state = context.state
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    QuestLabel(state: state)
                    PhaseLabel(state: state)
                    Spacer()
                    StatusLabel(state: state)
                }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(state.title).font(.headline).lineLimit(2)
                        TimerProgress(state: state)
                    }
                    TimerText(state: state)
                        .font(.system(size: 40, weight: .semibold))
                        .frame(width: 150, alignment: .trailing)
                }
                ControlButtons(state: state)
            }
            .padding(16)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        QuestLabel(state: state)
                        PhaseLabel(state: state)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: state)
                        .font(.system(size: 34, weight: .semibold))
                        .frame(width: 130, alignment: .trailing)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(state.title)
                            .font(.system(size: 16, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        TimerProgress(state: state)
                        ControlButtons(state: state)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                HStack(spacing: 6) {
                    if state.pausedAt == nil {
                        Circle().fill(accent).frame(width: 8, height: 8)
                    } else {
                        Image(systemName: "pause.fill").font(.system(size: 10))
                    }
                    Text(state.title)
                        .font(.system(size: 13, weight: .semibold))
                        // Passt ein Wort nicht in eine Zeile, lieber kürzen als mitten im Wort umbrechen.
                        .lineLimit(state.title.split { " -".contains($0) }.contains { $0.count > 16 } ? 1 : 2)
                        .minimumScaleFactor(0.7)
                }
            } compactTrailing: {
                TimerText(state: state)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 46, alignment: .trailing)
            } minimal: {
                TimerText(state: state, alignment: .center)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 36)
            }
        }
    }
}

/// Akzent #0A84FF (Dunkel-Wert).
private let accent = Color(red: 0x0A / 255, green: 0x84 / 255, blue: 0xFF / 255)

/// Quest-Farbe aus „RRGGBB“, ohne Quest der Akzent.
private func questColor(_ state: TimerActivityAttributes.ContentState) -> Color {
    guard let raw = state.questColorHex, let hex = UInt32(raw, radix: 16) else { return accent }
    return Color(red: Double((hex >> 16) & 0xFF) / 255,
                 green: Double((hex >> 8) & 0xFF) / 255,
                 blue: Double(hex & 0xFF) / 255)
}

/// Quest mit Farbpunkt, 13 pt.
private struct QuestLabel: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 6) {
            if let name = state.questName {
                Circle().fill(questColor(state)).frame(width: 8, height: 8)
                Text(name).foregroundStyle(questColor(state))
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
    }
}

/// Pomodoro-Phase, 13 pt, 65 % Weiß.
private struct PhaseLabel: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if let phase = state.phaseLabel {
            Text(phase)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
        }
    }
}

private struct StatusLabel: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if state.pausedAt != nil {
            Label("Pausiert", systemImage: "pause.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
        }
    }
}

/// Läuft selbst weiter (bzw. steht bei Pause), ohne dass die App aktualisieren muss.
/// Ab einer Stunde (h:mm:ss) wird die Schrift kleiner statt abgeschnitten.
private struct TimerText: View {
    let state: TimerActivityAttributes.ContentState
    var alignment = TextAlignment.trailing

    var body: some View {
        text
            .monospacedDigit()
            .multilineTextAlignment(alignment)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private var text: Text {
        // Rückwärts zeigt Text(timerInterval:pauseTime:) pausiert die verstrichene statt der restlichen Zeit.
        if state.countsDown, let pausedAt = state.pausedAt {
            let remaining = max(0, state.end.timeIntervalSince(pausedAt))
            return Text(Duration.seconds(remaining),
                        format: .time(pattern: remaining < 3600 ? .minuteSecond : .hourMinuteSecond))
        }
        return Text(timerInterval: state.start...(state.countsDown ? state.end : .distantFuture),
                    pauseTime: state.pausedAt,
                    countsDown: state.countsDown)
    }
}

/// Start/Pause, Stopp und Abschließen als runde Knöpfe (40 pt, #2A2A2C, Design-System 5.18).
private struct ControlButtons: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            button(state.pausedAt == nil ? "Pausieren" : "Fortsetzen",
                   symbol: state.pausedAt == nil ? "pause.fill" : "play.fill",
                   action: .togglePause)
            button("Stoppen", symbol: "stop.fill", action: .stop)
            Spacer()
            button("Abschließen", symbol: "checkmark", action: .complete)
        }
    }

    private func button(_ title: String, symbol: String, action: TimerControlIntent.Action) -> some View {
        Button(intent: TimerControlIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x2C / 255)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Fortschritt bis zum Ziel in Quest-Farbe.
private struct TimerProgress: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        Group {
            if let pausedAt = state.pausedAt {
                let total = state.end.timeIntervalSince(state.start)
                ProgressView(value: min(1, max(0, pausedAt.timeIntervalSince(state.start) / total)))
            } else {
                ProgressView(timerInterval: state.start...state.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .tint(questColor(state))
    }
}
