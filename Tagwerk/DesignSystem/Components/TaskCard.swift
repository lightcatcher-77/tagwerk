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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var checkColor: Color { task.quest?.color.color ?? .twTextSecondary }

    private var meta: String {
        var parts: [String] = []
        if let d = task.deliverable { parts.append(d.name) }
        if task.estimatedMinutes > 0 { parts.append(TWFormat.duration(TimeInterval(task.estimatedMinutes * 60))) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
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
            Spacer(minLength: 0)
            if let accessory { accessory }
            if let onToggleTimer, !task.isDone, selection == nil {
                Button(action: onToggleTimer) {
                    Image(systemName: isActive && isRunning ? Icon.pause : Icon.play)
                        .font(.twBody)
                        .foregroundStyle(isActive ? Color.twTextPrimary : Color.twTextSecondary)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -(TW.Size.tapTarget - TW.Size.chipLarge) / 2)
                .accessibilityLabel(isActive && isRunning ? "Pausieren" : "Timer starten")
            }
        }
        .padding(.vertical, TW.Space.cardVertical)
        .padding(.horizontal, TW.Space.m)
        .background {
            if !task.isDone { RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1) }
        }
        .overlay {
            if isActive || selection == true {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twAccent, lineWidth: 2)
            } else if contrast == .increased && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twHairline, lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.card))
    }

    @ViewBuilder private var metaRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.dot))
            : AnyLayout(HStackLayout(spacing: TW.Space.xs))
        if task.quest != nil || !meta.isEmpty || isActive {
            layout {
                if let quest = task.quest {
                    QuestChip(name: quest.name, color: quest.color)
                }
                if !meta.isEmpty {
                    Text(meta).font(.twMeta).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                }
                if isActive { LiveTimeCapsule() }
            }
        }
    }
}
