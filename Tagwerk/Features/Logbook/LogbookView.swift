import SwiftUI
import SwiftData

/// Logbuch (6.5): alle Zeiteinträge, nach Tag gruppiert.
struct LogbookView: View {
    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @Environment(\.modelContext) private var context

    private struct DayGroup: Identifiable {
        let day: Date
        let entries: [TimeEntry]
        var id: Date { day }
    }

    private var days: [DayGroup] {
        let groups = Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.start) }
        return groups.keys.sorted(by: >).map { DayGroup(day: $0, entries: groups[$0] ?? []) }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                EmptyStateView(symbol: Icon.logbook, title: "Noch keine Zeit erfasst",
                               message: "Starte einen Timer an einer Aufgabe.")
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            ForEach(days) { group in
                Section {
                    ForEach(group.entries) { entry in
                        LogRow(entry: entry)
                            .swipeActions {
                                Button("Löschen", systemImage: Icon.delete, role: .destructive) {
                                    context.delete(entry)
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: TW.Space.rowGap, leading: TW.Space.m,
                                                      bottom: TW.Space.rowGap, trailing: TW.Space.m))
                    }
                } header: {
                    SectionHeader(title: TWFormat.dayTitle(group.day),
                                  trailing: TWFormat.duration(group.entries.reduce(0) { $0 + $1.duration }))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.twBackground)
        .navigationTitle("Logbuch")
    }
}

/// Logbuch-Zeile: Farbbalken · Uhrzeit · Aufgabe · Dauer.
struct LogRow: View {
    let entry: TimeEntry

    var body: some View {
        HStack(spacing: TW.Space.s) {
            Capsule()
                .fill(entry.task?.quest?.color.color ?? Color.twTextSecondary)
                .frame(width: TW.Size.logColorBar, height: TW.Size.logColorBarHeight)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(TWFormat.clock(entry.start))–\(TWFormat.clock(entry.end))")
                    .font(.twMeta).monospacedDigit()
                    .foregroundStyle(Color.twTextSecondary)
                Text(entry.task?.title ?? "Gelöschte Aufgabe").font(.twTask).lineLimit(1)
            }
            Spacer()
            if entry.isPomodoro {
                Image(systemName: Icon.focus).font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
            Text(TWFormat.duration(entry.duration)).font(.twMeta).monospacedDigit()
        }
        .padding(.horizontal, TW.Space.m)
        .padding(.vertical, TW.Space.xs)
        .frame(minHeight: TW.Size.logRowMinHeight)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.m))
        .accessibilityElement(children: .combine)
    }
}
