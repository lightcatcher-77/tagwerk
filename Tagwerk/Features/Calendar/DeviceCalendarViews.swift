import SwiftUI
import EventKit
import UniformTypeIdentifiers

/// Kalenderauswahl im Kalender-Kopf: Gerätekalender ein- und ausschalten und einzelne Kalender wählen.
struct DeviceCalendarMenu: View {
    let store: DeviceCalendarStore
    @State private var showPicker = false
    private let reminders = DeviceReminderStore.shared

    var body: some View {
        Button { showPicker = true } label: {
            Image(systemName: (store.isActive || reminders.isActive) ? "calendar.badge.checkmark" : "calendar.badge.plus")
                .foregroundStyle(Color.twOnAccent)
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
                .background(Color.twAccent, in: Circle())
                .twHoverHighlight(in: Circle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .popover(isPresented: $showPicker) { DeviceCalendarPicker(store: store) { showPicker = false } }
        .accessibilityLabel("Gerätekalender")
    }
}

/// Inhalt der Kalenderauswahl: bleibt offen, bis „Fertig“ gedrückt wird (iPhone: Sheet, Mac/iPad: Popover).
struct DeviceCalendarPicker: View {
    let store: DeviceCalendarStore
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack {
                Text("Gerätekalender").font(.twSection)
                Spacer()
                Button("Fertig", action: close).buttonStyle(.glass)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: TW.Space.s) {
                    Text("Kalender").font(.twMeta.weight(.semibold))
                    if store.isActive {
                        Button("Aktualisieren", systemImage: "arrow.clockwise") { store.refresh() }
                            .buttonStyle(.glass)
                        let groups = Dictionary(grouping: store.calendars, by: { $0.source.title })
                        let sources = groups.keys.sorted {
                            let lhsPriority = $0.caseInsensitiveCompare("iCloud") == .orderedSame ? 0 : 1
                            let rhsPriority = $1.caseInsensitiveCompare("iCloud") == .orderedSame ? 0 : 1
                            return (lhsPriority, $0) < (rhsPriority, $1)
                        }
                        ForEach(sources, id: \.self) { source in
                            Text(source).font(.twCaption).foregroundStyle(Color.twTextSecondary)
                            ForEach(groups[source] ?? [], id: \.calendarIdentifier) { calendar in
                                let calendarColor = Color(cgColor: calendar.cgColor)
                                Toggle(isOn: Binding(get: { store.isVisible(calendar) },
                                                     set: { store.setVisible($0, calendar) })) {
                                    Label {
                                        Text(calendar.title).foregroundStyle(Color.twTextPrimary)
                                    } icon: {
                                        Image(systemName: "circle.fill").foregroundStyle(calendarColor)
                                    }
                                }
                                .tint(calendarColor)
                            }
                        }
                        Button("Gerätekalender ausblenden", systemImage: "eye.slash") { store.isEnabled = false }
                            .padding(.top, TW.Space.s)
                    } else if store.denied {
                        Text("Zugriff verweigert. In den Systemeinstellungen unter Datenschutz & Sicherheit › Kalender erlauben.")
                            .font(.twMeta)
                    } else {
                        Button("Gerätekalender einblenden", systemImage: "calendar.badge.plus") {
                            Task { await store.enable() }
                        }
                    }
                    Divider().padding(.vertical, TW.Space.xs)
                    DeviceReminderSelection()
                }
            }
        }
        .padding(TW.Space.m)
        .frame(minWidth: 280, minHeight: 200, alignment: .topLeading)
        .presentationBackground(Color.twSurface1)
        .presentationCompactAdaptation(.sheet)
        .presentationDetents([.medium, .large])
    }
}

struct DeviceReminderSelection: View {
    private let reminders = DeviceReminderStore.shared
    @State private var requestingAccess = false

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
        Toggle("Apple Erinnerungen", isOn: Binding(get: { reminders.isEnabled }, set: { enabled in
            if enabled {
                requestingAccess = true
                Task {
                    await reminders.enable()
                    requestingAccess = false
                }
            } else {
                reminders.isEnabled = false
            }
        }))
        .disabled(requestingAccess)
        if reminders.denied {
            Text("Zugriff verweigert. Erlaube Tagwerk den Zugriff unter Datenschutz & Sicherheit › Erinnerungen.")
                .font(.twMeta).foregroundStyle(Color.twTextSecondary)
        }
        if reminders.isActive {
            Text("Erinnerungen mit Fälligkeitsdatum anzeigen. Beim Abhaken wird die Erinnerung auch in Apple Erinnerungen erledigt.")
                .font(.twCaption).foregroundStyle(Color.twTextSecondary)
            ForEach(reminders.lists, id: \.calendarIdentifier) { list in
                let color = Color(cgColor: list.cgColor)
                Toggle(isOn: Binding(get: { reminders.isVisible(list) }, set: { reminders.setVisible($0, list) })) {
                    Label { Text(list.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(color) }
                }.tint(color)
            }
        }
        }
    }
}

/// Termine, die den ganzen Tag dauern, als Kapseln über dem Raster (mit Platz für die Stundenspalte).
struct AllDayRow: View {
    let days: [Date]
    let events: (Date) -> [DeviceEvent]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Color.clear.frame(width: TW.Size.hourLabelWidth, height: 1)
            ForEach(days, id: \.self) { day in
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(events(day).filter(\.isAllDay)) { event in
                        DeviceEventLabel(event: event)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.bottom, TW.Space.xs)
    }
}

/// Eine Zeile „Termin“ in Kalenderfarbe für ganztägige Termine; antippen zeigt Einzelheiten.
struct DeviceEventLabel: View {
    let event: DeviceEvent
    @State private var showDetails = false

    var body: some View {
        Button { showDetails = true } label: {
            HStack(spacing: 4) {
                Circle().fill(event.color).frame(width: 6, height: 6)
                Text(event.title).font(.twCaption).lineLimit(1).foregroundStyle(Color.twTextSecondary)
            }
            .padding(.horizontal, TW.Space.xs).padding(.vertical, 2)
            .background(event.color.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(event.color.opacity(0.7), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle(in: Capsule())
        .padding(.horizontal, 2)
        .popover(isPresented: $showDetails) { DeviceEventDetails(event: event) }
        .accessibilityLabel("Kalendertermin \(event.title), ganztägig, \(event.calendarTitle)")
    }
}

/// Kleine Übersicht eines Termins, nicht bearbeitbar.
struct DeviceEventDetails: View {
    let event: DeviceEvent

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            Text(event.title).font(.twSection)
            Text(event.isAllDay ? "Ganztägig" : "\(TWFormat.clock(event.start))–\(TWFormat.clock(event.end))")
                .font(.twMeta).monospacedDigit()
            if let location = event.location, !location.isEmpty {
                Text(location).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            }
            HStack(spacing: TW.Space.xs) {
                Circle().fill(event.color).frame(width: 8, height: 8)
                Text("\(event.calendarTitle) · nur lesend").font(.twCaption).foregroundStyle(Color.twTextSecondary)
            }
        }
        .padding(TW.Space.m)
        .frame(minWidth: 220, alignment: .leading)
        .presentationCompactAdaptation(.popover)
    }
}


enum ReminderDrag {
    static let type = UTType(exportedAs: "com.lightcatcher77.tagwerk.reminder")
    static let prefix = "tagwerk-reminder:"

    static func provider(_ reminder: DeviceReminder) -> NSItemProvider {
        let payload = prefix + reminder.id
        let provider = NSItemProvider(object: payload as NSString)
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { completion in
            completion(payload.data(using: .utf8), nil)
            return nil
        }
        return provider
    }
}

struct DeviceReminderRow: View {
    let reminder: DeviceReminder
    var allowsReordering = true
    var calendarHeight: CGFloat?
    private let store = DeviceReminderStore.shared
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppState.self) private var app
    @State private var showError = false
    @State private var showTime = false
    @State private var selectedDate = Date()
    @State private var calendarWidth: CGFloat = .infinity

    var body: some View {
        if calendarHeight != nil && reminder.editable && !reminder.isCompleted {
            row.onDrag {
                app.tray.beginReminderDrag(reminder, inTray: false)
                return ReminderDrag.provider(reminder)
            } preview: {
                Text(reminder.title).onDisappear { app.tray.dragSessionEnded() }
            }
        } else {
            row
        }
    }

    @ViewBuilder
    private var row: some View {
        if allowsReordering {
            content.onDrop(of: [ReminderDrag.type], isTargeted: nil) { providers in
                guard let provider = providers.first else { return false }
                provider.loadDataRepresentation(forTypeIdentifier: ReminderDrag.type.identifier) { data, _ in
                    guard let data, let payload = String(data: data, encoding: .utf8), payload.hasPrefix(ReminderDrag.prefix) else { return }
                    let source = String(payload.dropFirst(ReminderDrag.prefix.count))
                    Task { @MainActor in store.move(source, before: reminder.id) }
                }
                return true
            }
        } else {
            content
        }
    }

    private var content: some View {
        let inCalendar = calendarHeight != nil
        let height = calendarHeight ?? TW.Size.tapTarget
        let compact = calendarWidth < TW.Size.compactBlockWidth
        let stacked = calendarWidth < TW.Size.calendarDayWidth && height >= TW.Size.timeBlockTitleMinHeight * 2
        let labelHeight = stacked ? height - TW.Size.timeBlockTitleMinHeight : height
        let controlWidth = compact ? TW.Size.check : TW.Size.timeBlockControlWidth
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: inCalendar ? TW.Size.timeBlockInset : TW.Space.s))
        return layout {
            Button {
                if store.setCompleted(reminder, to: !reminder.isCompleted) {
                    if !reminder.isCompleted {
                        toasts.show("„\(reminder.title)“ erledigt") {
                            if !store.setCompleted(reminder, to: false) {
                                let message = store.error ?? "Rückgängig fehlgeschlagen"
                                Task { @MainActor in toasts.show(message) }
                            }
                        }
                    }
                } else { showError = true }
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(inCalendar ? (compact ? Font.twMeta : .twBody).weight(.semibold) : nil)
                    .foregroundStyle(reminder.isCompleted ? Color.twSuccess : reminder.color)
                    .frame(width: inCalendar ? controlWidth : TW.Size.tapTarget,
                           height: stacked ? TW.Size.timeBlockTitleMinHeight : height)
                    .contentShape(Rectangle())
            }
            .twPlainButtonStyle()
            .twCheckboxPointer()
            .disabled(!reminder.editable)
            .accessibilityLabel("\(reminder.title) \(reminder.isCompleted ? "als offen markieren" : "erledigen")")
            Button {
                selectedDate = reminder.due
                showTime = true
            } label: {
                Group {
                    if inCalendar {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(reminder.title)
                                #if os(iOS)
                                .font(compact ? .twCaption : .twMeta)
                                #else
                                .font(.twCaption)
                                #endif
                                .foregroundStyle(Color.twTextPrimary)
                                .strikethrough(reminder.isCompleted)
                                .lineLimit(labelHeight >= TW.Size.chipSmall ? 2 : 1)
                                .minimumScaleFactor(0.82)
                                .layoutPriority(1)
                            if reminder.hasTime && !stacked && labelHeight >= TW.Size.timeBlockTitleMinHeight * 2 {
                                Text(TWFormat.clock(reminder.due))
                                    .font(.twCaption).monospacedDigit().foregroundStyle(Color.twTextSecondary).lineLimit(1)
                            }
                        }
                        .padding(.bottom, stacked ? TW.Size.timeBlockInset : 0)
                        .frame(maxWidth: .infinity, maxHeight: labelHeight, alignment: .leading)
                        .accessibilityLabel("Erinnerung: \(reminder.title), \(reminder.list)")
                    } else {
                        VStack(alignment: .leading, spacing: TW.Space.xxs) {
                            Text(reminder.title).font(.twBody).foregroundStyle(Color.twTextPrimary)
                                .strikethrough(reminder.isCompleted)
                            Text((reminder.hasTime ? "\(TWFormat.clock(reminder.due)) · " : "") + "Erinnerungen · \(reminder.list)")
                                .font(.twCaption).foregroundStyle(Color.twTextSecondary).lineLimit(1)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(minHeight: labelHeight, alignment: .leading)
                .contentShape(Rectangle())
            }.twPlainButtonStyle()
            if inCalendar && !compact {
                Image(systemName: "bell").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                    .accessibilityHidden(true)
            } else if !inCalendar && !reminder.isCompleted && reminder.editable {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(Color.twTextSecondary)
                    .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
                    .contentShape(Rectangle())
                    #if os(macOS)
                    .onDrag {
                        app.tray.beginReminderDrag(reminder, inTray: false)
                        return ReminderDrag.provider(reminder)
                    } preview: {
                        Text(reminder.title).onDisappear { app.tray.dragSessionEnded() }
                    }
                    #endif
                    .accessibilityLabel("Erinnerung verschieben")
            }
        }
        .padding(inCalendar ? 0 : TW.Space.xs)
        .padding(.leading, inCalendar ? TW.Size.blockStripe + TW.Size.timeBlockInset : 0)
        .padding(.trailing, inCalendar ? TW.Space.dot : 0)
        .frame(height: calendarHeight)
        .onGeometryChange(for: CGFloat.self) { inCalendar ? $0.size.width : .infinity }
            action: { calendarWidth = $0 }
        .clipped()
        #if os(iOS)
        .overlay {
            if !inCalendar && !reminder.isCompleted && reminder.editable {
                TaskGripDragSource(reminder: reminder, tray: app.tray)
            }
        }
        #endif
        .background {
            if inCalendar {
                BlockSurface(color: reminder.color, planned: false, isPrimary: true, look: .planned)
            } else {
                RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1)
            }
        }
        .padding(.horizontal, inCalendar ? TW.Size.timeBlockInset : 0)
        .sheet(isPresented: $showTime) {
            NavigationStack {
                Form {
                    DatePicker("Uhrzeit", selection: $selectedDate, displayedComponents: .hourAndMinute)
                    DatePicker("Datum", selection: $selectedDate, displayedComponents: .date)
                }
                .navigationTitle(reminder.title)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { showTime = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") {
                            if store.setDue(reminder, to: selectedDate) { showTime = false }
                            else { showError = true }
                        }.disabled(!reminder.editable || reminder.isCompleted)
                    }
                }
            }
        }
        .alert("Erinnerung", isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: { Text(store.error ?? "") }
    }
}
