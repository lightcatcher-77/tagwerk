import SwiftUI
import SwiftData

/// Quests-Übersicht (6.4), aufgebaut wie bei Quest: Kopf mit „Neue Quest“, drei Kennzahlen,
/// Umschalter „Aktiv · n / Abgeschlossen · n“, Karten-Raster mit gestrichelter „+ Neue Quest“-Karte.
/// Abweichung: Ein Klick öffnet die Detailseite mit Deliverables statt nur den Bearbeiten-Dialog.
struct QuestsView: View {
    enum Filter: Hashable { case active, completed }

    @Query(sort: \Quest.sortIndex) private var quests: [Quest]
    @Query(filter: #Predicate<TimeEntry> { !$0.isTimerPending }) private var entries: [TimeEntry]
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppState.self) private var app
    @State private var filter: Filter = .active
    @State private var showNew = false

    private var tapVerb: String {
        #if os(macOS)
        "Klicke"
        #else
        "Tippe"
        #endif
    }
    private var activeCount: Int { quests.filter(\.isActive).count }
    private var completedCount: Int { quests.count - activeCount }
    private var shown: [Quest] {
        quests.filter { filter == .active ? $0.isActive : !$0.isActive }
    }
    private var totalQuestTime: TimeInterval {
        entries.filter { $0.task?.quest != nil }.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TW.Space.m) {
                PageHeader(title: "Visionen", subtitle: "Große Ziele, die deiner Zeit eine Richtung geben.", sidebarSpacing: nil) {
                    Button("Neue Vision", systemImage: Icon.add) { showNew = true }
                        .buttonStyle(.glassProminent)
                        .tint(.twAccent)
                        .twHoverHighlight(in: RoundedRectangle.tw(TW.Radius.xs))
                }
                let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: TW.Space.s)) : AnyLayout(HStackLayout(spacing: TW.Space.s))
                tiles {
                    StatTile(label: "Gesamt", value: TWFormat.duration(totalQuestTime))
                    StatTile(label: "Aktiv", value: "\(activeCount)")
                    StatTile(label: "Fertig", value: "\(completedCount)")
                }
                Picker("Filter", selection: $filter) {
                    Text("Aktiv · \(activeCount)").tag(Filter.active)
                    Text("Abgeschlossen · \(completedCount)").tag(Filter.completed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()

                if shown.isEmpty && filter == .completed {
                    EmptyStateView(symbol: Icon.completeQuest, title: "Hier finden deine Meilensteine ihren Platz",
                                   message: "Hast du ein Ziel erreicht, öffne die Vision und wähle „Vision abschließen“. Ihre Stunden zählen weiter in jedem Rückblick.")
                } else {
                    Text(filter == .active
                         ? "\(tapVerb) auf eine Vision, um Missionen und Aufgaben zu sehen."
                         : "Sieh, wie weit du gekommen bist.")
                        .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: TW.Size.questGridMin), spacing: TW.Space.s)],
                              spacing: TW.Space.s) {
                        ForEach(shown) { quest in
                            NavigationLink(value: quest) {
                                QuestCard(quest: quest)
                            }
                            .twPlainButtonStyle()
                            .onDrag {
                                app.tray.beginDrag(quest)
                                return NSItemProvider(object: AblageTray.questPayload as NSString)
                            }
                        }
                        if filter == .active {
                            Button { showNew = true } label: { newQuestCard }
                                .twPlainButtonStyle()
                        }
                    }
                }
            }
            .padding(.horizontal, sizeClass == .compact ? TW.Space.m : TW.Space.l)
            .padding(.bottom, TW.Space.l)
            #if os(macOS)
            // Platz für Plus und Timer-Pille, die über dem Inhalt liegen.
            .padding(.bottom, TW.Size.addButton + TW.Space.m)
            #endif
        }
        .background {
            Color.twBackground
            PageGlow(placement: .quests)
        }
        .navigationTitle("Visionen")
        .navigationDestination(for: Quest.self) { QuestDetailView(quest: $0) }
        .sheet(isPresented: $showNew) { NewQuestSheet(onCreate: { _ in filter = .active }) }
    }

    /// Gestrichelte Karte am Ende des Rasters wie bei Quest.
    private var newQuestCard: some View {
        Label("Neue Vision", systemImage: Icon.add)
            .font(.twTask)
            .foregroundStyle(Color.twTextSecondary)
            .frame(maxWidth: .infinity, minHeight: TW.Size.statTileMinHeight * 2)
            .overlay {
                RoundedRectangle.tw(TW.Radius.card)
                    .strokeBorder(Color.twHairline, style: StrokeStyle(lineWidth: 1, dash: TW.Size.inputDash))
            }
            .contentShape(RoundedRectangle.tw(TW.Radius.card))
    }
}

/// Neue Quest bzw. Quest bearbeiten (wie Quests Dialog): Name, Farbe aus 10 Kreisen, Zieldatum.
struct NewQuestSheet: View {
    var quest: Quest? = nil
    var onCreate: ((Quest) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var quests: [Quest]
    @State private var name = ""
    @State private var shortName = ""
    @State private var color: QuestColor?
    @State private var hasTarget = false
    @State private var hasPensum = false
    @State private var weeklyHours = 5
    @State private var target = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now

    private var selectedColor: QuestColor {
        color ?? QuestColor.suggestion(used: quests.map(\.color))
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Haupttitel, z. B. „Fit im Winter“", text: $name)
                            .font(.twTask)
                        TextField("Kurztitel (optional)", text: $shortName)
                            .font(.twTask)
                    } footer: {
                        Text("Ohne Kurztitel wird überall der Haupttitel angezeigt.")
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
                                .twPlainButtonStyle()
                                .accessibilityLabel(c.displayName)
                                .accessibilityAddTraits(c == selectedColor ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, TW.Space.xs)
                    }
                    Section {
                        Toggle("Zieldatum", isOn: $hasTarget)
                        if hasTarget {
                            TWDateField(title: "Bis", date: $target)
                        }
                    }
                    Section {
                        Toggle("Wochenpensum", isOn: $hasPensum)
                        if hasPensum {
                            Stepper(value: $weeklyHours, in: 1...80) {
                                LabeledContent("Pro Woche", value: TWFormat.duration(minutes: weeklyHours * 60))
                            }
                        }
                    } footer: {
                        Text("Optional. Nur Visionen mit Pensum zählen für den Wochenbalken.")
                    }
                }
                .twFormRows()
            }
            .twFormBackground()
            .formStyle(.grouped)
            .navigationTitle(quest == nil ? "Neue Vision" : "Vision bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: Icon.close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", systemImage: Icon.done, action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }

    private func load() {
        guard let quest else { return }
        name = quest.name
        shortName = quest.shortName ?? ""
        color = quest.color
        hasTarget = quest.targetDate != nil
        if let date = quest.targetDate { target = date }
        hasPensum = quest.weeklyHours != nil
        if let hours = quest.weeklyHours { weeklyHours = hours }
    }

    private func save() {
        let trimmed = shortName.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? nil : trimmed
        if let quest {
            quest.name = trimmedName
            quest.shortName = title
            quest.colorRaw = selectedColor.rawValue
            quest.targetDate = hasTarget ? target : nil
            quest.weeklyHours = hasPensum ? weeklyHours : nil
        } else {
            let new = Quest(name: trimmedName, color: selectedColor, targetDate: hasTarget ? target : nil)
            new.shortName = title
            new.weeklyHours = hasPensum ? weeklyHours : nil
            context.insert(new)
            onCreate?(new)
        }
        dismiss()
    }
}
