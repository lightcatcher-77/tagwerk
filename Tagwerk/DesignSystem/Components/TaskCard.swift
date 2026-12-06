import SwiftUI

/// Aufgabenkarte (5.3). Solide Fläche, nie Glas.
struct TaskCard: View {
    let task: TaskItem
    var isActive = false
    var onToggleDone: () -> Void = {}
    /// Play/Pause direkt an der Karte wie bei Quest; nil = kein Knopf.
    var onToggleTimer: (() -> Void)? = nil
    var isRunning = false
    /// Zusätzliche Knöpfe rechts, z. B. „Heute“ bei überfälligen Aufgaben auf Start.
    var accessory: AnyView? = nil
    /// Mehrfachauswahl: nil = aus, sonst ob diese Karte gewählt ist (statt Abhak-Kreis und Timer-Knopf).
    var selection: Bool? = nil
    /// Geplanter Tag statt Quest-Chip (Quest-Detail: alle Aufgaben gehören zur selben Quest).
    var showsDate = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var checkColor: Color { task.quest?.color.color ?? .twTextSecondary }

    private var meta: String {
        var parts: [String] = []
        if let d = task.deliverable { parts.append(d.name) }
        if task.estimatedMinutes > 0 { parts.append(TWFormat.duration(TimeInterval(task.estimatedMinutes * 60))) }
        return parts.joined(separator: " · ")
    }

    private var showsTimerButton: Bool { onToggleTimer != nil && !task.isDone && selection == nil }

    var body: some View {
        // Großer Start/Pause-Knopf, wenn Platz ist; sonst fällt er auf den kleinen zurück.
        ViewThatFits(in: .horizontal) {
            if showsTimerButton { row(largeButton: true) }
            row(largeButton: false)
        }
        .padding(.vertical, TW.Space.cardVertical)
        .padding(.horizontal, TW.Space.m)
        .background {
            if !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1)
                // Habit: getönte Karte in der Quest-Farbe.
                if task.habit != nil { RoundedRectangle.tw(TW.Radius.card).fill(checkColor.opacity(0.16)) }
            }
        }
        .overlay {
            if isActive || selection == true {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twAccent, lineWidth: 2)
            } else if task.habit != nil && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(checkColor.opacity(0.6), lineWidth: 1.5)
            } else if contrast == .increased && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twHairline, lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.card))
    }

    private func row(largeButton: Bool) -> some View {
        HStack(alignment: .top, spacing: TW.Space.s) {
            if let selection {
                Image(systemName: selection ? Icon.selected : Icon.unselected)
                    .font(.system(size: TW.Size.check))
                    .foregroundStyle(selection ? Color.twAccent : Color.twTextSecondary)
                    .frame(width: TW.Size.check, height: TW.Size.check)
                    .accessibilityHidden(true)
            } else {
                CheckCircle(isDone: task.isDone, color: checkColor, action: onToggleDone)
                    .padding(-(TW.Size.tapTarget - TW.Size.check) / 2) // 44-pt-Trefferfläche, optisch 24 pt
            }

            VStack(alignment: .leading, spacing: TW.Space.dot) {
                Text(task.title)
                    .font(.twTask)
                    .foregroundStyle(task.isDone ? Color.twTextSecondary : Color.twTextPrimary)
                    .strikethrough(task.isDone, color: .twTextSecondary)
                metaRow
            }
            .frame(minWidth: 0, idealWidth: largeButton ? 160 : nil, maxWidth: largeButton ? .infinity : nil, alignment: .leading)
            Spacer(minLength: 0)
            if let accessory { accessory }
            if let onToggleTimer, showsTimerButton {
                let running = isActive && isRunning
                if largeButton {
                    Button(action: onToggleTimer) {
                        Image(systemName: running ? Icon.pause : Icon.play)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(isActive ? Color.twTextPrimary : Color.twTextSecondary)
                            .frame(width: TW.Size.focusControl, height: TW.Size.focusControl)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .twGlass(in: Circle(), tint: isActive ? Color.twAccent.opacity(0.35) : nil, interactive: true)
                    .frame(maxHeight: .infinity)
                    .accessibilityLabel(running ? "Pausieren" : "Timer starten")
                } else {
                    Button(action: onToggleTimer) {
                        Image(systemName: running ? Icon.pause : Icon.play)
                            .font(.twBody)
                            .foregroundStyle(isActive ? Color.twTextPrimary : Color.twTextSecondary)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -(TW.Size.tapTarget - TW.Size.chipLarge) / 2)
                    .accessibilityLabel(running ? "Pausieren" : "Timer starten")
                }
            }
        }
    }

    @ViewBuilder private var metaRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.dot))
            : AnyLayout(HStackLayout(spacing: TW.Space.xs))
        if showsDate || task.quest != nil || task.habit != nil || !meta.isEmpty || isActive {
            layout {
                if showsDate {
                    Text(TWFormat.planDay(task.day))
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                        .lineLimit(1).fixedSize()
                } else if let quest = task.quest {
                    QuestChip(name: quest.name, color: quest.color)
                }
                if task.habit != nil {
                    Image(systemName: Icon.habit)
                        .font(.twMeta.weight(.bold)).foregroundStyle(checkColor)
                        .accessibilityLabel("Habit")
                }
                if !meta.isEmpty {
                    Text(meta).font(.twMeta).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                }
                if isActive { LiveTimeCapsule() }
            }
        }
    }
}
