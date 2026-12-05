import SwiftUI

/// Einstellungen (Design-System 6.7), gespeichert mit @AppStorage.
enum SettingKey {
    static let weekGoalHours = "weekGoalHours"
    static let pomodoroEnabled = "pomodoroEnabled"
    static let focusMinutes = "focusMinutes"
    static let breakMinutes = "breakMinutes"
    static let rounds = "pomodoroRounds"
    /// Mac-Plan: Seitenleiste „Irgendwann“ ausgeklappt.
    static let planSidebar = "planSidebar"
    /// Kalender-Ebene: Aufgaben (erfasste Zeit) oder Quests (Timeboxen).
    static let calendarMode = "calendarMode"
}

enum SettingDefault {
    static let weekGoalHours = 20
    static let focusMinutes = 25
    static let breakMinutes = 5
    static let rounds = 4
}

struct SettingsView: View {
    @AppStorage(SettingKey.weekGoalHours) private var weekGoal = SettingDefault.weekGoalHours
    @AppStorage(SettingKey.pomodoroEnabled) private var pomodoro = false
    @AppStorage(SettingKey.focusMinutes) private var focusMinutes = SettingDefault.focusMinutes
    @AppStorage(SettingKey.breakMinutes) private var breakMinutes = SettingDefault.breakMinutes
    @AppStorage(SettingKey.rounds) private var rounds = SettingDefault.rounds
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $weekGoal, in: 1...80) {
                        LabeledContent("Wochenziel", value: "\(weekGoal) h Quest-Zeit")
                    }
                } header: {
                    Text("Woche")
                } footer: {
                    Text("Eine Orientierung, keine Bewertung.")
                }
                Section("Fokus") {
                    Toggle("Pomodoro", isOn: $pomodoro)
                    if pomodoro {
                        Stepper(value: $focusMinutes, in: 15...60, step: 5) {
                            LabeledContent("Fokus", value: "\(focusMinutes) min")
                        }
                        Stepper(value: $breakMinutes, in: 3...30) {
                            LabeledContent("Pause", value: "\(breakMinutes) min")
                        }
                        Stepper(value: $rounds, in: 1...8) {
                            LabeledContent("Runden", value: "\(rounds)")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einstellungen")
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig", systemImage: Icon.done) { dismiss() }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: TW.Size.sheetMinWidth, minHeight: TW.Size.sheetMinHeight)
        #endif
    }
}
