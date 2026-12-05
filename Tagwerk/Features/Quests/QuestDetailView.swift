import SwiftUI
import SwiftData

/// Quest-Detail (6.4): Kopf mit Ring, darunter Deliverables mit ihren Aufgaben.
struct QuestDetailView: View {
    let quest: Quest
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @State private var showNewTask = false
    @State private var newTaskDeliverable: Deliverable?
    @State private var showNewDeliverable = false
    @State private var newDeliverableName = ""
    @State private var confirmDelete = false
    @State private var showEdit = false
    @State private var collapsed: Set<PersistentIdentifier> = []
    @State private var looseCollapsed = false

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }

    private func sorted(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            if a.day != b.day { return (a.day ?? .distantFuture) < (b.day ?? .distantFuture) }
            return a.sortIndex < b.sortIndex
        }
    }

    private var questHabits: [Habit] {
        (quest.habits ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    private var looseTasks: [TaskItem] {
        sorted((quest.tasks ?? []).filter { $0.deliverable == nil })
    }

    var body: some View {
        List {
            header
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if !questHabits.isEmpty {
                Section {
                    ForEach(questHabits) { habit in
                        Label(habit.name, systemImage: Icon.habit)
                            .font(.twTask)
                            .swipeActions {
                                Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                                    context.delete(habit)
                                }
                            }
                            .contextMenu {
                                Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                                    context.delete(habit)
                                }
                            }
                    }
                } header: {
                    SectionHeader(title: "Habits")
                        .padding(.top, TW.Space.m)
                }
            }

            ForEach(quest.sortedDeliverables) { d in
                Section {
                    if !collapsed.contains(d.persistentModelID) {
                        ForEach(sorted(d.tasks ?? [])) { TaskRow(task: $0, showsDate: true) }
                    }
                } header: {
                    deliverableHeader(d)
                }
            }

            if !looseTasks.isEmpty {
                Section {
                    if !looseCollapsed {
                        ForEach(looseTasks) { TaskRow(task: $0, showsDate: true) }
                    }
                } header: {
                    Button {
                        withAnimation(.snappy) { looseCollapsed.toggle() }
                    } label: {
                        HStack(spacing: TW.Space.xs) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(looseCollapsed ? 0 : 90))
                                .font(.twMeta)
                                .foregroundStyle(Color.twTextSecondary)
                            SectionHeader(title: "Ohne Deliverable (\(looseTasks.count))")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Button {
                newDeliverableName = ""
                showNewDeliverable = true
            } label: {
                newDeliverableRow
            }
            .buttonStyle(.plain)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .padding(.vertical, TW.Space.s)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        #if os(iOS)
        // Gepushte Ansicht: Platz für Timer-Pille, Tab-Leiste und Plus-Knopf, wie auf Start.
        .contentMargins(.bottom, TW.Size.addButton + TW.Space.m, for: .scrollContent)
        #endif
        // Auf breiten Mac-Fenstern nicht über die ganze Breite ziehen, damit Ring und Plus beim Inhalt bleiben.
        .frame(maxWidth: TW.Size.listMaxWidth)
        .frame(maxWidth: .infinity)
        .background(Color.twBackground)
        .navigationTitle(quest.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .primaryAction) {
                HabitButton(mode: .quest(quest), compact: true)
            }
            #endif
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Quest bearbeiten", systemImage: Icon.edit) { showEdit = true }
                    Button("Aufgabe hinzufügen", systemImage: Icon.add) {
                        newTaskDeliverable = nil
                        showNewTask = true
                    }
                    Button("Deliverable hinzufügen", systemImage: "shippingbox") {
                        newDeliverableName = ""
                        showNewDeliverable = true
                    }
                    Divider()
                    if quest.isActive {
                        Button("Quest abschließen", systemImage: Icon.completeQuest, action: completeQuest)
                    } else {
                        Button("Wieder aktivieren", systemImage: Icon.reopen) { quest.completedAt = nil }
                    }
                    Button("Quest löschen", systemImage: Icon.delete, role: .destructive) {
                        confirmDelete = true
                    }
                } label: {
                    Label("Mehr", systemImage: Icon.more)
                }
            }
        }
        .sheet(isPresented: $showEdit) { NewQuestSheet(quest: quest) }
        .sheet(isPresented: $showNewTask) {
            TaskEditSheet(quest: quest, deliverable: newTaskDeliverable)
        }
        .alert("Neues Deliverable", isPresented: $showNewDeliverable) {
            TextField("z. B. „Klickbarer Prototyp“", text: $newDeliverableName)
            Button("Abbrechen", role: .cancel) {}
            Button("Anlegen") {
                let name = newDeliverableName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                context.insert(Deliverable(name: name, quest: quest))
            }
        } message: {
            Text("Ein Deliverable ist ein konkretes Ergebnis innerhalb der Quest.")
        }
        .confirmationDialog("„\(quest.name)“ löschen?", isPresented: $confirmDelete) {
            Button("Quest löschen", role: .destructive) {
                context.delete(quest)
                dismiss()
            }
        } message: {
            Text("Deliverables werden gelöscht. Aufgaben bleiben unter „Sonstiges“ erhalten.")
        }
    }

    /// Wie bei Quest: kurz innehalten, Stunden bleiben in den Auswertungen. Ohne Konfetti (Design-System 1).
    private func completeQuest() {
        quest.completedAt = .now
        let q = quest
        toasts.show("Halte kurz inne. Du hast es geschafft.") { q.completedAt = nil }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: TW.Space.m) {
            QuestTile(quest: quest, size: TW.Size.questTileLarge)
            VStack(alignment: .leading, spacing: TW.Space.xxs) {
                Text(quest.name).font(.twLargeTitle).lineLimit(2)
                Group {
                    if let done = quest.completedAt {
                        Text("Abgeschlossen am \(TWFormat.dayMonth(done))")
                    } else if let target = quest.targetDate {
                        Text("bis \(TWFormat.dayMonth(target))")
                    }
                    Text("\(TWFormat.duration(quest.trackedTime(since: .distantPast))) erfasst · \(TWFormat.duration(quest.trackedTime(since: weekStart))) diese Woche")
                }
                .font(.twMeta)
                .foregroundStyle(Color.twTextSecondary)
            }
            Spacer(minLength: 0)
            ProgressRingTW(value: quest.progress, color: quest.color.color, size: TW.Size.ringLarge)
                .overlay {
                    Text("\(Int(quest.progress * 100)) %")
                        .font(.twMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                }
        }
        .padding(.vertical, TW.Space.s)
    }

    private func deliverableHeader(_ d: Deliverable) -> some View {
        VStack(alignment: .leading, spacing: TW.Space.xs) {
            HStack(alignment: .center, spacing: TW.Space.s) {
                Button {
                    withAnimation(.snappy) {
                        if collapsed.contains(d.persistentModelID) { collapsed.remove(d.persistentModelID) }
                        else { collapsed.insert(d.persistentModelID) }
                    }
                } label: {
                HStack(spacing: TW.Space.s) {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(collapsed.contains(d.persistentModelID) ? 0 : 90))
                    .font(.twMeta)
                    .foregroundStyle(Color.twTextSecondary)
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: TW.Space.xs) {
                        Text(d.name).font(.twSection).foregroundStyle(Color.twTextPrimary)
                        if d.totalCount > 0 && d.progress >= 1 {
                            Text("Fertig").font(.twMeta).foregroundStyle(Color.twSuccess)
                        }
                    }
                    Text("\(d.doneCount) von \(d.totalCount) · \(TWFormat.duration(d.trackedTime)) erfasst")
                        .font(.twMeta)
                        .monospacedDigit()
                        .foregroundStyle(Color.twTextSecondary)
                }
                Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(d.name) ein- oder ausklappen")
                Button {
                    newTaskDeliverable = d
                    showNewTask = true
                } label: {
                    Image(systemName: Icon.add)
                        .font(.twSection)
                        .foregroundStyle(Color.twAccent)
                        .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                        .background(Color.twAccent.opacity(TW.Size.accentTint), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aufgabe zu \(d.name) hinzufügen")
            }
            ProgressBarTW(value: d.progress, color: quest.color.color)
        }
        .textCase(nil)
        .padding(.top, TW.Space.m)
        .padding(.bottom, TW.Space.xs)
    }

    /// Gestrichelte Zeile am Ende wie „+ Neue Quest“ in der Übersicht.
    private var newDeliverableRow: some View {
        Label("Deliverable hinzufügen", systemImage: Icon.add)
            .font(.twTask)
            .foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, minHeight: TW.Size.quickInputHeight)
            .overlay {
                RoundedRectangle.tw(TW.Radius.card)
                    .strokeBorder(Color.twHairline, style: StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
            }
            .contentShape(RoundedRectangle.tw(TW.Radius.card))
    }
}
