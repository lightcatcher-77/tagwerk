import SwiftUI

/// Einstellungen (Design-System 6.7), gespeichert mit @AppStorage.
enum SettingKey {
    static let dayStartMinutes = "dayStartMinutes"
    static let completionSound = "completionSound"
    static let pomodoroEnabled = "pomodoroEnabled"
    static let focusMinutes = "focusMinutes"
    static let breakMinutes = "breakMinutes"
    static let rounds = "pomodoroRounds"
    /// Mac-Plan: Seitenleiste „Kein Datum“ ausgeklappt.
    static let planSidebar = "planSidebar"
    /// Kalender-Ebene: Aufgaben (erfasste Zeit) oder Quests (Timeboxen).
    static let calendarMode = "calendarMode"
    static let calendarDayCount = "calendarDayCount"
    /// Kalender: Stundenhöhe der Zeitachse (Pinch-Zoom).
    static let calendarHourHeight = "calendarHourHeight"
    /// Aussehen: aktuelles Design oder Obsidian-Design (Farben und Schrift).
    static let designStyle = "designStyle"
    /// Kurzbefehl, der beim Fokus-Start den System-Fokus einschaltet.
    static let focusShortcutEnabled = "focusShortcutEnabled"
    static let focusShortcutName = "focusShortcutName"
}

enum DesignStyle: String, CaseIterable, Identifiable {
    case classic, obsidian
    var id: String { rawValue }

    /// Gewähltes Design; die Tokens lesen es bei jedem Aufbau einer Ansicht.
    static var current: DesignStyle {
        UserDefaults.standard.string(forKey: SettingKey.designStyle).flatMap(DesignStyle.init) ?? .classic
    }

    var displayName: String {
        switch self {
        case .classic:  "Aktuell"
        case .obsidian: "Obsidian"
        }
    }
}

enum SettingDefault {
    static let focusMinutes = 25
    static let breakMinutes = 5
    static let rounds = 4
}

/// Hält den Tagesbeginn über den iCloud-Schlüsselspeicher auf allen Geräten gleich.
@MainActor
enum DayStartSync {
    private static let store = NSUbiquitousKeyValueStore.default

    static func start() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main
        ) { _ in MainActor.assumeIsolated { pull() } }
        store.synchronize()
        if store.object(forKey: SettingKey.dayStartMinutes) != nil {
            pull()
        } else if let minutes = UserDefaults.standard.object(forKey: SettingKey.dayStartMinutes) as? Int {
            // Nur eine selbst gewählte Uhrzeit hochladen; der Standardwert überschreibt nichts.
            push(minutes)
        }
    }

    static func push(_ minutes: Int) {
        store.set(minutes, forKey: SettingKey.dayStartMinutes)
        store.synchronize()
    }

    private static func pull() {
        guard let minutes = store.object(forKey: SettingKey.dayStartMinutes) as? Int,
              minutes != Day.startMinutes else { return }
        UserDefaults.standard.set(minutes, forKey: SettingKey.dayStartMinutes)
    }
}

struct SettingsView: View {
    @AppStorage(SettingKey.dayStartMinutes) private var dayStartMinutes = 0
    @AppStorage(SettingKey.completionSound) private var completionSound = true
    @AppStorage(SettingKey.pomodoroEnabled) private var pomodoro = false
    @AppStorage(SettingKey.focusMinutes) private var focusMinutes = SettingDefault.focusMinutes
    @AppStorage(SettingKey.breakMinutes) private var breakMinutes = SettingDefault.breakMinutes
    @AppStorage(SettingKey.rounds) private var rounds = SettingDefault.rounds
    @AppStorage(SettingKey.designStyle) private var designStyle = DesignStyle.classic.rawValue
    @AppStorage(SettingKey.focusShortcutEnabled) private var focusShortcut = false
    @AppStorage(SettingKey.focusShortcutName) private var focusShortcutName = ""
    @Environment(\.dismiss) private var dismiss

    /// Lädt die Wahl direkt hoch; `.onChange` könnte ausfallen, weil der neue Wert die ganze Ansicht neu aufbaut.
    private var chosenDayStart: Binding<Int> {
        Binding(get: { dayStartMinutes }, set: { dayStartMinutes = $0; DayStartSync.push($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Design") {
                        Picker("Design", selection: $designStyle) {
                            ForEach(DesignStyle.allCases) { Text($0.displayName).tag($0.rawValue) }
                        }
                    }
                    #if DEBUG // Daniels eigener Abgleich, in der Beta nicht sichtbar.
                    Section("Theo") {
                        TheoSettings()
                    }
                    #endif
                    Section("Erinnerungen") {
                        DeviceReminderSelection()
                    }
                    Section("Tagesbeginn") {
                        Picker("Ein neuer Tag beginnt um", selection: chosenDayStart) {
                            ForEach(Array(stride(from: 0, to: 24 * 60, by: 15)), id: \.self) { minute in
                                Text(String(format: "%02d:%02d", minute / 60, minute % 60)).tag(minute)
                            }
                        }
                        Text("Bis zu dieser Uhrzeit gehören Zeiten zum vorherigen Tag. Gilt auf allen deinen Geräten.")
                            .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                    Section("Aufgaben") {
                        Toggle("Ton beim Abschließen", isOn: $completionSound)
                    }
                    Section("Fokus") {
                        Toggle("Pomodoro", isOn: $pomodoro)
                        if pomodoro {
                            Stepper(value: $focusMinutes, in: 15...60, step: 5) {
                                LabeledContent("Fokus", value: TWFormat.duration(minutes: focusMinutes))
                            }
                            Stepper(value: $breakMinutes, in: 3...30) {
                                LabeledContent("Pause", value: TWFormat.duration(minutes: breakMinutes))
                            }
                            Stepper(value: $rounds, in: 1...8) {
                                LabeledContent("Runden", value: "\(rounds)")
                            }
                        }
                    }
                    Section("System-Fokus") {
                        Toggle("Beim Fokus-Start einschalten", isOn: $focusShortcut)
                        if focusShortcut {
                            TextField("Name des Kurzbefehls", text: $focusShortcutName)
                            Text("Lege in der Kurzbefehle-App einen Kurzbefehl mit der Aktion „Fokus festlegen“ an und trage hier genau seinen Namen ein.")
                                .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                        }
                        Text("Visionen für einen Fokus wählst du in den Systemeinstellungen unter Fokus, dort beim jeweiligen Fokus unter „Fokusfilter“ › Tagwerk.")
                            .font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                }
                .twFormRows()
            }
            .twFormBackground()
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


private struct TheoSettings: View {
    @AppStorage(TheoSync.urlKey) private var savedURL = ""
    @State private var address = ""
    @State private var secret = ""
    @State private var message = ""
    @State private var sync = TheoSync.shared

    var body: some View {
        Text("Richte den Abgleich nur auf einem Gerät ein. Theo sieht den letzten abgeglichenen Stand.")
            .font(.twMeta).foregroundStyle(Color.twTextSecondary)
        TextField("Serveradresse", text: $address)
            .onAppear { address = savedURL }
        SecureField("Geräteschlüssel", text: $secret)
        HStack {
            Button("Verbinden") {
                let cleaned = address.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let url = URL(string: cleaned), url.scheme == "https", url.host != nil,
                      !secret.isEmpty else {
                    message = "Bitte HTTPS-Adresse und Geräteschlüssel eingeben."
                    return
                }
                guard TheoSync.setSecret(secret) else {
                    message = "Der Schlüssel konnte nicht im Schlüsselbund gespeichert werden."
                    return
                }
                savedURL = cleaned
                secret = ""
                message = "Verbindung gespeichert. Der Abgleich startet, solange Tagwerk geöffnet ist."
            }
            if !savedURL.isEmpty {
                Button("Trennen") {
                    if TheoSync.setSecret("") {
                        savedURL = ""
                        address = ""
                        message = "Verbindung entfernt."
                    } else { message = "Der Schlüssel konnte nicht entfernt werden." }
                }
            }
        }
        if !savedURL.isEmpty {
            if sync.hasError {
                Text("Abgleich fehlgeschlagen. Serveradresse und Verbindung prüfen.")
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
            } else if let last = sync.lastSuccess {
                Text("Zuletzt abgeglichen: \(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
        }
        if !message.isEmpty { Text(message).font(.twMeta).foregroundStyle(Color.twTextSecondary) }
    }
}
