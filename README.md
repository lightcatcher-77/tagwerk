# Tagwerk

Persönliche Aufgaben- und Fokus-App für Mac, iPhone und iPad. Entwickelt mit SwiftUI und SwiftData für macOS 26 / iOS 26; die Oberfläche verwendet Liquid Glass.

## Funktionen

- **Start und Plan:** Tagesaufgaben, Schnelleingabe mit `#Vision`, gemeinsame Sortierung, Überfälliges und „Irgendwann“.
- **Kalender:** Wochen-, Tages- und Monatsansicht, erfasste Zeit, geplante Timeboxen und Aufgabenblöcke, Pinch-Zoom, Gerätekalender (nur lesend) sowie eine Ablage für Aufgaben, Habits und Visionen.
- **Fokus:** Ein Timer zur Zeit, Pomodoro optional, formatierte Notizen und iPhone-Live-Aktivität mit Dynamic Island.
- **Visionen:** Aufgaben, Habits, Missionen mit Frist und optionalem Wochenpensum.
- **Rückblick und Logbuch:** Wochenübersicht, erledigte Aufgaben und Reflexion.
- **Mac-Kürzel:** `H P C F Q R` für Bereiche, `N` für eine Aufgabe, `V` für Sonstiges; auf der Aufgabe unter dem Mauszeiger: Leertaste für Timer, `X` erledigt, `T/D/W` für heute/morgen/nächste Woche, `⌘⌫` löschen.

## iCloud auf Mac, iPhone und iPad

Tagwerk behält die vorhandene lokale Datenbank und synchronisiert sie über die private CloudKit-Datenbank des angemeldeten Apple Accounts. Auf allen drei Geräten muss derselbe iCloud-Account für Tagwerk aktiviert sein. Beim ersten Abgleich kommen die bisherigen Aufgaben der Geräte zusammen. Neue Installationen legen keine zusätzlichen Beispieldaten an.

Start, Pause, Fortsetzen, Aufgabenwechsel und Stopp gelten geräteübergreifend. Auch die Rundenzahl und Phasendauer eines gestarteten Pomodoros werden mitgegeben. Beim Öffnen berechnet Tagwerk den Stand aus den ursprünglichen Zeitstempeln. Änderungen treffen ein, sobald iCloud sie zustellt. Offline erstellte Timerbefehle werden beim Wiederverbinden zeitlich eingeordnet.

Das App-Target verwendet den Container `iCloud.com.lightcatcher77.tagwerk` mit automatischer Signierung. Für TestFlight oder den App Store muss das CloudKit-Schema nach den Entwicklungstests in die Produktionsumgebung übernommen werden.

## Noch offen

- Wiederkehrende Aufgaben, `⌘K`-Befehlsleiste und Kürzelübersicht (`?`).
- Ziehen-und-Planen: universelles Anheben auf allen Ansichten, Ziel-Dock und Spring-Loading; die vorhandene Ablage und Kalender-Drops decken Teile des Entwurfs ab.
- Xcode-Build und Prüfung auf Mac sowie iPhone/iPad-Simulator für Änderungen, die in der Cloud entstanden sind.

## Starten

1. `Tagwerk.xcodeproj` in Xcode öffnen.
2. **My Mac** oder einen iPhone-Simulator als Ziel wählen.
3. Auf ▶︎ klicken (⌘R).

Das verbindliche Design-System steht in [`docs/Tagwerk-Design-System.md`](docs/Tagwerk-Design-System.md). Die Spezifikation für „Ziehen und Planen“ liegt in `Design Änderungen/Tagwerk-Ziehen-und-Planen.zip`.
