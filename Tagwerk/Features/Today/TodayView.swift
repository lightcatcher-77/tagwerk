import SwiftUI
import SwiftData

/// Heute (6.1): gemischte, frei sortierbare Liste aus Quest- und sonstigen Aufgaben.
struct TodayView: View {
    @Query(sort: [SortDescriptor(\TaskItem.sortIndex), SortDescriptor(\TaskItem.createdAt)])
    private var allTasks: [TaskItem]
    @State private var showDone = false
    @State private var showNew = false

    private var todayStart: Date { Calendar.current.startOfDay(for: .now) }

    /// Offene Aufgaben von heute und liegengebliebene Aufgaben der Vortage.
    private var openTasks: [TaskItem] {
        allTasks.filter { !$0.isDone && $0.day <= todayStart }
    }
    private var doneTasks: [TaskItem] {
        allTasks.filter { $0.isDone && Calendar.current.isDateInToday($0.doneAt ?? $0.day) }
    }
    private var planned: TimeInterval {
        (openTasks + doneTasks).reduce(0) { $0 + TimeInterval($1.estimatedMinutes * 60) }
    }
    private var tracked: TimeInterval {
        allTasks.reduce(0) { $0 + $1.trackedTime(since: todayStart) }
    }
    private var doneTracked: TimeInterval {
        doneTasks.reduce(0) { $0 + $1.trackedTime(since: todayStart) }
    }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: TW.Space.xxs) {
                Text(TWFormat.dayTitle(.now))
                Text(TWFormat.daySummary(planned: planned, tracked: tracked)).monospacedDigit()
            }
            .font(.twMeta)
            .foregroundStyle(Color.twTextSecondary)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if openTasks.isEmpty && doneTasks.isEmpty {
                EmptyStateView(symbol: Icon.today,
                               title: "Noch nichts für heute",
                               message: "Plane aus der Woche oder lege mit + etwas an.",
                               actionTitle: "Aufgabe anlegen") { showNew = true }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(openTasks) { TaskRow(task: $0) }
                    .onMove(perform: move)
            }

            if !doneTasks.isEmpty {
                Section {
                    if showDone {
                        ForEach(doneTasks) { TaskRow(task: $0) }
                    }
                } header: {
                    Button {
                        withAnimation(TW.Motion.standard) { showDone.toggle() }
                    } label: {
                        HStack {
                            Text("\(doneTasks.count) erledigt · \(TWFormat.duration(doneTracked))")
                            Spacer()
                            Image(systemName: showDone ? "chevron.up" : "chevron.down")
                        }
                        .font(.twMeta)
                        .foregroundStyle(Color.twTextSecondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.twBackground)
        .navigationTitle("Heute")
        .sheet(isPresented: $showNew) { TaskEditSheet() }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var tasks = openTasks
        tasks.move(fromOffsets: source, toOffset: destination)
        for (index, task) in tasks.enumerated() { task.sortIndex = index }
    }
}
