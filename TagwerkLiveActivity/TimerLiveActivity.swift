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
/// (immer dunkel, auch auf dem Sperrbildschirm im hellen Modus; Daniel, 25.12.).
struct TimerLiveActivity: Widget {

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            let state = context.state
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            QuestLabel(state: state)
                            PhaseLabel(state: state)
                        }
                        Text(state.title)
                            .font(.system(size: 17, weight: .semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer()
                    TimerText(state: state)
                        .font(.system(size: 40, weight: .semibold))
                        .opacity(state.pausedAt == nil ? 1 : 0.7)
                        .frame(width: 130, alignment: .trailing)
                }
                .padding(.top, 13)
                .frame(height: 88, alignment: .top)
                ControlButtons(state: state, size: 48, mainSize: 54)
                    .frame(height: 72)
            }
            .padding(.horizontal, 16)
            .foregroundStyle(Sky.ink)
            .background {
                // Himmel mit Sonne, darunter der Boden; die Kante liegt auf dem Fortschrittsbalken.
                VStack(spacing: 0) {
                    Color.clear
                        .overlay(alignment: .bottomTrailing) { Sun(radius: 20, glow: 100).offset(x: -46) }
                        .frame(height: 88)
                        .clipped()
                    LinearGradient(colors: [Sky.ground.opacity(0.34), Sky.ground.opacity(0.08)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .overlay(alignment: .top) {
                TimerProgress(state: state)
                    .padding(.horizontal, 16)
                    .frame(height: 10)
                    .offset(y: 83)
            }
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(Sky.background)
            .activitySystemActionForegroundColor(Sky.ink)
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
                        .opacity(state.pausedAt == nil ? 1 : 0.7)
                        .frame(width: 104, alignment: .trailing)   // breiter schneidet iOS an der Kamera ab
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(state.title)
                                .font(.system(size: 16, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.trailing, 64)   // Platz für die Sonne
                            TimerProgress(state: state)
                                .frame(height: 10)
                        }
                        .background(alignment: .bottomTrailing) {
                            Sun(radius: 17, glow: 37).offset(x: -26, y: -5)
                        }
                        ControlButtons(state: state, size: 44, mainSize: 48)
                            .background {
                                // Boden unter dem Horizont, läuft nach allen Seiten ins Schwarz aus.
                                LinearGradient(colors: [Sky.ground.opacity(0.2), .clear],
                                               startPoint: .top, endPoint: .bottom)
                                    .mask(LinearGradient(colors: [.clear, .black, .black, .clear],
                                                         startPoint: .leading, endPoint: .trailing))
                                    .padding(.top, -13)   // bis an den Balken
                            }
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

/// Farben des Sonnenthemas, Dunkel-Werte wie im Fokus „Horizont“.
private enum Sky {
    static let background = color(0x070C1A)
    static let ink = color(0xE6EAFB)
    static let ground = color(0x409CFF)
    static let gold = color(0xFFD54A)
    static let core = color(0xFFEBA6)
    static let accent = color(0x3F6BD6)

    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}

/// Halbe Sonne mit Schein; die Mitte ihrer Unterkante sitzt auf der unteren rechten Ecke des Ankers.
/// Nur Verläufe, kein Weichzeichner. Sie steht still: Von selbst laufen in Live-Aktivitäten nur
/// Timer-Texte und Fortschrittsbalken.
private struct Sun: View {
    let radius: CGFloat
    let glow: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(stops: [.init(color: Sky.gold.opacity(0.5), location: 0),
                                             .init(color: Sky.gold.opacity(0.27), location: 0.3),
                                             .init(color: Sky.gold.opacity(0.07), location: 0.65),
                                             .init(color: Sky.gold.opacity(0), location: 1)],
                                     center: .center, startRadius: 0, endRadius: glow))
            half(radius + 11).fill(Sky.gold.opacity(0.22))
            half(radius).fill(RadialGradient(colors: [Sky.core, Sky.gold], center: .center,
                                             startRadius: 0, endRadius: radius))
        }
        .frame(width: 2 * glow, height: 2 * glow)
        .offset(x: glow, y: glow)
        .frame(width: 0, height: 0, alignment: .bottomTrailing)
        .accessibilityHidden(true)
    }

    private func half(_ radius: CGFloat) -> some Shape {
        Circle().trim(from: 0.5, to: 1).size(width: 2 * radius, height: 2 * radius)
            .offset(x: glow - radius, y: glow - radius)
    }
}

/// Quest-Farbe aus „RRGGBB“, ohne Quest der Akzent.
private func questColor(_ state: TimerActivityAttributes.ContentState) -> Color {
    guard let raw = state.questColorHex, let hex = UInt32(raw, radix: 16) else { return accent }
    return Sky.color(hex)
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

/// Pomodoro-Phase, 13 pt, 75 % der Textfarbe.
private struct PhaseLabel: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if let phase = state.phaseLabel {
            Text(phase)
                .font(.system(size: 13, weight: .semibold))
                .opacity(0.75)
                .lineLimit(1)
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

/// Stopp, Start/Pause und Abschließen als runde Knöpfe, mittig (Design-System 5.18).
private struct ControlButtons: View {
    let state: TimerActivityAttributes.ContentState
    let size: CGFloat
    let mainSize: CGFloat

    var body: some View {
        HStack(spacing: 20) {
            button("Stoppen", symbol: "stop.fill", action: .stop)
            button(state.pausedAt == nil ? "Pausieren" : "Fortsetzen",
                   symbol: state.pausedAt == nil ? "pause.fill" : "play.fill",
                   action: .togglePause, isMain: true)
            button("Abschließen", symbol: "checkmark", action: .complete)
        }
        .frame(maxWidth: .infinity)
    }

    private func button(_ title: String, symbol: String, action: TimerControlIntent.Action,
                        isMain: Bool = false) -> some View {
        Button(intent: TimerControlIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: isMain ? 22 : 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: isMain ? mainSize : size, height: isMain ? mainSize : size)
                .background { GlassCircle(tint: isMain ? Sky.accent : nil) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Nachgebautes Glas aus Verläufen: durchscheinende Fläche, Lichtkante oben, Reflex unten.
/// Echtes Glas (glassEffect, buttonStyle(.glass)) lässt in Live-Aktivitäten den ganzen Knopf verschwinden (iOS 27.2).
private struct GlassCircle: View {
    var tint: Color?

    var body: some View {
        Circle()
            .fill(tint?.opacity(0.75) ?? .clear)
            .overlay {
                Circle().fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.10), .white.opacity(0.16)],
                                             startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.40)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing),
                                      lineWidth: 1)
            }
    }
}

/// Fortschritt bis zum Ziel in Gold, zugleich der Horizont.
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
        .tint(Sky.gold)
    }
}
