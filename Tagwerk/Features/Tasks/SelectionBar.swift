import SwiftUI
import SwiftData

/// Leiste der Mehrfachauswahl: Anzahl, Datum, Löschen (mit Undo-Toast) und „Fertig“.
/// Eine Glasfläche mit schlichten Knöpfen darin, damit nie Glas auf Glas liegt.
struct SelectionBar: View {
    @Query private var tasks: [TaskItem]
    @Environment(AppState.self) private var app
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.modelContext) private var context
    @State private var picking = false
    @State private var pickedDay = Day.today

    private var chosen: [TaskItem] {
        tasks.filter { app.selected.contains($0.uid) }.sorted { $0.sortIndex < $1.sortIndex }
    }

    var body: some View {
        let count = chosen.count
        ViewThatFits(in: .horizontal) {
            bar(count, iconOnly: false)
            bar(count, iconOnly: true)
        }
        .padding(.horizontal, TW.Space.m)
        .frame(height: TW.Size.toastHeight)
        .twGlass()
    }

    private func bar(_ count: Int, iconOnly: Bool) -> some View {
        HStack(spacing: TW.Space.m) {
            Text(count == 0 ? "Nichts gewählt" : "\(count) gewählt")
                .font(.twSubheadline).monospacedDigit()
                .lineLimit(1).fixedSize()
            Spacer(minLength: TW.Space.xs)
            Menu {
                Button("Heute") { move(to: Day.today) }
                Button("Morgen") { move(to: Day.adding(1)) }
                ForEach(2...7, id: \.self) { offset in
                    let day = Day.adding(offset)
                    Button(day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))) { move(to: day) }
                }
                Button("Kein Datum") { move(to: nil) }
                Divider()
                Button("Anderer Tag …", systemImage: Icon.week) { picking = true }
            } label: {
                Label("Datum", systemImage: Icon.week)
                    .labelStyle(BarLabelStyle(iconOnly: iconOnly))
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
            .disabled(count == 0)
            .popover(isPresented: $picking) {
                TWDatePopover(selection: $pickedDay, onPick: { picking = false; move(to: pickedDay) })
                    .presentationCompactAdaptation(.popover)
            }
            Button {
                TaskActions.deleteAll(chosen, context: context, timer: timer, toasts: toasts)
                app.endSelection()
            } label: {
                Label("Löschen", systemImage: Icon.delete)
                    .labelStyle(BarLabelStyle(iconOnly: iconOnly))
                    .foregroundStyle(Color.twDanger)
            }
            .twPlainButtonStyle(outset: TW.Space.xxs)
            .disabled(count == 0)
            Button("Fertig") { app.endSelection() }
                .twPlainButtonStyle(outset: TW.Space.xxs)
                .font(.twSubheadline.weight(.semibold))
                .foregroundStyle(Color.twAccentText)
                .keyboardShortcut(.cancelAction)
        }
        .font(.twSubheadline)
    }

    private func move(to day: Date?) {
        TaskActions.moveAll(chosen, to: day, toasts: toasts)
        app.endSelection()
    }
}

private struct BarLabelStyle: LabelStyle {
    let iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon.frame(minWidth: TW.Size.tapTarget, minHeight: TW.Size.tapTarget)
        } else {
            configuration.title
        }
    }
}
