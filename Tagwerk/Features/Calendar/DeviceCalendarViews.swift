import SwiftUI
import EventKit

/// Kalenderauswahl im Kalender-Kopf: Gerätekalender ein- und ausschalten und einzelne Kalender wählen.
struct DeviceCalendarMenu: View {
    let store: DeviceCalendarStore

    var body: some View {
        Menu {
            if store.isActive {
                let groups = Dictionary(grouping: store.calendars, by: { $0.source.title })
                ForEach(groups.keys.sorted(), id: \.self) { source in
                    Section(source) {
                        ForEach(groups[source] ?? [], id: \.calendarIdentifier) { calendar in
                            Toggle(isOn: Binding(get: { store.isVisible(calendar) },
                                                 set: { store.setVisible($0, calendar) })) {
                                Label(calendar.title, systemImage: "circle.fill")
                            }
                            .tint(Color(cgColor: calendar.cgColor))
                        }
                    }
                }
                Divider()
                Button("Gerätekalender ausblenden", systemImage: "eye.slash") { store.isEnabled = false }
            } else if store.denied {
                Text("Zugriff verweigert. In den Systemeinstellungen unter Datenschutz & Sicherheit › Kalender erlauben.")
            } else {
                Button("Gerätekalender einblenden", systemImage: "calendar.badge.plus") {
                    Task { await store.enable() }
                }
            }
        } label: {
            Image(systemName: store.isActive ? "calendar.badge.checkmark" : "calendar.badge.plus")
                .foregroundStyle(store.isActive ? Color.twAccent : Color.twTextPrimary)
                .frame(width: TW.Size.headerButton, height: TW.Size.headerButton)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Gerätekalender")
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
                .frame(minWidth: TW.Size.calendarDayMinWidth, maxWidth: .infinity, alignment: .leading)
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
            .overlay(Capsule().stroke(event.color.opacity(0.7), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            Text(event.isAllDay ? "Ganztägig" : "\(TWFormat.clock(event.start)) – \(TWFormat.clock(event.end))")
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
