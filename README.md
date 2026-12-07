# Tagwerk

Persönliche Aufgaben- und Fokus-App für Mac, iPhone und iPad. Entwickelt mit SwiftUI und SwiftData für macOS 26 / iOS 26; die Oberfläche verwendet Liquid Glass.

## Funktionen

- **Start und Plan:** Tagesaufgaben, Schnelleingabe mit `#Quest`, gemeinsame Sortierung, Überfälliges und „Irgendwann“.
- **Kalender:** Wochen-, Tages- und Monatsansicht, erfasste Zeit, geplante Timeboxen und Aufgabenblöcke, Pinch-Zoom, Gerätekalender (nur lesend) sowie eine Ablage für Aufgaben, Habits und Quests.
- **Fokus:** Ein Timer zur Zeit, Pomodoro optional, formatierte Notizen und iPhone-Live-Aktivität mit Dynamic Island.
- **Quests:** Aufgaben, Habits, Deliverables mit Frist und optionalem Wochenpensum.
- **Rückblick und Logbuch:** Wochenübersicht, erledigte Aufgaben und Reflexion.
- **Mac-Kürzel:** `H P C F Q R` für Bereiche, `N` für eine Aufgabe, `V` für Sonstiges; auf der Aufgabe unter dem Mauszeiger: Leertaste für Timer, `X` erledigt, `T/D/W` für heute/morgen/nächste Woche, `⌘⌫` löschen.

Die Daten liegen lokal in SwiftData. Die Modelle sind für eine spätere iCloud-Synchronisierung vorbereitet; dafür ist ein Apple-Developer-Account erforderlich. Beim ersten Start werden Beispieldaten angelegt.

## Noch offen

- Wiederkehrende Aufgaben, `⌘K`-Befehlsleiste und Kürzelübersicht (`?`).
- iCloud-Synchronisierung und Prüfung der SwiftData-Migration für Habit und Timebox.
- Ziehen-und-Planen: universelles Anheben auf allen Ansichten, Ziel-Dock und Spring-Loading; die vorhandene Ablage und Kalender-Drops decken Teile des Entwurfs ab.
- Xcode-Build und Prüfung auf Mac sowie iPhone/iPad-Simulator für Änderungen, die in der Cloud entstanden sind.

## Starten

1. `Tagwerk.xcodeproj` in Xcode öffnen.
2. **My Mac** oder einen iPhone-Simulator als Ziel wählen.
3. Auf ▶︎ klicken (⌘R).

Das verbindliche Design-System steht in [`docs/Tagwerk-Design-System.md`](docs/Tagwerk-Design-System.md). Die Spezifikation für „Ziehen und Planen“ liegt in `Design Änderungen/Tagwerk-Ziehen-und-Planen.zip`.
