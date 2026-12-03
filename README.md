# Tagwerk

Persönliche Aufgaben- und Fokus-App für Mac, iPhone und iPad (SwiftUI, iOS 26 / macOS 26, Liquid Glass).

## Stand: Prototyp 0.1

- **Heute:** gemischte, frei sortierbare Liste aus Quest-Aufgaben und sonstigen Aufgaben. Abhaken, „Auf morgen“, Löschen, Quest ändern (Wischen oder Kontextmenü), Undo-Toast.
- **Fokus:** ein Timer gleichzeitig, Pomodoro (25 min Fokus, 5 min Pause, 4 Runden), Fokus-Screen mit Ring und dünnen Ziffern. Laufender Timer als Glas-Pille (iPhone unten, Mac in der Toolbar) und in der Mac-Menüleiste.
- **Quests:** Quest → Deliverable → Aufgabe mit Fortschritt (Balken und Ring) und erfasster Zeit.
- **Logbuch:** alle Fokus-Zeiten nach Tag gruppiert.
- Daten lokal per SwiftData (kein Apple-Developer-Account nötig). Die Modelle sind so gebaut, dass iCloud-Sync später eingeschaltet werden kann.
- Beim ersten Start werden Beispiel-Daten angelegt.

Noch nicht enthalten: Woche planen, Wochenreflexion, Einstellungen, Schnelleingabe mit `#Quest`, Live Activity / Dynamic Island, iCloud-Sync.

## Starten

1. `Tagwerk.xcodeproj` in Xcode öffnen.
2. Oben in der Leiste als Ziel **My Mac** wählen und auf ▶︎ klicken (⌘R).
3. Für das iPhone: als Ziel einen iPhone-Simulator wählen und ▶︎ klicken.

Design-Vorgabe: [`docs/Tagwerk-Design-System.md`](docs/Tagwerk-Design-System.md) (v1.0). Farben, Schriften, Abstände und Glas liegen in `Tagwerk/DesignSystem/`.
