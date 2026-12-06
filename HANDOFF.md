# HANDOFF – Tagwerk für Codex

Stand: 6.12.2026 nachmittags (main `0686a28`, PR #47 und #48 gemergt, keine PR offen). Diese Datei fasst zusammen, was ein neuer Agent (Codex) wissen muss, um an Tagwerk weiterzubauen. Verbindlich bleiben `CLAUDE.md` (Arbeitsregeln) und `docs/Tagwerk-Design-System.md` (Design). Antworten an Daniel immer auf Deutsch.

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
- Daten **lokal mit SwiftData**, kein Apple-Developer-Account (iCloud-Sync braucht bezahlten Account, 99 €/Jahr – offene Frage an Daniel). Modelle sind CloudKit-kompatibel gehalten, Sync kommt später.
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
- `TimerStore` (ein Timer zur Zeit, bucht `TimeEntry`; `persist()` ruft Live-Activity-Sync auf iOS).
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
- **`.onMove` vs. `.draggable`/`dropDestination` (iOS):** `.draggable` + `.contextMenu` öffnet beim langen Drücken zuerst das Menü. Für Listen deshalb natives `.onMove` nehmen (Halten + leicht bewegen zieht sofort, Haltezeit nicht einstellbar). Eigene LongPress-Drag-Geste (PR #18) lehnte Daniel ab (unzuverlässig, blockierte Scrollen). `dropDestination` auf List-Zeilen zusammen mit `.onMove` funktioniert nicht zuverlässig; `onInsert` und DropDelegate-Overlay ebenfalls nicht (Hänger). Im Kalender bewährt: `onDrop` mit `DropDelegate` (`TimelineDropDelegate`, `.plainText`, `loadObject(NSString)`).
- iPhone-Plan: Tagesköpfe und Aufgaben stehen in EINEM `ForEach` mit `.onMove`; die Aufgabe gehört nach dem Ablegen zum Kopf darüber. Leere Tage brauchen Platz zwischen Köpfen (Köpfe nicht `moveDisabled`; Ziehen eines Kopfes wird in `move` ignoriert).
- Mac-Plan-Spalten sind `ScrollView/LazyVStack`: dort gibt es **keine `swipeActions`** (nur in `List`: Start, iPhone-Plan, Quest-Detail). Mac-Plan nutzt `draggable`/`dropDestination`, Ablegen auf Karte = davor, freie Fläche = hinten.
- Langdruck am Deliverable-Kopf im Quest-Detail wurde vom List-Ziehen abgefangen → Köpfe `.moveDisabled(true)`, `contextMenu` dort entfernt.
- `TextEditor` im Fokus: Höhe über unsichtbaren Spiegeltext, falls Scroll/Höhe nicht passt nachjustieren (verticalInset 8, horizontalInset 5, Zusatzhöhe 28). iPhone-Formatleiste ist Tastatur-Toolbar und braucht einen `NavigationStack` um das Sheet.
- Mac-Fenster adaptiv bis 400×480; Überlauf der Fensterleiste („»“) war bei Daniel nicht Vorssaint. Im sehr schmalen Fenster ungeprüft, ob Segment-Picker/Timer-Pille überlaufen.
- iPad: ~100 pt Leerraum unter der Toolbar im Kalender, Ursache ungeklärt (Fix-Versuche wirkten nicht); nächster Schritt wäre die Debug-View-Hierarchy von Daniel.
- Live Activity: Abschließen beendet den Timer **ohne** Weiterspringen (Daniel will das so). Start/Pause, Stopp, Abschließen über `TimerControlIntent` (Handler in `TagwerkApp.init`).
- Mac-Fokus: Stopp = `timer.clear()` (Zeit wird gebucht, keine Aufgabe fokussiert).

## 10. Stand der Features (6.12.)

Gebaut und in main (jeweils durch Daniel nur teilweise im Xcode geprüft; Cloud-Änderungen sind ungebaut):
- Start (Tagesliste mit Schnelleingabe `#Quest`, Überfällig-Block, Tages-Zeitleiste), Plan (gestern…+7, Irgendwann), Kalender (Wochen-/Tagesansicht, Monatsansicht, Zeitblöcke ziehen/verschieben/Griffe, Pinch-Zoom PR #46, Geplant-Ablage PR #42, zusammengefasste Einträge PR #43, Timeboxen PR #23, Gerätekalender lesend PR #39), Fokus (Timer, Pomodoro, Notizen), Quests (+Detail, Deliverables mit Frist, Pensum), Rückblick (Wochen, Reflexion), Logbuch, Einstellungen, Habits (PR #37, Habit-Symbol in Karte), Mehrfachauswahl (PR #26), Wischaktionen, Zentrale Datumsauswahl (PR #22), Live Activity (PR #17), Mac-Kürzel (H P C F Q R, N, V; Leertaste Timer, X erledigt, T/D/W Datum, ⌘⌫ löschen), schwebendes Plus + Habit-Knopf auch am Mac (PR #45).
- „Ziehen und Planen“ Teil 1 (PR #47, gemergt, Daniel: „passt“): `Timebox.task` (geplante Zeit je Aufgabe), Plan-Blöcke für Aufgaben in der Zukunft, Blockstile (`PlanLook`: none/planned/missed), Schraffur für verpasste Blöcke, Kreis oben rechts, Aktionen für Verpasstes.
- Teil 2 (PR #48, gemergt): Ablage als Glasfläche (`AblageTray` in `PlannedTray.swift`, Overlay im `ControlLayer`, `glassEffectID`-Morph) mit Reitern Aufgaben / Habits / Quests; Habits und Quests sind ziehbar. iPhone-Kalender v3 (`WeekRing`, `DayBar`, Menü) in `CalendarView.swift`. Plan nimmt Ablage-Drops an (`dropHabit`, `dropQuest`, Tages-Ablage wie „Auf morgen“ mit Undo).
- Kalender-Blöcke: kurze Blöcke zeigen ein antippbares Etikett (`BlockCallout`); Abschnitts-Popup zusammengefasster Einträge als skaliertes Fenster (0686a28).
- Notiz-Formatleiste (iPhone, 96be802): alle 9 Formate als einzelne Knöpfe, seitlich wischbar, „Fertig“ fest rechts.
- Irgendwann-Ablage im iPhone-Plan (PR #44 plus Nachbesserungen): Aufbau da, Ablegen auf Tages-Kacheln per `onDrop`; Daniels Bestätigung, dass es funktioniert, fehlt (siehe 11).

README.md beschreibt noch „Prototyp 0.3“ und ist nicht auf dem neuesten Stand.

## 11. Offene Punkte und laufende Arbeit

**Laufend: Design-Änderungen „Ziehen und Planen“ in 3 PRs nacheinander** (Anleitung `ANLEITUNG.md` + 12 Bilder im iCloud-Ordner `Tagwerk/Design Änderungen/`):
- Teil 1 (PR #47) und Teil 2 (PR #48) sind **gemergt** (Ablage mit 3 Reitern, Morph 5.5, iPhone-Kalender v3), beide ungebaut in der Cloud entstanden; Daniel hat Teil 1 bestätigt.
- **Teil 3 steht aus:** Anheben überall, Ziel-Dock, Ablage links auf iPad/Mac. Offen aus Teil 2: Popover auf Ring/Balken, KW im Monat, Tests.
- Git: Der Entwicklungsbranch der Reihe wird nach dem Merge per Fast-Forward vom neuen main weitergeführt (Force-Push wird blockiert).
- Abweichung: Habits sind bei uns Tagesaufgaben (`TaskItem.habit`), kein eigenes Habit-Plan-Modell.

**Irgendwann-Ablage im iPhone-Plan (Bestätigung durch Daniel offen; zuletzt meldete er, dass Ablegen nichts tat):** Vier Versuche (`dropDestination` auf Zeilen → `onInsert` → DropDelegate-Overlay → Tages-Kacheln mit `dropDestination` → Tages-Kacheln mit `onDrop`/DropDelegate, main `a4745c6`). Die Kacheln erscheinen, Ablegen tat beim 3. Versuch nichts; 4. Versuch von Daniel noch nicht bestätigt. Wunsch: soll sich wie „Verschieben in anderen Tag“ anfühlen. Wahrscheinlich geht es mit den Mustern aus dem Kalender (`TimelineDropDelegate`) – nicht erneut `List`-Zeilen als Ablageziel.

Weitere offene Punkte:
- Build/Test durch Daniel offen für die meisten Änderungen seit 4.12. (kein Xcode in der Cloud).
- Nicht umgesetzt: wiederkehrende Aufgaben, ⌘K-Befehlsleiste, Kürzel-Übersicht (`?`), Pause in Live Activity (laut README; Knöpfe inzwischen vorhanden, README prüfen), iCloud-Sync (Developer-Account offen).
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
