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
    /// Nächster noch laufender oder kommender Plan-Block (Heute und Plan).
    var plannedTimebox: String?
    /// Quest-Detail: Der Name steht schon im Kopf darüber.
    var hidesDeliverable = false
    /// Schmale Plan-Spalten: Startknopf erst unter dem Zeiger, damit Titel und Quest Platz haben (sonst per Tipp auf die Karte).
    var timerOnHover = false
    /// Platz für den Griff innerhalb der Karte auf Start und Plan.
    var showsDragHandle = false
    var drawsSurface = true
    /// Das Kontextmenü gehört nur zum Inhalt, nicht zur separaten Griffzone darunter.
    var contextMenuContent: AnyView? = nil
    @State private var hovered = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var checkColor: Color { task.quest?.color.color ?? .twTextSecondary }

    private var meta: String {
        var parts: [String] = []
        if let d = task.deliverable, !hidesDeliverable { parts.append(d.name) }
        if task.estimatedMinutes > 0 { parts.append(TWFormat.duration(TimeInterval(task.estimatedMinutes * 60))) }
        return parts.joined(separator: " · ")
    }

    private var showsTimerButton: Bool { onToggleTimer != nil && !task.isDone && selection == nil && (!timerOnHover || isActive) }

    var body: some View {
        // Der große Start/Pause-Knopf bleibt rechts; Zusatzaktionen rücken bei Bedarf unter die Metadaten.
        ViewThatFits(in: .horizontal) {
            if showsTimerButton { row(largeButton: true) }
            row(largeButton: false)
        }
        .padding(.vertical, TW.Space.cardVertical)
        .padding(.horizontal, TW.Space.m)
        .padding(.bottom, showsDragHandle ? TW.Space.m : 0)
        .contentShape(Rectangle())
        .modifier(TaskContextMenu(content: contextMenuContent))
        .background {
            if drawsSurface && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1).twCardLift(TW.Radius.card)
                // Habit: getönte Karte in der Quest-Farbe.
                if task.habit != nil { RoundedRectangle.tw(TW.Radius.card).fill(checkColor.opacity(0.16)) }
            }
        }
        .overlay {
            if drawsSurface {
            if isActive || selection == true {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twAccent, lineWidth: 2)
            } else if task.habit != nil && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(checkColor.opacity(0.6), lineWidth: 1.5)
            } else if contrast == .increased && !task.isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twHairline, lineWidth: 1)
            }
            }
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.card))
        .overlay(alignment: .bottomTrailing) {
            if timerOnHover, hovered, !isActive, !task.isDone, selection == nil, let onToggleTimer {
                Button(action: onToggleTimer) {
                    Image(systemName: Icon.play)
                        .font(.twBody)
                        .foregroundStyle(Color.twOnAccent)
                        .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                        .background(Color.twAccent, in: Circle())
                }
                .twPlainButtonStyle(in: Circle())
                .padding(TW.Space.xs)
                .accessibilityLabel("Timer starten")
            }
        }
        .onHover { if timerOnHover { hovered = $0 } }
    }

    private func row(largeButton: Bool) -> some View {
        HStack(alignment: .top, spacing: TW.Space.s) {
            if let selection {
                Image(systemName: selection ? Icon.selected : Icon.unselected)
                    .font(.system(size: TW.Size.check))
                    .foregroundStyle(selection ? Color.twAccent : Color.twTextSecondary)
                    .frame(width: TW.Size.check, height: TW.Size.check)
                    .twCheckboxPointer()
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
                    .fixedSize(horizontal: false, vertical: true)
                metaRow
                if let plannedTimebox {
                    Label(plannedTimebox, systemImage: Icon.week)
                        .font(.twMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .accessibilityLabel("Timebox \(plannedTimebox)")
                }
                if largeButton, let accessory { accessory }
            }
            .frame(minWidth: 0, idealWidth: largeButton ? 160 : nil, maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if !largeButton, let accessory { accessory }
            if let onToggleTimer, showsTimerButton {
                let running = isActive && isRunning
                if largeButton {
                    Button(action: onToggleTimer) {
                        Image(systemName: running ? Icon.pause : Icon.play)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(isActive ? Color.twTextPrimary : Color.twTextSecondary)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                            .contentShape(Circle())
                    }
                    .twPlainButtonStyle(in: Circle())
                    .twGlass(in: Circle(), tint: isActive ? Color.twAccent.opacity(0.35) : nil, interactive: true)
                    .accessibilityLabel(running ? "Pausieren" : "Timer starten")
                } else {
                    Button(action: onToggleTimer) {
                        Image(systemName: running ? Icon.pause : Icon.play)
                            .font(.twBody)
                            .foregroundStyle(isActive ? Color.twTextPrimary : Color.twTextSecondary)
                            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                            .contentShape(Rectangle())
                    }
                    .twPlainButtonStyle()
                    .padding(.vertical, -(TW.Size.tapTarget - TW.Size.chipLarge) / 2)
                    .accessibilityLabel(running ? "Pausieren" : "Timer starten")
                }
            }
        }
    }

    @ViewBuilder private var metaRow: some View {
        if showsDate || plannedTimebox != nil || task.quest != nil || task.habit != nil || !meta.isEmpty || isActive {
            ViewThatFits(in: .horizontal) {
                metaItems(horizontal: true)
                metaItems(horizontal: false)
            }
        }
    }

    @ViewBuilder private func metaItems(horizontal: Bool) -> some View {
        Group {
            if showsDate {
                Text(TWFormat.planDay(task.day))
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let quest = task.quest {
                QuestChip(name: quest.compactName, color: quest.color)
            }
            if task.habit != nil {
                Image(systemName: Icon.habit)
                    .font(.twMeta.weight(.bold)).foregroundStyle(checkColor)
                    .accessibilityLabel("Habit")
            }
            if !meta.isEmpty {
                Text(meta).font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isActive { LiveTimeCapsule().fixedSize() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(MetaLayout(horizontal: horizontal))
    }
}

private struct MetaLayout: ViewModifier {
    let horizontal: Bool
    func body(content: Content) -> some View {
        if horizontal {
            HStack(alignment: .center, spacing: TW.Space.xs) { content }
        } else {
            VStack(alignment: .leading, spacing: TW.Space.dot) { content }
        }
    }
}

private struct TaskContextMenu: ViewModifier {
    let content: AnyView?
    @ViewBuilder func body(content view: Content) -> some View {
        if let content { view.contextMenu { content } } else { view }
    }
}
