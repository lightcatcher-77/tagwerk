import SwiftUI
import SwiftData

/// Sheet „Deliverable bearbeiten“: Name und optionale Frist.
struct DeliverableSheet: View {
    let deliverable: Deliverable
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var saveFailed = false
    @State private var name: String
    @State private var date: Date
    @State private var hasDue: Bool

    init(deliverable: Deliverable) {
        self.deliverable = deliverable
        _name = State(initialValue: deliverable.name)
        _date = State(initialValue: deliverable.dueDate ?? Day.today)
        _hasDue = State(initialValue: deliverable.dueDate != nil)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Name", text: $name)
                            .onSubmit(save)
                    }
                    Section {
                        if hasDue {
                            TWDateField(title: "Frist", date: $date)
                            Button("Frist entfernen", role: .destructive) { hasDue = false }
                        } else {
                            Button("Frist setzen", systemImage: Icon.week) { hasDue = true }
                        }
                    }
                }
                .twFormRows()
            }
            .twFormBackground()
            .formStyle(.grouped)
            .navigationTitle("Deliverable bearbeiten")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern", action: save).disabled(trimmedName.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 260)
        #endif
        .alert("Speichern fehlgeschlagen", isPresented: $saveFailed) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Das Deliverable konnte nicht gespeichert werden. Bitte versuche es erneut.")
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        deliverable.name = trimmedName
        deliverable.dueDate = hasDue ? Calendar.current.startOfDay(for: date) : nil
        do {
            try context.save()
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
