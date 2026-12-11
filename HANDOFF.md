# HANDOFF – Tagwerk für Codex

## Aktueller Stand – 11.12.2026

- **Verbindlicher Arbeitsort:** ausschließlich `/Volumes/Tagwerk Arbeit/Tagwerk`. Falls nötig `/Volumes/SoftwareKer/Tagwerk-Arbeit.sparsebundle` einbinden. Der Abschnitt 8 unten beschreibt einen historischen, nicht mehr gültigen iCloud-Arbeitsweg; die iCloud-Kopie nicht bearbeiten. Auf dem Stick liegt derzeit kein `.git`-Ordner. Git-Stand vor einer Übernahme mit dem privaten Repository vergleichen.
- **Kalender iPhone:** In `TimeGrid.swift` wird die Drop-Fläche nur während eines aktiven Drags eingeblendet. Eine native Haltegeste am Raster lässt vertikales Scrollen zu und nimmt Rücksicht auf vorhandene Blöcke und Termine. Im iPhone-18-Pro-Simulator wurden Wischen über das Raster, horizontaler Tageswechsel und langes Halten auf freier Fläche erfolgreich geprüft. Die bestehende Pinch-Geste wurde beibehalten, aber nicht mit zwei Fingern getestet. Ein tatsächlicher Drop aus der Ablage und das Verhalten auf dem iPhone bleiben zu prüfen. Das aktuelle iPhone wurde noch nicht mit dieser Änderung aktualisiert.
- **Notizen offen:** Der gewünschte hängende Einzug für mehrzeilige Listen- und Checklistenpunkte ist noch nicht umgesetzt. Versuche mit SwiftUI-Absatzattributen und nativer Textspeicher-Formatierung wurden nach nicht erfolgreicher Simulatorprüfung zurückgenommen. Keine ungeprüfte Lösung als erledigt darstellen; vollständige Texteingabe, bestehende Formatierung, Checkboxen und Cursor erhalten.
- **Ablage/Sortieren:** Kalender-Ablage nutzt unterminierte Aufgaben und datierte Apple-Erinnerungen. In „Heute“ fehlen Erinnerungen, die bereits dort fällig/überfällig angezeigt werden. Datumslose Apple-Erinnerungen werden nicht geladen. Datierte Erinnerungen können über `moveToDay` verschoben werden. Rückgängig-Toast ist während des Ziehens verborgen, Listen haben unten mehr Freiraum, und der native iPhone-Griff gibt beim Drag-Beginn haptisches Feedback. Diese Änderungen sind gebaut, aber Erinnerungs-Drops und Haptik auf dem iPhone noch nicht vollständig abgenommen.
- **Vorssaint-Timer:** `TimerStore` sendet beim Pausieren die in Tagwerk gespeicherte Zeit als `pause?elapsed=…`. Das separate Projekt `~/vorssaint-utils` unterstützt den Wert rückwärtskompatibel; Vorssaint wurde aktualisiert. Praxistest: künstliche Abweichung 4:52 gegenüber rund 0:20 wurde beim Pausieren auf beiden Anzeigen zu 0:23 korrigiert. Vorssaint enthält daneben bereits vorhandene, unabhängige lokale Änderungen; diese nicht überschreiben. Die Testaufgabe samt Test-Zeiteinträgen wurde gelöscht.
- **CloudKit offen:** Die Testaufgabe verschwand auf dem iPhone erst nach App-Neustart. Daniel wünscht möglichst zeitnahen Abgleich; Ursache und Lösung sind nicht belegt. iOS hat `remote-notification` in `Tagwerk-Info.plist`, `aps-environment`, CloudKit-Entitlement und Registrierung für Remote Notifications. SwiftData/Core Data steuert Importe über CloudKit und Systembenachrichtigungen; lokales häufiges Fetching erzwingt keinen Cloud-Import. Ein Echtzeit-Versprechen wäre falsch. Beide Geräte nutzen laut Daniel Xcode-Builds; iPhone für Diagnose per Kabel verbunden.
- **Prüfung:** Signierter iOS-Simulator-Debug-Build am 11.12. erfolgreich ohne gemeldete Warnung; macOS-Debug-Build erfolgreich mit Warnung „Metadata extraction skipped, no AppIntents.framework dependency found“. Simulator über Device Hub; nicht mit `CODE_SIGNING_ALLOWED=NO` starten, da der CloudKit-Start damit abstürzte. Build-Zwischenspeicher ausschließlich `/tmp/tagwerk-build` verwenden. Die Simulatorprüfung beweist weder Pinch noch CloudKit-Abgleich auf echten Geräten.
- **Impeccable-Hooks:** in `~/.codex/hooks.json` installiert; beide Hooks sind in der Codex-Konfiguration als vertraut hinterlegt. Eine reale Hook-Ausführung bei einer Oberflächenänderung ist noch nicht beobachtet.

Die Angaben unten sind ältere Projektgeschichte; bei Widersprüchen gilt dieser Abschnitt und `AGENTS.md`.

Historischer Stand: 6.12.2026, 21:30 Uhr (Europe/Berlin; damaliger main `0686a28`, PR #47 und #48 gemergt). Ergänzungen zum Plan-/Kalender-Drag und zum aktuellen Buildstand stehen in Abschnitt 11. Diese Datei fasst zusammen, was ein neuer Agent (Codex) wissen muss, um an Tagwerk weiterzubauen. Verbindlich bleiben `CLAUDE.md` (Arbeitsregeln) und `docs/Tagwerk-Design-System.md` (Design). Antworten an Daniel immer auf Deutsch.

---

## Aktueller Designversuch: Obsidian (11.12.2026)

**Status:** Daniel möchte Farben und Schrift an sein Obsidian-Design anlehnen und zunächst eine getrennte Vorschau beurteilen. Er hat die Übernahme in die Hauptversion bisher nicht beauftragt. Die folgenden Punkte beschreiben einen **Entwurf**, keine Änderung der verbindlichen Designvorgabe oder eine Freigabe zur Übernahme. Das eigentliche Tagwerk-Projekt für weitere Arbeit liegt ausschließlich unter `/Volumes/Tagwerk Arbeit/Tagwerk` (siehe `AGENTS.md`).

### Gestaltungsvorgabe

- Nur Farben und Schrift umstellen, jeweils für Hell und Dunkel. Liquid Glass, Radien, Layout und Komponenten beibehalten; die zehn bestehenden Quest-Farben als Datenfarben nicht verändern, sondern ihren Kontrast auf den neuen Flächen prüfen und Auffälligkeiten melden. Timer-Ziffern und Monospace sollen Systemschrift bleiben.
- Daniel hat ausdrücklich betont, dass ihm der dunkelblaue Hintergrund und das Beige aus Obsidian wichtig sind. Gewünschte Rollen:

| Rolle | Hell | Dunkel |
| --- | --- | --- |
| Hintergrund | `#EEE6DD` | `#0F1A33` |
| Seitenflächen / Leisten | `#E6DBD1` | `#0B1327` |
| Tiefste Fläche / Eingaben | `#DDD0C6` | `#070C1A` |
| Karten / Fläche 0 | `#DCD3CB` | `#192747` |
| Fläche 1 / Hover | `#D1C9C2` | `#23345A` |
| Fläche 2 / Fokus-Rahmen | `#CAC1B9` | `#324773` |
| Rahmen / Trennlinien | `#D1C9C2` | `#192747` |
| Text normal | `#575279` | `#C6CEEF` |
| Text gedämpft | `#525252` | `#B5BDDC` |
| Akzent Bedienung | `#3F6BD6` | `#3F6BD6` |
| Akzent Hover | `#5580E0` | `#5580E0` |
| Zweiter Akzent | `#16406C` | `#11B7C5` |
| Links | `#16406C` | `#0AD1D0` |

- Überschriften in Textfarbe, nicht in den bunten Obsidian-Überschriftenfarben. Das Akzentblau ist für normalen kleinen Text zu kontrastarm; Kontraste im tatsächlichen Kontext prüfen.
- Schrift: **Nunito Sans** für Fließ- und UI-Text, regulär 400 und fett 700, normal und kursiv; **Fraunces** für Titel und Überschriften, Gewicht 800, Achse `SOFT = 100`. Daniel hat einen Obsidian-Screenshot mit kräftigen, weichen Fraunces-Überschriften und ruhigem Fließtext als Referenz gezeigt. Dynamic Type berücksichtigen. Titelgrößen an Tagwerks vorhandene Rollen anpassen, keine Layoutänderung voraussetzen.
- Das ursprüngliche Briefing lag unter `/Users/danielkerres/Downloads/CODEX-BRIEF.md`; es war bei dieser Dokumentation dort nicht mehr vorhanden. Die im Briefing ebenfalls genannte `Obsidian-Design.md` und die dort erwähnten Schriftdateien wurden in der damaligen Arbeitskopie nicht gefunden. Vollständige Schriften und OFL-Lizenzen wurden für die Vorschau von Google Fonts bezogen.

### Bereits erstellte separate Vorschau

- Eine frühere, vom Hauptprojekt getrennte experimentelle Kopie liegt zur **Referenz** unter `/Users/danielkerres/.codex/visualizations/2026/12/09/01a25d05-41ac-7833-b849-c89ac05acf4e/Tagwerk-Vorschau`. Sie basiert auf der damaligen iCloud-Kopie, nicht nachweislich auf dem jetzigen Stand des USB-Projekts. Nicht ungeprüft über das aktuelle Projekt kopieren; für weitere Arbeiten gilt der Projektpfad in `AGENTS.md`.
- Die Vorschau verwendet die genannten Basisfarben und eine eigens instanzierte Fraunces-Datei mit Gewicht 800 und `SOFT = 100`; Nunito Sans ist eingebunden. Die Vorschau ist nicht vollständig: Nicht alle direkten Systemfarben/-schriften und Rollen wurden angepasst, die exakten Achsen/Schriftstärken sind nicht überall geprüft, und einige Anzeigen verwenden weiterhin die Fraunces-Abschnittsrolle für Zeitwerte. Die hellen und dunklen Startansichten wurden im iPhone-Simulator angesehen. Der Platzhalter des Aufgabenfeldes war im Dunkelmodus sehr blass.
- iPhone- und Mac-Build der damaligen Vorschau waren erfolgreich; beim Mac-Build gab es eine Warnung zur übersprungenen App-Intents-Metadatenextraktion. Start, Plan, Kalender, Quests, Fokus und Rückblick wurden **nicht** vollständig in beiden Modi geprüft; Quest-Farbkontraste wurden nicht vollständig geprüft. Keine Aussage über den Buildstand des aktuellen USB-Projekts.
- Auf Daniels iPhone wurde die Vorschau als separate App **„Tagwerk Vorschau“** mit Bundle-ID `com.lightcatcher77.tagwerk.vorschau` installiert; die bestehende App `com.lightcatcher77.tagwerk` blieb daneben erhalten. Die Vorschau verwendet eine eigene lokale SwiftData-Datenbank ohne CloudKit; sie enthält daher nicht die Daten der Haupt-App. Dies ist ein Teststand, keine Synchronisationslösung.
- Beispielbilder: `.../tagwerk-schrift-hell.png` und `.../tagwerk-dunkel-korrigiert.png` im oben genannten Visualisierungsordner. Die frühere Datei `tagwerk-schrift-vorschau.png` ist leer und nicht als Referenz verwenden.

### Bei einer späteren Umsetzung

Zuerst Daniels Entscheidung zur Übernahme und den aktuellen Stand des USB-Projekts klären. Dann Farb-/Schrift-Tokens und direkte Schwarz-/Weiß-/Systemfarben prüfen, tatsächliche Text- und Quest-Kontraste ermitteln, Timer-Ziffern in Systemschrift halten und alle genannten Ansichten auf iPhone und Mac in beiden Modi visuell prüfen. Projektregeln und den gemeinsamen Build-Ordner `/tmp/tagwerk-build` beachten; Änderungen am Designsystem nur im Rahmen des dann beauftragten Umfangs.

---

## 1. Vision und Herkunft

- **Was:** Persönliche To-Do- und Fokus-App („Tagwerk“) für Daniel, nur für den Eigengebrauch, keine Veröffentlichung im App Store. Ziel: Effizienz und Produktivität steigern.
- **Konzept-Quelle:** Video „Der beste Task Manager aller Zeiten“ von Niklas Steenfatt. Kernideen: Tagesplanung statt Zeitblöcke, Fokus-Screen mit einer Aufgabe, Timer/Zeiterfassung, Done-Liste/Logbuch, wöchentliche Reflexion, Inputziele, Quests (Ziele, verknüpft mit Aufgaben).
- **Vorlage-App:** „Quest“ v0.8.8 (ebenfalls von Niklas Steenfatt), liegt in `/Applications` auf Daniels MacBook Air. Quest-Kern: Quest → Aufgabe (genau ein Datum, kein Backlog) → Zeiteintrag. Tabs Start/Plan/Kalender/Fokus/Quests/Rückblick, ein Timer zur Zeit (Auto-Pause), Fokus mit Auto-Weiter, `#`-Quest-Auswahl, Undo-Toast statt Rückfrage, Einzeltasten-Kürzel, ⌘K. Dunkel mit Gold-Akzent (~#E8B960), 10 Quest-Farben.
  - In Quest **fehlt**: Reflexion mit Eingabe, Inputziele, Logbuch über Tage, Backlog, Notizen/Unteraufgaben, Zeitblock-Planung. Tagwerk ergänzt einiges davon.
- **Bewusste Abweichungen von Quest / Ideensammlung:**
  1. Eine gemeinsame, frei sortierbare Aufgabenliste (Quest-Aufgaben und sonstige gemischt, `TaskItem.sortIndex`).
  2. Spalte/Abschnitt „Irgendwann“ (Backlog), das Quest nicht hat.
  3. Ebene **Deliverables** unter Quests mit Frist und Fortschritt.
  4. Pomodoro im Fokus-Timer (in Einstellungen zuschaltbar).
  5. Klick auf Quest öffnet Detail (Deliverables, Habits); optionales Wochenpensum je Quest.
  6. Habits (wiederholbar je Quest, als Tagesaufgaben), Timeboxen (geplante Zeit je Quest), Geräte-Kalender (EventKit, nur lesend).
  7. Fokus-Timer sichtbar halten: Live Activity/Dynamic Island auf dem iPhone, am Mac Anzeige in der Notch über die Fremd-App „Vorssaint“ (siehe 8).
  8. Fokus: Notizen mit Formatierung (Listen, Checkboxen).

## 2. Plattformen und Reihenfolge

- SwiftUI, **macOS 26 / iOS 26** (aktuellste Xcode-Version, Daniel nutzt macOS 27.0.1 auf einem MacBook Air), Liquid Glass.
- Reihenfolge laut Daniel: zuerst Mac, dann iPhone, dann evtl. iPad. Erst Simulator, dann echtes iPhone (per Xcode mit kostenloser Apple-ID, 7 Tage gültig). iPhone und Mac sollen **konsistent aussehen**. iPad nutzt `PhoneRootView` mit Regular-Header (Layout-Probleme dort bekannt, siehe 9).
- SwiftData synchronisiert die bestehende Datenbank „Tagwerk-v2“ über den privaten Container `iCloud.com.lightcatcher77.tagwerk`. Einrichtung und Betrieb sind in der README beschrieben.
- Zusatz: EventKit (Geräte-Kalender lesen), ActivityKit (Live Activity, nur iOS).

## 3. Repo und Ordnerstruktur

Repo: `github.com/lightcatcher-77/tagwerk` (privat). Xcode-Projekt `Tagwerk.xcodeproj`, Ziele: App (Mac + iOS), Widget-Extension `TagwerkLiveActivity` (nur iOS).

```
CLAUDE.md                     Arbeitsregeln (Karpathy), verbindlich
docs/Tagwerk-Design-System.md Design-Vorgabe v1.0
Shared/                       Von App + Extension geteilt: TimerActivityAttributes, TimerControlIntent
TagwerkLiveActivity/          Live Activity (Sperrbildschirm, Dynamic Island)
Tagwerk/
  App/            TagwerkApp, AppState, MacRootView, PhoneRootView, TimerStore, TaskActions,
                  Settings, ToastCenter, DeviceCalendarStore
  DesignSystem/   Tokens/ (Color, Font, Glass, Metrics, Format) und Components/ (TaskCard,
                  QuestCard, QuickInputBar, DatePopover, TimerViews, UndoToast, ...)
  Features/       Today (Start), Plan, Calendar (CalendarView, TimeGrid, MonthView, PlannedTray,
                  DeviceCalendarViews), Focus, Quests (+Detail, DeliverableSheet), Review,
                  Logbook, Habits, Tasks (TaskRow, Edit-/DetailSheet, NotesEditor, SelectionBar,
                  Filter)
  Models/         Models, Dates (Day-Helfer), SampleData
```

Wichtige Bausteine:
- `AppState` (Navigation, Filter, Auswahlmodus, `questPath`, Ablage `tray`, `activeQuest`).
- `TaskActions` (zentral: `place`, `move`, `deleteAll` mit Undo; hier Änderungen an Aufgaben bündeln).
- `TimerStore` berechnet den aktuellen Timer aus synchronisierten `TimerCommand`-Zeitstempeln. Ein Fokusblock hat auf allen Geräten denselben `TimeEntry`.
- `ControlLayer` (schwebendes Plus rechts, Habit-Knopf links, Timer-Pille; per `safeAreaBar`).
- `Day.planDays` = gestern, heute, +7 Tage (Plan). Kalender ist nicht begrenzt.
- Zentrale Datumsauswahl: `TWDatePopover` / `TWDateField` (DatePopover.swift), sonst nichts Eigenes bauen.

## 4. Datenmodell (SwiftData, `Models/Models.swift`)

Hierarchie: **Quest → Deliverable → TaskItem → TimeEntry**, dazu Habit, Timebox, WeekReflection.

- `Quest`: name, colorRaw (10 Farben), symbol, targetDate, sortIndex, completedAt (nil = aktiv), weeklyHours (optionales Pensum), Beziehungen deliverables/tasks/timeboxes (cascade bzw. nullify), habits.
- `Deliverable`: name, dueDate (Frist), quest, tasks.
- `TaskItem`: uid (UUID, für Ziehen/Timer), title, `day` (Tagesanfang; **nil = „Irgendwann“**), sortIndex, estimatedMinutes, isDone/doneAt, notes + `notesFormat` (JSON, optional), quest, deliverable, habit, entries (cascade).
- `Habit`: name, quest, instances. „Zu Tag hinzufügen“ legt eine **neue Aufgabe** (`TaskItem.habit`) für genau diesen Tag an, nie doppelt am selben Tag; Erledigt-Status steckt in der Tagesaufgabe.
- `TimeEntry`: start, end, isPomodoro (true = Timer, false = nachgetragen), task.
- `Timebox`: start, end, quest – geplante Zeit, darf in der Zukunft liegen (PR #47 führt zusätzlich `Timebox.task` ein).
- `WeekReflection`: weekStart + drei Fragen (wentWell, heldBack, nextFocus).

Regeln: **alle Felder mit Standardwert, alle Beziehungen optional, Inverse angeben** (CloudKit). Speicherdatei heißt „Tagwerk-v2“; neue Modelle/Felder erwarten leichte Migration, **Daniel soll nach Schemaänderungen prüfen** (Habit und Timebox wurden so ergänzt, Migration nicht verifiziert).

Notizen: Text bleibt in `TaskItem.notes`; Formatierung als JSON in `notesFormat`. Passt der Text nicht zum Format (anderswo geändert), wird unformatiert angezeigt. Listen/Einzug/Checkboxen sind **Zeichen im Text** („• “, „1. “, Tab, „☐ “/„☑ “), weil `TextEditor` keine Listen kennt.

## 5. Design-System

- Verbindlich: `docs/Tagwerk-Design-System.md`. Farben, Schriften, Abstände und Glas **nur über die Tokens** in `Tagwerk/DesignSystem/Tokens/` (`TW.Size`, `Color+Tagwerk`, `Font+Tagwerk`, `Glass`, `Metrics`).
- Look: dunkel mit Gold-Akzent, Quest-Farben, Liquid Glass nach Apples Leitfaden (Steuerleiste unten per `safeAreaBar`, Glas-Knöpfe, `.glass`/`.glassProminent`).
- Bewusste, Daniel bekannte Abweichungen: Senden-Knopf der Schnelleingabe ist **solide** statt Glas auf Glas; MenuBarExtra wurde auf Wunsch entfernt (Abweichung von Design-System 5.19).
- Ansichten sehen auf iPhone und Mac gleich aus (PageHeader im Inhalt, keine Navigationsleiste auf Tab-Seiten am iPhone).

## 6. Arbeitsregeln (CLAUDE.md, Karpathy)

1. **Erst denken:** Annahmen nennen, bei Unklarheit fragen, mehrere Deutungen aufzeigen, einfacheren Weg nennen.
2. **Einfachheit:** nur das Verlangte, keine Abstraktion für Einmal-Code, keine ungefragte Konfigurierbarkeit.
3. **Chirurgisch:** nur nötige Zeilen ändern, Stil übernehmen, fremden toten Code melden statt löschen, eigene Reste entfernen.
4. **Zielgerichtet:** Erfolgskriterien vorher festlegen; für Tagwerk heißt „prüfen“: baut in Xcode ohne neue Warnungen und Ansicht im Simulator/Mac angesehen.

Daniel (3.12.): **Threads kurz halten**, für jeden größeren Fehler/jedes Feature einen neuen Thread.

## 7. Git-Regeln

- **Kleine Fixes direkt auf `main` committen und pushen**, ohne PR und ohne auf Daniels Merge zu warten.
- **Größere Features per Pull Request** (Daniel mergt; bei „merge alles“ auch mehrere).
- Auf der Cloud gibt es **kein Xcode/Swift**: Änderungen sind dort ungebaut. Das immer offen sagen („ungebaut, Build durch Daniel offen“).

## 8. Arbeitsweise mit Daniels Mac und dem iCloud-Ordner

- Projektordner auf dem Mac: `/Users/danielkerres/Library/Mobile Documents/com~apple~CloudDocs/Programmieren/Tagwerk` (iCloud Drive). `~/Downloads/Tagwerk` enthält nur Reste. Dateien dort liegen evtl. nur in der Cloud (nicht heruntergeladen).
- Daniel baut in Xcode aus dem iCloud-Ordner. Neue Versionen müssen **dort eingespielt** werden.
- **Immer den aktuellen main-Stand der Datei kopieren**, nie eine ältere Branch-Fassung (PR 13 überschrieb sonst einen Fix). Vorher Mac-Datei mit Repo vergleichen (md5sum gegen `git archive`-Snapshot), nachher erneut prüfen: der Mount lieferte beim Einspielen schon die ALTE Fassung.
- **Lokale Abweichungen im iCloud-Ordner, die NICHT überschrieben werden dürfen:**
  - `TagwerkApp.swift` enthält `TagwerkAppDelegate` (tagwerk://-Links für Vorssaint). Änderungen als **Patch** darauf anwenden.
  - `TimerStore.swift`, `FocusView.swift`, `TimerViews.swift`, `Format.swift` haben die lokale **Vorssaint-Focus-Fassung** (`VorssaintState`, `handle(url)`, `vorssaint://focus`, Sekundentakt), noch nicht auf main.
  - `project.pbxproj`: eigenes Development Team, `INFOPLIST_FILE = Tagwerk-Info.plist` (URL-Schema `tagwerk://`), Xcode-Upgrade-Warnungen. **Nie mit main überschreiben**, nur einzelne Zeilen einpflegen. Neue Einstellungen aus PRs (z. B. Kalender: `ENABLE_RESOURCE_ACCESS_CALENDARS = YES` und `INFOPLIST_KEY_NSCalendarsFullAccessUsageDescription`) müssen von Hand ergänzt werden; Stand 5.12.: Daniel gemeldet, ob eingetragen ist ungeprüft.
  - Mac-App-Icon: `Tagwerk/AppIconMac.icon` über `ASSETCATALOG_COMPILER_APPICON_NAME[sdk=macosx*] = AppIconMac` (2 Zeilen in pbxproj). iPhone-Icon im Asset-Katalog „AppIcon“ passte Daniel, nicht ändern.
  - Der Mac-Ordner kann lokale Änderungen enthalten (z. B. vom Xcode-Agent): **vor dem Überschreiben vergleichen**.
- Technik: iCloud-Dateien über `device_stage_files` laden statt md5sum auf Platzhalter; auf bestehende Mac-Dateien erst stagen, dann mit `expectedMtimeMs` committen.
- Computer-Use/Remote Control aus Projekt-Threads funktioniert bei Daniel nicht. Für Fehler in Xcode: „Claude Agent in Xcode“ (Einstellungen › Intelligence) oder Daniel schickt Konsole/Xcode-Zeile.

### Vorssaint (Notch-Anzeige, separates Projekt)
Daniel hat `vorssaint-utils` (GPL-3) geforkt (`github.com/lightcatcher-77/vorssaint-utils`, Klon `~/vorssaint-utils`, bauen mit `git pull && ./build.sh --install`). Wunsch: eigenes, aktivierbares Vorssaint-Feature „Fokus“ (Aufgabe, Quest-Farbe, Zeit, Fortschritt dauerhaft, parallel zur Musik). Bauplan `docs/FOCUS-FEATURE-PLAN.md` im Fork; Daniel baut es per Claude Code selbst. Danach stellt Tagwerk auf `vorssaint://focus`-Links um.

## 9. Bekannte Stolperfallen

- **Menüleisten-Label friert die App ein**, wenn es `TimelineView`/`TimerText` enthält. MenuBarExtra ist inzwischen entfernt (5.12.), nicht wieder einbauen ohne Sekundentakt per `.task`.
- **Layout-Endlosschleifen** (App friert ein, Xcode-Pause zeigt z. B. `DayTimeline.grid`): entstanden, wenn Breite per `onGeometryChange` am Außenrahmen gemessen wurde und Blöcke mit `frame(width)` + `padding` sich aufschaukelten. Breite am `grid` messen (−4). Auch `onGeometryChange`-Tracking je Zeile in Listen vermeiden (Hänger `mach_msg2_trap`). Tipp: Xcode-Pause-Knopf zeigt die Hängerstelle.
- **`TabView`-Pager mit hunderten Seiten** baute alle Kacheln samt Abfragen (Absturzverdacht): Wochenleiste ist jetzt ohne TabView (`DragGesture`, 7 Kacheln).
- **`.onMove` vs. `.draggable`/Drop-Ziele (iOS):** `.draggable` + `.contextMenu` öffnet beim langen Drücken zuerst das Menü. Für Tageswechsel in der iPhone-Planliste natives `.onMove` verwenden (Halten + leicht bewegen zieht sofort, Haltezeit nicht einstellbar). Keine zusätzlichen `.onDrag`-/`.onDrop`-Gesten auf Aufgabenzeilen legen: sie konkurrieren mit `.onMove` und können das Verschieben zwischen Tagen blockieren. Ablage-Drops in der Liste laufen über das Tagesziel-Overlay mit `DropDelegate`; nicht über die List-Zeilen. Eigene LongPress-Drag-Geste (PR #18) lehnte Daniel ab (unzuverlässig, blockierte Scrollen). Im Kalender bewährt: `onDrop` mit `DropDelegate` (`TimelineDropDelegate`, `.plainText`, `loadObject(NSString)`).
- iPhone-Plan: Tagesköpfe und Aufgaben stehen in EINEM `ForEach` mit `.onMove`; Tagesköpfe sind `moveDisabled`, Aufgaben werden dem Kopf darüber zugeordnet. Leere Tage zeigen keine zusätzlichen Drop-Zeilen.
- Mac-Plan-Spalten sind `ScrollView/LazyVStack`: dort gibt es **keine `swipeActions`** (nur in `List`: Start, iPhone-Plan, Quest-Detail). Die Ablage liefert `NSItemProvider` mit NSString/`public.plain-text`; Drop-Ziele müssen denselben Provider verarbeiten. In `PlanView.swift` verwenden Tagesköpfe, Spalten und Karten `onDrop` + `PlanDayDropDelegate` (Ablage auf Karte = davor, auf freie Fläche = hinten). Nicht zurück auf `.dropDestination(for: String.self)` wechseln: der Transfer von Ablage zu Plan war damit auf Mac nicht zuverlässig.
- Langdruck am Deliverable-Kopf im Quest-Detail wurde vom List-Ziehen abgefangen → Köpfe `.moveDisabled(true)`, `contextMenu` dort entfernt.
- `TextEditor` im Fokus: Höhe über unsichtbaren Spiegeltext, falls Scroll/Höhe nicht passt nachjustieren (verticalInset 8, horizontalInset 5, Zusatzhöhe 28). iPhone-Formatleiste ist Tastatur-Toolbar und braucht einen `NavigationStack` um das Sheet.
- Mac-Fenster adaptiv bis 400×480; Überlauf der Fensterleiste („»“) war bei Daniel nicht Vorssaint. Im sehr schmalen Fenster ungeprüft, ob Segment-Picker/Timer-Pille überlaufen.
- iPad: ~100 pt Leerraum unter der Toolbar im Kalender, Ursache ungeklärt (Fix-Versuche wirkten nicht); nächster Schritt wäre die Debug-View-Hierarchy von Daniel.
- Live Activity: Abschließen beendet den Timer **ohne** Weiterspringen (Daniel will das so). Start/Pause, Stopp, Abschließen über `TimerControlIntent` (Handler in `TagwerkApp.init`).
- Mac-Fokus: Stopp = `timer.clear()` (Zeit wird gebucht, keine Aufgabe fokussiert).

## 10. Stand der Features (6.12.)

Gebaut und in main (die Änderungshistorie enthält teils frühere, unbestätigte Simulatorstände):
- Start (Tagesliste mit Schnelleingabe `#Quest`, Überfällig-Block, Tages-Zeitleiste), Plan (gestern…+7, Irgendwann), Kalender (Wochen-/Tagesansicht, Monatsansicht, Zeitblöcke ziehen/verschieben/Griffe, Pinch-Zoom PR #46, Geplant-Ablage PR #42, zusammengefasste Einträge PR #43, Timeboxen PR #23, Gerätekalender lesend PR #39), Fokus (Timer, Pomodoro, Notizen), Quests (+Detail, Deliverables mit Frist, Pensum), Rückblick (Wochen, Reflexion), Logbuch, Einstellungen, Habits (PR #37, Habit-Symbol in Karte), Mehrfachauswahl (PR #26), Wischaktionen, Zentrale Datumsauswahl (PR #22), Live Activity (PR #17), Mac-Kürzel (H P C F Q R, N, V; Leertaste Timer, X erledigt, T/D/W Datum, ⌘⌫ löschen), schwebendes Plus + Habit-Knopf auch am Mac (PR #45).
- „Ziehen und Planen“ Teil 1 (PR #47, gemergt, Daniel: „passt“): `Timebox.task` (geplante Zeit je Aufgabe), Plan-Blöcke für Aufgaben in der Zukunft, Blockstile (`PlanLook`: none/planned/missed), Schraffur für verpasste Blöcke, Kreis oben rechts, Aktionen für Verpasstes.
- Teil 2 (PR #48, gemergt): Ablage als Glasfläche (`AblageTray` in `PlannedTray.swift`, Overlay im `ControlLayer`, `glassEffectID`-Morph) mit Reitern Aufgaben / Habits / Quests; Habits und Quests sind ziehbar. iPhone-Kalender v3 (`WeekRing`, `DayBar`, Menü) in `CalendarView.swift`. Plan nimmt Ablage-Drops an (`dropHabit`, `dropQuest`, Tages-Ablage wie „Auf morgen“ mit Undo).
- Kalender-Blöcke: kurze Blöcke zeigen ein antippbares Etikett (`BlockCallout`); Abschnitts-Popup zusammengefasster Einträge als skaliertes Fenster (0686a28).
- Notiz-Formatleiste (iPhone, 96be802): alle 9 Formate als einzelne Knöpfe, seitlich wischbar, „Fertig“ fest rechts.
- Irgendwann-Ablage im iPhone-Plan (PR #44 plus Nachbesserungen): Aufbau da, Ablegen auf Tages-Kacheln per `onDrop`; Daniels Bestätigung, dass es funktioniert, fehlt (siehe 11).
- Nachbesserung 6.12.2026, 21:25 Uhr: macOS- und iOS-Simulator-Builds erfolgreich. Die Mac-Ablage konnte visuell eingeblendet werden. Die iPhone-Planliste verwendet nur `.onMove` für Tageswechsel; eigene Zeilen-Drag-/Drop-Gesten wurden entfernt, da sie `.onMove` störten. Ablageaufgaben und Ablage-Habits/-Quests werden im iPhone-Plan über das Tagesziel-Overlay angenommen. Auf dem Mac unterstützen Tageskopf, Tagesspalte und Karten `public.plain-text`-Drops.
- Kalender-Nachbesserung 6.12.2026: Auf iPhone wird beim Wischen nur der neue Tag eingeschoben; die Entfernung der alten Tagesansicht ist `.identity`, damit alte Karten nicht beim zeitgleichen Scrollen kurz sichtbar bleiben. Griffe zum Bearbeiten erscheinen nach 0,22 s Halten statt 0,3 s.

README.md beschreibt noch „Prototyp 0.3“ und ist nicht auf dem neuesten Stand.

## 11. Offene Punkte und laufende Arbeit

**Laufend: Design-Änderungen „Ziehen und Planen“ in 3 PRs nacheinander** (Anleitung `ANLEITUNG.md` + 12 Bilder im iCloud-Ordner `Tagwerk/Design Änderungen/`):
- Teil 1 (PR #47) und Teil 2 (PR #48) sind **gemergt** (Ablage mit 3 Reitern, Morph 5.5, iPhone-Kalender v3), beide ungebaut in der Cloud entstanden; Daniel hat Teil 1 bestätigt.
- **Teil 3 ist begonnen, aber noch nicht vollständig abgenommen:**
  - iPhone: Ziel-Dock für Tagesziele mit bestehendem Move-/Habit-/Quest-Verhalten; Tabs nutzen natives Spring-Loading.
  - Ablage-Chip nutzt kompakte feste Schriftmaße und bricht „Ablage“ auch bei großer Systemschrift nicht mehr um.
  - iPad/Mac: linke Ablage für Aufgaben, Habits und Quests. Mac-Toolbar-Bereiche nutzen Spring-Loading mit Schnellziel-Popover; iPad-Tabs nutzen natives Spring-Loading.
  - Quest-Karten, Habit-Auswahl und Plan-Board-Aufgaben sind als Quellen eingebunden; Mac-Aufgabenzeilen starten systemisches Dragging. Plan-Board akzeptiert Habits/Quests mit Undo für das Ablegen.
- Noch offen: Anheben auf iPhone-TaskRow- und Kalender-Quellen, iPad-Schnellziel-Popovers, iPhone-Morph/visueller Dock-Feinschliff und manuelle Simulator-Abnahme.
- Die beiden visuellen Nacharbeiten aus Teil 2 sind inzwischen umgesetzt: Langes Drücken auf Wochenring/Tagesbalken zeigt die Zahlen; die Monatsansicht zeigt die Kalenderwochen.
- Die aktuellen Builds für macOS und iOS Simulator waren erfolgreich. Die manuelle Drag-Abnahme ist weiterhin offen: der UI-Steuerdienst lieferte beim Ziehen `noWindowsAvailable`; eine tatsächliche Drag-Geste konnte daher nicht bestätigt werden. Auf dem Mac wurden Planansicht und eingeblendete Ablage im frischen Build angesehen. Drag-Drop, iPhone-Wischverhalten, Popover und Monatslayout bitte noch manuell auf Gerät/Simulator abnehmen.
- Git: Der Entwicklungsbranch der Reihe wird nach dem Merge per Fast-Forward vom neuen main weitergeführt (Force-Push wird blockiert).
- Abweichung: Habits sind bei uns Tagesaufgaben (`TaskItem.habit`), kein eigenes Habit-Plan-Modell.

**Plan-Drag-Abnahme offen:** Daniel meldete erneut, dass das Verschieben zwischen Tagen und das Ziehen aus der Ablage in den Plan nicht funktioniert. Am 6.12.2026 wurden die Ziele auf dem Mac vereinheitlicht (`public.plain-text` + `PlanDayDropDelegate`) und die Tagesköpfe als Drop-Ziele ergänzt. Die iPhone-Planliste nutzt ausschließlich `.onMove` für Aufgaben zwischen Tagen; Ablage-Drops laufen weiterhin über Tagesziel-Kacheln im Overlay. Beide Plattformen bauen, aber echte Drag-Gesten konnten wegen `noWindowsAvailable` nicht ausgeführt werden. Nächster Schritt: auf Mac und iPhone je eine Ablage-Aufgabe in einen Plantag ziehen und eine vorhandene Aufgabe in den Nachbartag verschieben. Danach Daten wiederherstellen bzw. Rückgängig verwenden. Wenn es erneut fehlschlägt, Quelle/Ziel und Gerät genau erfassen; nicht wieder `.onDrop`-Ziele an iPhone-Listenzeilen hängen.

Weitere offene Punkte:
- Manuelle UI-Abnahme durch Daniel offen für Drag-Drop und Kalender-Wischanimation. macOS- und iOS-Simulator-Builds wurden am 6.12.2026 lokal erfolgreich ausgeführt.
- Nicht umgesetzt: wiederkehrende Aufgaben, ⌘K-Befehlsleiste, Kürzel-Übersicht (`?`), Pause in Live Activity (laut README; Knöpfe inzwischen vorhanden, README prüfen).
- Kalender-Redesign (PR #41) ohne: Undo beim Löschen, VoiceOver-Aktionen Beginn/Ende, Kontrast-erhöhen-Rand, Geräteevent-Cache. Geplant-Ablage ohne: VoiceOver „Zeit eintragen …“, Zielstunden-Label in Akzent, Reduce-Motion, Dynamic-Type-Wachstum. Referenzbilder lagen bei PR #41 nicht vor (nach Text gebaut).
- Datum im Bearbeiten-Sheet kann weiter als +7 liegen (dann im Plan unsichtbar). Mac-Kalender braucht bei 7–9 Spalten viel Breite.
- Quest-Detail: Auswahlleiste nur über Kontextmenü; Zurück per Tab („Quests“ erneut wählen leert `questPath`) am Mac ungeprüft.
- Schema um Habit/Timebox erweitert → Migration prüfen.

## 12. Praktische Hinweise für Codex

- Vor jeder Änderung `CLAUDE.md` und die betroffene Stelle im Design-System lesen; vorhandenen Stil übernehmen.
- Neue Sheets/Popover/Ablage-Logik möglichst über vorhandene Bausteine (`TaskActions`, `TWDatePopover`, `ControlLayer`, `PlannedTrayModel`) bauen.
- Nach einer Änderung klar schreiben, was **nicht** geprüft werden konnte (Build, Simulator), und Daniel eine konkrete Testanleitung geben.
- Wenn mehrere Threads/Agenten parallel an denselben Dateien arbeiten (Kalender, Plan, Quest-Detail), vor dem Einspielen in den iCloud-Ordner den main-Stand neu holen.
- Projekt-Gedächtnis des Claude-Projekts enthält Detailnotizen je Feature (z. B. Kalender, Ziehen/Sortieren, Habits); falls Zugriff fehlt, ist diese Datei die Kurzfassung.

## Nachtrag 9.12.2026 – Aufgaben am Mac sortieren

- Daniels Aufnahme zeigt Start am Mac: Ziehen reagiert verzögert, Einfügelinie fehlt.
- `TaskGripDragSource` hat jetzt auch eine AppKit-Fassung: Drag beginnt direkt am Griff, nimmt den ersten Klick auch im inaktiven Fenster an und meldet das Sitzungsende. `TaskRow` verwendet diese Quelle auf Start/Plan statt konkurrierender SwiftUI-Zeilen-Drag-Gesten.
- Start misst Kartenpositionen nun auf beiden Plattformen. Mac-Drop-Ziele melden Hover und Drop an dieselbe Einfügeberechnung; die blaue Linie liegt zwischen Karten, variable Kartenhöhen werden berücksichtigt. Die feste 44-Punkte-Grenze entfällt.
- iOS: Callback zum Drag-Ende auf `dragInteraction(_:session:didEndWith:)` berichtigt (der alte Methodenname war kein Delegate-Callback).
- Prüfung: signierter macOS-Debug-Build und iOS-Simulator-Build erfolgreich. Elf lokale Regressionstests mit den tatsächlichen Geometrie-/Sortierfunktionen bestanden (variable Höhen, List-Offset, Linie, aufwärts/abwärts).
- Echte Drag-Abnahme weiterhin offen: CUA meldet `windowNotFoundAtPosition`; das Aufgabenfenster ließ sich nur als kleine verzerrte Vorschau erfassen. Im laufenden Prozess ist die neue Version dadurch nicht bestätigt. Nächster Schritt: aus Xcode neu starten und auf Start eine Aufgabe am unteren Griff vor/nach eine andere ziehen; blaue Linie, Reihenfolge und Abbruch prüfen. Lokale Dateien im iCloud-Projekt geändert; hier liegt kein Git-Checkout vor.

### Zweite Korrektur 9.12.2026 – leere Mac-Drag-Vorschau

- Daniels zweite Aufnahme (17:21) zeigt die blaue Linie, aber die gezogene Aufgabe verschwindet. Die erste Mac-Korrektur blendete das Original aus und nutzte `cacheDisplay` des Fensters für eine SwiftUI-Karte; dabei blieb die Vorschau leer.
- Mac-Vorschau nun direkt über SwiftUI `ImageRenderer` aus einer Kartenkopie, einschließlich Umgebungswerten. Das Original bleibt auf Start abgedimmt sichtbar. Abbruch räumt den Drag sofort auf.
- Start verwendet am Mac eine dauerhaft vorhandene AppKit-Ablagefläche über der ganzen Liste statt SwiftUI-Drop-Zielen pro Zeile. Native Fensterkoordinaten werden direkt in Listenkoordinaten übersetzt; die Fläche reicht normale Klicks durch. Kein animiertes Neulayout der gesamten Liste bei jedem Wechsel der Einfügelinie.
- macOS- und iOS-Simulator-Build erfolgreich. Dauerhafte native Regressionstests: `bash Tests/run-task-drag-regression.sh [DerivedData-Pfad]`. Sie prüfen den tatsächlichen Vorschau-Renderer im offscreen NSHostingView, Bildinhalt, Griff-Hit-Testing, native Drag-Hover-/Drop-Callbacks, Koordinatenumrechnung, Payload, Aufräumen und Sortierung. Außerdem elf Geometrie-/Sortierprüfungen erfolgreich.
- Echte Mausgeste weiterhin nicht bestätigt: CUA liefert noch eine verzerrte Miniatur statt einer bedienbaren Fensteransicht. Die früheren Abnahmehinweise sind damit weiterhin offen. Neuer signierter Build liegt in Xcodes DerivedData; aus Xcode neu starten.

### iPhone-Griff und Kontextmenü, 9.12.

- `TaskMenuHost` wurde auf Start/Plan wiederhergestellt: Der SwiftUI-Karteninhalt mit Kontextmenü liegt in einem eigenen Hosting-Controller, der Griff außerhalb davon. Die UIKit-Trefferzone endet am oberen Rand der 16 pt hohen Griffzone statt 18 pt in den Karteninhalt zu ragen.
- iPhone-Simulator-Build erfolgreich. Simulator-GUI ließ sich über den Steuerdienst nicht öffnen; tatsächliches Langhalten an Inhalt und Griff sowie Drag müssen noch auf iPhone/Simulator geprüft werden.

### iPhone-Kontextmenü nach erneuter Rückmeldung

- Daniels Rückmeldung: Nach Wiederherstellung von `TaskMenuHost` erschien das Menü beim Halten des Karteninhalts nicht mehr. iPhone-Karten mit Griff nutzen jetzt ein UIKit-`UIContextMenuInteraction` direkt am Hosting-Controller des Inhalts; die Drag-Ansicht bleibt im separaten Griffbereich. Karten ohne Griff und macOS behalten das SwiftUI-Menü.
- Das native Menü bietet Auswählen, Timer, Datum, Quest-Zuordnung und Löschen. iOS-Simulator- und macOS-Build erfolgreich, Simulator-App über den Steuerdienst weiterhin nicht erreichbar. Tatsächlicher Langdruck und Ziehen auf einem Gerät bleiben zu prüfen.
