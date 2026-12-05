import ActivityKit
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
                    Spacer()
                    StatusLabel(state: state)
                }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(state.title).font(.headline).lineLimit(2)
                        TimerProgress(state: state)
                    }
                    TimerText(state: state)
                        .font(.system(size: 40, weight: .thin))
                        .frame(maxWidth: 120, alignment: .trailing)
                }
            }
            .padding(16)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        QuestLabel(state: state)
                        Text(state.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: state)
                        .font(.system(size: 34, weight: .thin))
                        .frame(maxWidth: 110, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    TimerProgress(state: state)
                }
            } compactLeading: {
                HStack(spacing: 6) {
                    if state.pausedAt == nil {
                        Circle().fill(accent).frame(width: 8, height: 8)
                    } else {
                        Image(systemName: "pause.fill").font(.system(size: 10))
                    }
                    Text("Fokus").font(.system(size: 13, weight: .semibold))
                }
            } compactTrailing: {
                TimerText(state: state)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .frame(maxWidth: 56)
            } minimal: {
                TimerProgress(state: state).progressViewStyle(.circular)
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

/// Quest mit Farbpunkt und Pomodoro-Phase, 13 pt, 65 % Weiß.
private struct QuestLabel: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 6) {
            if let name = state.questName {
                Circle().fill(questColor(state)).frame(width: 8, height: 8)
                Text(name).foregroundStyle(questColor(state))
            }
            if let phase = state.phaseLabel {
                Text(phase).foregroundStyle(.white.opacity(0.65))
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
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
private struct TimerText: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        Text(timerInterval: state.start...(state.countsDown ? state.end : .distantFuture),
             pauseTime: state.pausedAt,
             countsDown: state.countsDown)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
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
