# Tagwerk

Persönliche Aufgaben- und Fokus-App für Mac, iPhone und iPad (SwiftUI, iOS 26 / macOS 26, Liquid Glass).

## Stand: Prototyp 0.3 (Screens und Abläufe eng an der Vorbild-App Quest)

- **Navigation (Mac):** Tabs oben wie in Quest: Start · Plan · Kalender · Quests · Rückblick, Fokus über die Timer-Pille (F).
- **iPhone:** Tab-Leiste Start · Plan · Kalender · Quests und Plus (Schnelleingabe mit `#Quest`). Seitenköpfe wie am Mac, Knöpfe als Glas-Kreise: auf Start Fokus und Einstellungen, im Kalender Logbuch, Rückblick und „Arbeit erfassen“. Kalender als Tagesansicht mit antippbarer Tagesleiste (gestern bis in sieben Tagen). Statt Einzeltasten: Wischen nach rechts startet den Timer, nach links „Erledigt“ / „Auf morgen“, langes Drücken öffnet das Menü (Verschieben, Quest ändern, Löschen), Tippen öffnet die Aufgabe.
- **Start:** Datum als Überschrift, rechts oben Zeit heute und Wochenbalken. Links eine gemeinsame, frei sortierbare Liste aus Quest- und sonstigen Aufgaben mit Eingabefeld oben (Oben/Unten, `#Quest`), Quest-Filter und Auge für „Sonstiges“, Play/Pause direkt an der Karte, Erledigtes als Stapel. Ganz oben überfällige Aufgaben der Vortage mit „Heute“ und Kalender für einen der nächsten sieben Tage. Rechts die Tages-Zeitleiste mit erfasster Zeit und Jetzt-Linie.
- **Plan:** gestern, heute und die folgenden sieben Tage, eine Spalte pro Tag mit eigenem Eingabefeld und Ziehen & Ablegen, heute hervorgehoben, dazu die Spalte „Irgendwann“ (Backlog). Filter und Auge wie auf Start.
- **Kalender:** Raster von gestern bis in sieben Tagen mit Stundenachse und erfassten Zeitblöcken, Tagessummen, Quest-Zeit dieser Woche gegen das Ziel, „Arbeit erfassen“.
- **Fokus:** Zurück-Pfeil, „FOKUS · QUEST“, großer Timer, Status „LÄUFT / PAUSIERT“, Knöpfe „Pausieren/Fortsetzen“ und „Abschließen“ (springt zur nächsten Aufgabe). Pomodoro optional.
- **Quests:** Kennzahlen, Aktiv · n / Abgeschlossen · n, Karten-Raster mit Wochenzeit, Gesamtzeit und Deliverables, „+ Neue Quest“-Karte. Detailseite mit Deliverables, Quest bearbeiten/abschließen.
- **Rückblick:** Quest-Stunden gegen das Wochenziel, Tagesdurchschnitt, Anteil Quest-Arbeit, Stunden pro Tag und nach Quest, letzte Wochen, erledigte Aufgaben nach Tag, Deliverables, drei Reflexionsfragen.
- **Einstellungen:** Wochenziel, Pomodoro (Mac: Tagwerk › Einstellungen…, iPhone: Zahnrad unter „Start“).
- **Mac-Kürzel** wie in Quest (nur wenn kein Textfeld aktiv ist, Esc löst den Fokus): H P C F Q R wechseln die Ansicht, N neue Aufgabe, V Sonstiges ein/aus. Auf der Aufgabe unter dem Mauszeiger: Leertaste Timer, X erledigt, T heute, D morgen, W nächste Woche, ⌘⌫ löschen. Laufender Timer auch in der Menüleiste.
- **Live-Aktivität (iPhone):** Läuft der Timer, zeigen Sperrbildschirm und Dynamic Island Aufgabe, Quest-Farbe, Zeit (läuft selbst weiter), Fortschritt und „Pausiert“; mit Pomodoro die Restzeit der Phase. Widget-Extension `TagwerkLiveActivity`, gemeinsame Daten in `Shared/`.
- Daten lokal per SwiftData (kein Apple-Developer-Account nötig). Die Modelle sind so gebaut, dass iCloud-Sync später eingeschaltet werden kann. Beim ersten Start werden Beispiel-Daten angelegt.

Noch nicht enthalten: wiederkehrende Aufgaben, ⌘K-Befehlsleiste, Kürzel-Übersicht (?), Zeitblöcke planen, Pause-Knopf in der Live-Aktivität, iCloud-Sync.

## Starten

1. `Tagwerk.xcodeproj` in Xcode öffnen.
2. Oben in der Leiste als Ziel **My Mac** wählen und auf ▶︎ klicken (⌘R).
3. Für das iPhone: als Ziel einen iPhone-Simulator wählen und ▶︎ klicken.

Design-Vorgabe: [`docs/Tagwerk-Design-System.md`](docs/Tagwerk-Design-System.md) (v1.0). Farben, Schriften, Abstände und Glas liegen in `Tagwerk/DesignSystem/`.
