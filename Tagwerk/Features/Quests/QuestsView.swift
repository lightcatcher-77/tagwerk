import SwiftUI
import SwiftData

/// Quests-Übersicht (6.4), wie bei Quest: Kennzahlen, Aktiv/Abgeschlossen, Karten.
struct QuestsView: View {
    enum Filter: Hashable { case active, completed }

    @Query(sort: \Quest.sortIndex) private var quests: [Quest]
    @Query private var entries: [TimeEntry]
    @State private var filter: Filter = .active
    @State private var showNew = false

    private var shown: [Quest] {
        quests.filter { filter == .active ? $0.isActive : !$0.isActive }
    }
    private var weekQuestTime: TimeInterval {
        let start = Day.weekStart()
        return entries.filter { $0.start >= start && $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }
    private var totalQuestTime: TimeInterval {
        entries.filter { $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: TW.Space.s) {
                HStack(spacing: TW.Space.s) {
                    StatTile(label: "Diese Woche", value: TWFormat.duration(weekQuestTime))
                    StatTile(label: "Gesamt", value: TWFormat.duration(totalQuestTime))
                    StatTile(label: "Aktiv", value: "\(quests.filter(\.isActive).count)")
                }
                Picker("Filter", selection: $filter) {
                    Text("Aktiv").tag(Filter.active)
                    Text("Abgeschlossen").tag(Filter.completed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.vertical, TW.Space.xs)

                if shown.isEmpty {
                    if filter == .active {
                        EmptyStateView(symbol: Icon.quests, title: "Noch keine Quest",
                                       message: "Eine Quest ist ein großes Ziel mit eigener Farbe.",
                                       actionTitle: "Quest anlegen") { showNew = true }
                    } else {
                        EmptyStateView(symbol: Icon.completeQuest, title: "Noch nichts abgeschlossen",
                                       message: "Abgeschlossene Quests behalten ihre Stunden in den Auswertungen.")
                    }
                }
                ForEach(shown) { quest in
                    NavigationLink(value: quest) {
                        QuestCard(quest: quest)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, TW.Space.m)
            .padding(.bottom, TW.Space.l)
            .frame(maxWidth: TW.Size.listMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Color.twBackground)
        .navigationTitle("Quests")
        .navigationDestination(for: Quest.self) { QuestDetailView(quest: $0) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Neue Quest", systemImage: Icon.add) { showNew = true }
            }
        }
        .sheet(isPresented: $showNew) { NewQuestSheet() }
    }
}

/// Neue Quest: Name, Farbe aus 10 Kreisen, Zieldatum.
struct NewQuestSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var quests: [Quest]
    @State private var name = ""
    @State private var color: QuestColor?
    @State private var hasTarget = false
    @State private var target = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now

    private var selectedColor: QuestColor {
        color ?? QuestColor.suggestion(used: quests.map(\.color))
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, z. B. „Fit im Winter“", text: $name)
                        .font(.twTask)
                }
                Section("Farbe") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: TW.Space.s) {
                        ForEach(QuestColor.allCases) { c in
                            Button { color = c } label: {
                                Circle()
                                    .fill(c.color)
                                    .frame(width: TW.Size.colorSwatch, height: TW.Size.colorSwatch)
                                    .padding(TW.Space.xxs)
                                    .overlay {
                                        if c == selectedColor {
                                            Circle().strokeBorder(c.color, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(c.displayName)
                            .accessibilityAddTraits(c == selectedColor ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, TW.Space.xs)
                }
                Section {
                    Toggle("Zieldatum", isOn: $hasTarget)
                    if hasTarget {
                        DatePicker("Bis", selection: $target, displayedComponents: .date)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Neue Quest")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: Icon.done) {
                        context.insert(Quest(name: trimmedName, color: selectedColor,
                                             targetDate: hasTarget ? target : nil))
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }
}
