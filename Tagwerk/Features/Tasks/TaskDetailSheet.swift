#if os(macOS)
import SwiftUI
import SwiftData

/// Aufgabenansicht am Mac, angelehnt an Quest: links Titel mit Abhak-Kreis und Notizen,
/// rechts schmale Spalte mit Datum, Quest, Dauer und erfasster Zeit. Änderungen gelten sofort
/// (SwiftData speichert selbst), „Gespeichert“ steht deshalb fest in der Kopfzeile.
/// Wiederholen fehlt noch: Das Modell kennt keine wiederkehrenden Aufgaben.
struct TaskDetailSheet: View {
    @Bindable var task: TaskItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts
    @Query(filter: #Predicate<Quest> { $0.completedAt == nil }, sort: \Quest.sortIndex)
    private var quests: [Quest]
    @State private var title = ""

    private let sidebarWidth: CGFloat = 280

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                main
                Divider()
                sidebar
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .onAppear { title = task.title }
        .onChange(of: title) { _, new in
            let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { task.title = trimmed }
        }
    }

    private var header: some View {
        HStack {
            Text("AUFGABE").font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
            Spacer()
            Text("Gespeichert").font(.twMeta).foregroundStyle(Color.twTextSecondary)
            Button("Schließen", systemImage: Icon.close) { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Color.twTextSecondary)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, TW.Space.l)
        .frame(height: TW.Size.focusHeader + TW.Space.xs)
    }

    private var main: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.m) {
                HStack(spacing: TW.Space.s) {
                    CheckCircle(isDone: task.isDone, color: task.quest?.color.color ?? .twTextSecondary) {
                        TaskActions.toggleDone(task, timer: timer, toasts: toasts)
                    }
                    TextField("Was steht an?", text: $title)
                        .textFieldStyle(.plain)
                        .font(.twLargeTitle)
                }
                NotesEditor(notes: $task.notes, format: $task.notesFormat, isExpanded: .constant(true), showsHeader: false)
            }
            .padding(TW.Space.l)
        }
        .frame(maxWidth: .infinity)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: TW.Space.l) {
            section("Datum") {
                HStack {
                    TWDateField(title: "Datum", date: dayBinding)
                        .labelsHidden()
                    Spacer()
                    if task.day != nil {
                        Button("Irgendwann") { task.day = nil }
                            .buttonStyle(.plain)
                            .font(.twMeta)
                            .foregroundStyle(Color.twAccent)
                    }
                }
            }
            section("Quest") {
                VStack(alignment: .leading, spacing: 0) {
                    questRow(name: "Keine Quest", color: .twTextSecondary, selected: task.quest == nil) {
                        select(nil)
                    }
                    ForEach(quests) { quest in
                        questRow(name: quest.name, color: quest.color.color,
                                 selected: task.quest?.persistentModelID == quest.persistentModelID) {
                            select(quest)
                        }
                    }
                }
                if let quest = task.quest, !quest.sortedDeliverables.isEmpty {
                    Picker("Deliverable", selection: $task.deliverable) {
                        Text("Kein Deliverable").tag(Deliverable?.none)
                        ForEach(quest.sortedDeliverables) { Text($0.name).tag(Optional($0)) }
                    }
                    .font(.twMeta)
                }
            }
            Divider()
            HStack {
                Text("GESCHÄTZT").font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
                Spacer()
                Stepper(task.estimatedMinutes == 0 ? "–" : TWFormat.duration(TimeInterval(task.estimatedMinutes * 60)),
                        value: $task.estimatedMinutes, in: 0...480, step: 5)
                    .font(.twMeta)
            }
            Divider()
            HStack {
                Text("VERPLANT").font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
                Spacer()
                Text(TWFormat.duration(task.plannedTime)).font(.twMeta).monospacedDigit()
            }
            Divider()
            HStack {
                Text("INVESTIERT").font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
                Spacer()
                Text(TWFormat.duration(task.investedTime))
                    .font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
            Divider()
            Button("Aufgabe löschen", systemImage: Icon.delete) {
                TaskActions.delete(task, context: context, timer: timer, toasts: toasts)
                dismiss()
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.twDanger)
            Spacer(minLength: 0)
        }
        .padding(TW.Space.l)
        .frame(width: sidebarWidth)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            Text(title.uppercased()).font(.twMeta).tracking(1.5).foregroundStyle(Color.twTextSecondary)
            content()
        }
    }

    private func questRow(name: String, color: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: TW.Space.s) {
                Circle().fill(color).frame(width: TW.Size.chipDot, height: TW.Size.chipDot)
                Text(name).font(.twBody).lineLimit(1)
                Spacer(minLength: 0)
                if selected { Image(systemName: Icon.done).foregroundStyle(Color.twTextSecondary) }
            }
            .padding(.horizontal, TW.Space.xs)
            .padding(.vertical, TW.Space.xs)
            .background(selected ? Color.twTextPrimary.opacity(0.07) : .clear, in: RoundedRectangle.tw(TW.Radius.s))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func select(_ quest: Quest?) {
        task.quest = quest
        if task.deliverable?.quest?.persistentModelID != quest?.persistentModelID { task.deliverable = nil }
    }

    private var dayBinding: Binding<Date> {
        Binding(get: { task.day ?? .now },
                set: { task.day = Calendar.current.startOfDay(for: $0) })
    }
}
#endif
