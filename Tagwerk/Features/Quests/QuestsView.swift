import SwiftUI
import SwiftData

/// Quests-Übersicht (6.4).
struct QuestsView: View {
    @Query(sort: \Quest.createdAt) private var quests: [Quest]
    @State private var showNew = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: TW.Space.s) {
                if quests.isEmpty {
                    EmptyStateView(symbol: Icon.quests, title: "Noch keine Quest",
                                   message: "Eine Quest ist ein großes Ziel mit eigener Farbe.",
                                   actionTitle: "Quest anlegen") { showNew = true }
                }
                ForEach(quests) { quest in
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
