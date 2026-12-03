# Tagwerk

Persönliche Aufgaben- und Fokus-App für Mac, iPhone und iPad (SwiftUI, iOS 26 / macOS 26, Liquid Glass).

## Stand: Prototyp 0.2 (Aufbau wie die Vorbild-App Quest)

- **Heute:** gemeinsame, frei sortierbare Liste aus Quest-Aufgaben und sonstigen Aufgaben, liegengebliebene Aufgaben rutschen mit. Schnelleingabe mit `#Quest` (auch neue Quest direkt anlegen). Quest-Zeit heute und diese Woche gegen das Wochenziel. Erledigtes unten, Undo-Toast statt Rückfrage.
- **Woche planen:** jede Aufgabe hat genau einen Tag oder steht unter „Irgendwann“ (Backlog). Mac/iPad: eine Spalte pro Tag mit Ziehen & Ablegen, iPhone: Liste nach Tagen.
- **Fokus:** öffnen startet keinen Timer. Es läuft immer nur ein Timer; ein zweiter Start pausiert den ersten. Pausieren bucht die Zeit ins Logbuch. „Abschließen“ springt zur nächsten Aufgabe. Pomodoro ist optional (Einstellungen).
- **Quests:** Quest → Deliverable → Aufgabe, Aktiv/Abgeschlossen, Quest abschließen.
- **Logbuch:** alle Zeiten nach Tag, „Zeit nachtragen“.
- **Rückblick:** Stunden gegen das Wochenziel, Stunden pro Tag und pro Quest, Deliverables, drei Reflexionsfragen pro Woche.
- **Einstellungen:** Wochenziel, Pomodoro (Mac: Tagwerk › Einstellungen…, iPhone: Zahnrad unter „Heute“).
- **Mac-Kürzel** auf der Aufgabe unter dem Mauszeiger: Leertaste Timer, X erledigt, T heute, D morgen, W nächste Woche. ⌘N neu, ⇧⌘F Fokus. Laufender Timer auch in der Menüleiste.
- Daten lokal per SwiftData (kein Apple-Developer-Account nötig). Die Modelle sind so gebaut, dass iCloud-Sync später eingeschaltet werden kann. Beim ersten Start werden Beispiel-Daten angelegt.

Noch nicht enthalten: Kalender mit Zeitblöcken, ⌘K-Befehlspalette, Live Activity / Dynamic Island, iCloud-Sync.

## Starten

1. `Tagwerk.xcodeproj` in Xcode öffnen.
2. Oben in der Leiste als Ziel **My Mac** wählen und auf ▶︎ klicken (⌘R).
3. Für das iPhone: als Ziel einen iPhone-Simulator wählen und ▶︎ klicken.

Design-Vorgabe: [`docs/Tagwerk-Design-System.md`](docs/Tagwerk-Design-System.md) (v1.0). Farben, Schriften, Abstände und Glas liegen in `Tagwerk/DesignSystem/`.
