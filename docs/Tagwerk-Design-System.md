# Tagwerk – Design System (v1.0)

Persönliche Aufgaben- und Fokus-App für **iPhone und Mac**, native **SwiftUI** für **iOS 26 / macOS 26**.
Dieses Dokument ist die verbindliche Vorgabe für die Umsetzung. Es ist so geschrieben, dass Claude Code es direkt in Code übersetzen kann: Tokens, Komponenten, Screens, Verhalten, Barrierefreiheit und Referenz-Code.

> **Designquelle:** Design-System-Artefakt „Tagwerk“ (finale Richtung „Tagwerk“, Themes `tagwerk-dunkel` / `tagwerk-hell`). Bei Abweichungen gilt dieses Dokument.
> **Stand:** 3. Dezember 2026

---

## 0. Hinweise für Claude Code

1. **Erst Tokens, dann Komponenten, dann Screens.** Lege zuerst das Modul `DesignSystem/` an (Abschnitt 2), danach die Komponenten (Abschnitt 5), danach die Screens (Abschnitt 6).
2. **Keine Rohwerte in Views.** Farben, Schriften, Abstände, Radien und Animationen kommen ausschließlich aus `DesignSystem` (`Color.tw…`, `Font.tw…`, `TW.Space…`, `TW.Radius…`, `TW.Motion…`). Ein Hex-Wert oder eine Zahl für Padding in einer Screen-View ist ein Fehler.
3. **Native vor eigen.** Nutze die Systemkomponenten von iOS 26 / macOS 26 (TabView, NavigationSplitView, Toolbar, Sheet, Menu, Picker, Slider, Toggle, `.glassEffect`, `.buttonStyle(.glass)`). Eigene Komponenten nur dort, wo dieses Dokument sie beschreibt.
4. **Glas nur auf der Steuerebene.** Inhalte (Listen, Karten, Text) sind solide. Siehe 3.5.
5. **Ein Code für beide Plattformen.** Farben, Schriften, Komponenten und Icons sind identisch; nur Layout und Navigation passen sich per `#if os(macOS)` bzw. `horizontalSizeClass` an.
6. **API-Namen prüfen.** Die genannten SwiftUI-APIs entsprechen dem iOS-26-SDK (Liquid Glass). Wenn eine Signatur im aktuellen SDK abweicht, die nächstliegende offizielle API verwenden und das Verhalten aus diesem Dokument beibehalten.
7. **Previews:** Jede Komponente bekommt `#Preview`-Varianten für Hell, Dunkel, große Dynamic-Type-Stufe (`.accessibility2`) und „Transparenz reduzieren“.

---

## 1. Leitbild

**Stimmung:** Klar und vertraut wie iOS 26. Ruhige, solide Inhalte; darüber schwebt eine Steuerebene aus Liquid Glass. Die Vision-Farben sind die einzige Buntheit, Systemblau ist der eine Akzent. Der Timer trägt die Schrift der iPhone-Uhrzeit.

**Prinzipien**

| Prinzip | Bedeutung für die Umsetzung |
| --- | --- |
| Zwei Ebenen | Inhalt = solide Flächen. Steuerung = Liquid Glass (Tab-Leiste, Toolbars, schwebende Aktionen, Timer-Pille, Toast, Menüs, Sheets). |
| Farbe ordnet zu | Vision-Farben markieren Zugehörigkeit (Chip, Abhak-Kreis, Fortschritt, Ring). Der Akzent markiert nur, was gerade läuft oder die eine Primäraktion. |
| Laufende Zeit ist immer sichtbar | Ein laufender Timer erscheint in Tab-Accessory (iPhone), Toolbar (Mac), Dynamic Island/Live Activity und Menüleiste. |
| Fortschritt zeigen, nicht feiern | Keine Konfetti, keine Streak-Flammen, keine Ausrufezeichen. |
| Ruhe vor Dichte | Großzügige Abstände, eine Aktion pro Geste, wenig gleichzeitige Farben. |

**Datenmodell (für die UI relevant):** Vision (großes Ziel, eigene Farbe) → Mission (konkretes Ergebnis mit Fortschritt) → Tagesaufgabe → erfasste Zeit (Zeiteinträge). Im Code und in iCloud heißen Vision und Mission weiter `Quest` und `Deliverable`.

---

## 2. Projektstruktur

```
Tagwerk/
├─ DesignSystem/
│  ├─ Tokens/
│  │  ├─ Color+Tagwerk.swift        // 3.1 Farben, Quest-Farben
│  │  ├─ Font+Tagwerk.swift         // 3.2 Typografie
│  │  ├─ Metrics.swift              // 3.3 Abstände, Radien, Größen
│  │  ├─ Motion.swift               // 3.6 Animationen, Haptik
│  │  └─ Glass.swift                // 3.5 Glas-Modifier und Fallbacks
│  ├─ Components/
│  │  ├─ QuestChip.swift
│  │  ├─ CheckCircle.swift
│  │  ├─ TaskCard.swift
│  │  ├─ DeliverableProgress.swift  // Balken + Ring
│  │  ├─ QuestCard.swift
│  │  ├─ TimerPill.swift
│  │  ├─ FocusTimerView.swift
│  │  ├─ AmbientBackground.swift
│  │  ├─ UndoToast.swift
│  │  ├─ QuickInputBar.swift
│  │  ├─ SectionHeader.swift
│  │  └─ EmptyStateView.swift
│  └─ Icons.swift                   // 4 SF-Symbol-Namen
├─ Features/ (Today, WeekPlan, Focus, Quests, Logbook, Reflection, Settings)
├─ LiveActivity/ (Widget-Extension iOS)
└─ MenuBar/ (macOS)
```

---

## 3. Tokens

### 3.1 Farben

Semantische Farben, jeweils Dunkel / Hell. Alle Textfarben erfüllen mindestens 4,5:1 auf `background` und `surface1` in beiden Modi.

| Token (Swift) | Rolle | Dunkel | Hell |
| --- | --- | --- | --- |
| `Color.twBackground` | Fenster-/Listen-Hintergrund | `#000000` | `#F2F2F7` |
| `Color.twSurface1` | Karten, Zeilen (solide) | `#1C1C1E` | `#FFFFFF` |
| `Color.twSurface2` | Felder, Fortschritts-Spuren, Glas-Fallback | `#2C2C2E` | `#E5E5EA` |
| `Color.twTextPrimary` | Primärtext | `#FFFFFF` | `#000000` |
| `Color.twTextSecondary` | Metadaten, Platzhalter | `#AEAEB2` | `#636366` |
| `Color.twAccent` | Der eine Akzent (laufender Timer, Primäraktion, Fokusring) | `#409CFF` | `#005BBF` |
| `Color.twOnAccent` | Text/Symbol auf Akzentfläche | `#000000` | `#FFFFFF` |
| `Color.twSuccess` | Erledigt, Mission fertig | `#30D158` | `#1F7A37` |
| `Color.twWarning` | Pausiert, Zeitbudget überzogen, Deadline nah | `#FFD60A` | `#985600` |
| `Color.twDanger` | Löschen, Fehler (nur destruktiv) | `#FF6961` | `#C90014` |
| `Color.twHairline` | Trennlinien, Ränder bei „Kontrast erhöhen“ | `#38383A` | `#D1D1D6` |

**Regeln**

- `twAccent` ist auch der App-Tint (`.tint(.twAccent)`), damit Systemkomponenten passen.
- Auf Akzentflächen verwendet `twOnAccent` im hellen Modus Weiß und im dunklen Modus Schwarz, damit auch kleinere Beschriftungen gut lesbar bleiben.
- Akzent als Text oder Symbol immer `twAccentText`, `twAccent` nur für Flächen und Linien (im Obsidian-Dunkel sonst unter 3:1). Gefüllte Knöpfe: `.tint(.twAccent)`.
- `twSurface2` nie als Hintergrund für Akzent- oder Erfolgstext verwenden (Kontrast < 4,5:1).
- Vision-Farben niemals als Akzent missbrauchen und umgekehrt.

#### Vision-Farben

Zehn Farben; der Nutzer wählt pro Vision eine. Blau ist bewusst nicht enthalten (Akzent). Als Text und Symbol ≥ 4,5:1 auf `twBackground`/`twSurface1`; als Fläche immer nur getönt (16 % Deckkraft, bei „Transparenz reduzieren“ 24 %).

| `QuestColor` | Name | Dunkel | Hell |
| --- | --- | --- | --- |
| `.red` | Rot | `#FF7A72` | `#C4261E` |
| `.orange` | Orange | `#FFA54F` | `#A65300` |
| `.mint` | Mint | `#5AE0CF` | `#0A7268` |
| `.green` | Grün | `#4CD97B` | `#1C7A3B` |
| `.yellow` | Gelb | `#FFD54A` | `#7F6400` |
| `.cyan` | Cyan | `#5FD3F5` | `#086A85` |
| `.indigo` | Indigo | `#8E8BFF` | `#4B47C9` |
| `.violet` | Violett | `#C78BFF` | `#7A35B8` |
| `.pink` | Pink | `#FF7AB8` | `#B0215F` |
| `.brown` | Braun | `#C9A27E` | `#7A5636` |

Standard für neue Visionen: der Reihe nach, beginnend mit `.mint`, jeweils die am wenigsten genutzte Farbe.

### 3.2 Typografie

Ausschließlich Systemschrift: **SF Pro** (Text/Display), **SF Pro Rounded**, **SF Mono** nicht nötig. Alle Stile hängen an Text-Styles und skalieren mit Dynamic Type. Zahlen, die sich ändern (Zeiten, Prozent), immer mit `.monospacedDigit()`.

| Token | Rolle | Basis-Style | Größe/Zeile (pt) | Gewicht | Design |
| --- | --- | --- | --- | --- | --- |
| `.twLargeTitle` | Screen-Titel | `.largeTitle` | 34 / 41 | Bold | Rounded |
| `.twTitle` | Detail-Titel (Vision, Sheet) | `.title2` | 22 / 28 | Bold | Rounded |
| `.twSection` | Abschnittskopf | `.title3` | 20 / 25 | Bold | Rounded |
| `.twNumber` | große Kennzahl (Kachel, Vision-Karte) | `.title` | 28 / 34 | Semibold | Rounded |
| `.twTask` | Aufgabentitel | `.body` | 17 / 22 | Medium | Default |
| `.twBody` | Fließtext, Notizen | `.body` | 17 / 22 | Regular | Default |
| `.twMeta` | Metadaten | `.footnote` | 13 / 18 | Medium | Rounded |
| `.twCaption` | Labels, Hilfetext | `.caption` | 12 / 16 | Medium | Rounded |
| `.twChip` | Vision-Chip | `.caption` | 12 / 16 | Semibold | Rounded |
| `.twTimerInline` | Timer in Pille, Karte, Island | `.subheadline` | 15 / 20 | Semibold | Default |
| `.twTimerHero` | Fokus-Ziffern iPhone | relativ zu `.largeTitle` | **64** | **Semibold** | Default (wie die Uhrzeit in der iPhone-Statusleiste) |
| `.twTimerHeroMac` | Fokus-Ziffern Mac | relativ zu `.largeTitle` | **84** | **Semibold** | Default |
| `.twFocusTitle` | Aufgabentitel im Fokus | `.title2` | 22 / 28 | Semibold | Default |
| `.twFocusLabel` | „Notizen“ im Fokus | `.body` | 17 / 22 | Semibold | Default |
| `.twFocusBody` | Notiztext im Fokus | `.body` | 17 / 22 | Regular | Default |
| `.twFocusMeta` | Vision und Angaben im Fokus | `.footnote` | 13 / 18 | Medium | Default |

- Die Timer-Ziffern skalieren über `@ScaledMetric(relativeTo: .largeTitle)` bis höchstens 1,35×, Laufweite −2 pt (iPhone) bzw. −3 pt (Mac).
- Ab `.accessibility1` bricht die Metazeile der Aufgabenkarte unter den Titel um, und der Bogen im Fokus wird ausgeblendet (nur Ziffern).
- **Titel überall:** normale Groß- und Kleinschreibung, keine Versalien, keine gesperrte Laufweite. Seiten- und Kartentitel `.twSection` bzw. `.twLargeTitle`; im Obsidian-Design Fraunces, auch in System-Navigationsleisten. Seiten heißen wie ihr Tab.
- **Sehr große Schrift** (`dynamicTypeSize.isAccessibilitySize`): Zeilen rücken untereinander, nichts wird abgeschnitten.
- **Fokus-Screen:** in beiden Designs (Aktuell und Obsidian) nur SF Pro, keine Rounded-, Fraunces- oder Nunito-Schnitte. Normale Groß- und Kleinschreibung mit großem Anfangsbuchstaben („0:45 geplant“), keine Versalien, keine gesperrte Laufweite.

### 3.3 Abstände (8-pt-Raster)

| Token | Wert | Einsatz |
| --- | --- | --- |
| `TW.Space.xxs` | 4 | Icon ↔ Label in Chips; nur innerhalb von Elementen |
| `TW.Space.xs` | 8 | zwischen Chips; Zeilen innerhalb einer Karte |
| `TW.Space.s` | 12 | Karte ↔ Karte; kompakte Innenabstände |
| `TW.Space.m` | 16 | Seitenrand iPhone; Karten-Innenabstand horizontal |
| `TW.Space.l` | 24 | zwischen Abschnitten; Seitenrand Mac-Inhalt |
| `TW.Space.xl` | 32 | Großtitel ↔ erster Abschnitt |
| `TW.Space.xxl` | 48 | Luft um den Fokus-Timer |

Mindest-Trefferfläche: 44 × 44 pt (iPhone), 28 pt Höhe (Mac).

### 3.4 Eckradien

| Token | Wert | Einsatz |
| --- | --- | --- |
| `TW.Radius.xs` | 6 | Tag-Markierung im Eingabefeld |
| `TW.Radius.s` | 10 | Mac-Listenzeilen in der Seitenleiste, kleine Kacheln |
| `TW.Radius.m` | 16 | innere Elemente in Karten, Felder in Sheets (18) |
| `TW.Radius.card` | 26 | Aufgabenkarte, Vision-Karte, Mission-Karte |
| `TW.Radius.panel` | 24 | Mac-Glas-Panels (Sitzung, Popover 22) |
| `TW.Radius.sheet` | 38 | obere Ecken des Sheets |
| Kapsel | `Capsule()` | Tab-Leiste, Chips, Timer-Pille, Glas-Buttons, Toast, Eingabe |

**Konzentrisch:** innerer Radius = äußerer Radius − Innenabstand. Wo möglich `ConcentricRectangle()` bzw. `.containerShape(...)` verwenden. Kontinuierliche Ecken: `RoundedRectangle(cornerRadius:, style: .continuous)`.

### 3.5 Liquid Glass

**Wann Glas, wann solide**

| Glas | Solide |
| --- | --- |
| Tab-Leiste, Tab-Bottom-Accessory (Timer-Pille) | Aufgabenkarten, Vision- und Mission-Karten |
| Toolbars und Toolbar-Gruppen (iPhone oben, Mac) | Logbuch-Zeilen, Wochenraster, Reflexion |
| Mac-Seitenleiste (System) | Charts, Statistik |
| Schwebende Aktionen (+, Fokus-Steuerung) | Notiztext, Beschreibungen |
| Undo-Toast, Schnelleingabe, #-Vorschläge | Fokus-Hintergrund (Umgebungslicht, kein Glas) |
| Kontextmenü, Sheet (halbe Höhe), Menüleisten-Popover, Live Activity | Felder *innerhalb* eines Sheets (getönte Mulden, kein Glas) |

**Varianten**

| Variante | SwiftUI | Einsatz |
| --- | --- | --- |
| Regulär | `.glassEffect(.regular, in: .capsule)` / `.buttonStyle(.glass)` | Standard für alle Steuer-Elemente |
| Getönt | `.buttonStyle(.glassProminent)` mit `.tint(.twAccent)` oder `.glassEffect(.regular.tint(.twAccent))` | **genau eine** Primäraktion pro Screen (Start/Pause, Sichern, Senden) |
| Klar | `.glassEffect(.clear)` | nur über Farbe/Bild, z. B. Buttons auf dem Fokus-Umgebungslicht |
| Interaktiv | `.glassEffect(.regular.interactive())` | eigene tippbare Glas-Elemente (Pille, Cluster-Buttons) |
| Verbund | `GlassEffectContainer(spacing:)`, `.glassEffectID(_:in:)`, `.glassEffectUnion(id:namespace:)` | Toolbar-Cluster, Timer-Morph, Fokus-Steuerung |

**Regeln**

- Nie Glas auf Glas stapeln. Zusammengehörige Glas-Elemente in **einen** `GlassEffectContainer`.
- Glas nie hinter lesepflichtigem Text (Notizen, Beschreibungen).
- Inhalt darf unter Glas durchscrollen (Tab-Leiste, Toolbar). Dafür Listen bis unter die Leisten laufen lassen (`.scrollEdgeEffectStyle(.soft, for: .all)` bzw. Standard).
- **Transparenz reduzieren** (`@Environment(\.accessibilityReduceTransparency)`): Systemkomponenten regeln das selbst. Eigene Glas-Elemente fallen auf `twSurface2` mit 1-pt-`twHairline`-Rand zurück (Modifier `.twGlass()` in Anhang A erledigt das).
- **Kontrast erhöhen** (`colorSchemeContrast == .increased`): Karten erhalten 1-pt-Rand `twHairline`, Haarlinien werden zu `twTextSecondary`.

### 3.6 Bewegung und Haptik

| Token | Wert | Einsatz |
| --- | --- | --- |
| `TW.Motion.morph` | `.spring(duration: 0.45, bounce: 0.15)` | Timer-Start (Kreis → Pille), Glas-Verschmelzen |
| `TW.Motion.standard` | `.spring(duration: 0.35, bounce: 0.1)` | Einblenden von Toast, Vorschlägen, Sortieren |
| `TW.Motion.quick` | `.easeOut(duration: 0.2)` | Abhaken, Zustandswechsel, Ersatz bei „Bewegung reduzieren“ |
| `TW.Motion.tray…(open:)` | eigene Federn für Breite, Höhe, Karten, Plus | Ablage am iPhone: erst zur Seite, dann nach oben, Karten nacheinander; zu ruhiger |
| `TW.Motion.pulse` | 2 s ease-in-out, Deckkraft 1 → 0,35 | Live-Punkt eines laufenden Timers (einzige Daueranimation) |
| Toast-Dauer | 4 s | Undo-Toast |

- Ziffern: im Fokus `contentTransition(.numericText)` mit `TW.Motion.quick`, bei „Bewegung reduzieren“ ohne.
- **Bewegung reduzieren** (`accessibilityReduceMotion`): Morph → Überblendung (`TW.Motion.quick`), kein seitliches Schieben (Kalender, Ablage, Plus), kein Pulsieren.
- **Haptik (iOS):** `.sensoryFeedback(.start, …)` beim Timer-Start, `.stop` bei Stopp, `.success` bei „Aufgabe erledigt“ und Pomodoro-Phase vorbei, `.selection` beim Sortieren/Segmentwechsel. Haptik bleibt auch bei „Bewegung reduzieren“.

### 3.7 Schatten

Inhaltskarten: im Hellmodus höchstens `y: 1, blur: 3, Schwarz 6 %`, im Dunkelmodus keine. Glas-Elemente bringen ihren Schatten über `.glassEffect` selbst mit; keine zusätzlichen Schatten auf Glas.

---

## 4. Icons (SF Symbols)

Gewicht `.medium`, Rendering `.hierarchical`, Größe folgt dem Text-Style (`.imageScale(.medium)`). Konstanten in `Icons.swift`.

| Zweck | Symbol |
| --- | --- |
| Heute (Tab) | `sun.max` |
| Woche planen (Tab) | `calendar` |
| Visionen (Tab) | `flag` |
| Logbuch (Tab) | `book.closed` |
| Fokus | `scope` |
| Wochenreflexion | `chart.bar` |
| Neu | `plus` |
| Start / Pause / Stopp | `play.fill` / `pause.fill` / `stop.fill` |
| Überspringen | `forward.end` |
| Erledigt | `checkmark` |
| Widerrufen | `arrow.uturn.backward` |
| Ziehen | `line.3.horizontal` |
| Auf morgen | `moon` |
| Vision ändern | `tag` |
| Filter / Mehr | `line.3.horizontal.decrease` / `ellipsis` |
| Notiz | `note.text` |
| Schließen | `xmark` |
| Senden | `arrow.up` |
| Seitenleiste | `sidebar.left` |
| Menüleisten-Timer | `circle.lefthalf.filled` (bzw. eigener Fortschritts-Kreis) |

---

## 5. Komponenten

Jede Komponente: Zweck · Aufbau · Maße · Zustände · Umsetzung · Barrierefreiheit. Referenz-Code in Anhang A.

### 5.1 QuestChip

- **Zweck:** zeigt die Vision-Zugehörigkeit.
- **Aufbau:** Kapsel · Punkt 8 pt in Vision-Farbe · Label (`.twChip`) in Vision-Farbe.
- **Maße:** Höhe 24; Innenabstand links 8, rechts 10; Abstand Punkt ↔ Text 6.
- **Fläche:** Vision-Farbe mit 16 % Deckkraft.
- **Regeln:** maximal ein Chip pro Karte; Mission-Name steht als Metadatum daneben, nicht als zweiter Chip.
- **A11y:** `accessibilityLabel("Vision: \(name)")`.

### 5.2 CheckCircle (Abhak-Kreis)

- 24 × 24 pt sichtbar, Trefferfläche 44 × 44. Kreis 2 pt in Vision-Farbe; erledigt: gefüllt mit Vision-Farbe, Häkchen `twBackground`, 14 pt, Strich 3.
- Animation: Füllung mit `TW.Motion.quick`, Haptik `.success`.
- Auch Missionen haben ihn (Vision-Karte, Vision-Detail, Wochenreflexion). Abhaken ändert weder Aufgaben noch Fortschritt; erledigte Missionen stehen durchgestrichen in `twTextSecondary` und fehlen in der Missionsauswahl.
- A11y: als Button, Label „Erledigt“ / „Nicht erledigt“, `accessibilityAddTraits(.isSelected)` wenn erledigt.

### 5.3 TaskCard (Aufgabenkarte)

- **Fläche:** `twSurface1`, Radius `card` (26), Innenabstand 14 vertikal / 16 horizontal. **Nie Glas.**
- **Aufbau (Raster):** CheckCircle | Titel (`.twTask`) + Zeile [QuestChip · Meta (`.twMeta`, z. B. „Prototyp“, „0:45“) · ggf. Live-Kapsel] | Ziehgriff (`line.3.horizontal`, 45 % Deckkraft, nur im Bearbeiten-/Sortier-Kontext und auf Mac beim Hover).
- **Zustände:**

| Zustand | Darstellung |
| --- | --- |
| Normal | wie oben |
| Aktiv (Timer läuft) | 2-pt-Kontur `twAccent` (innen), Live-Kapsel: Akzent 16 % getönt, pulsierender Punkt 7 pt, Zeit `.twTimerInline` `monospacedDigit` in `twAccent`, z. B. `0:42:17` |
| Erledigt | keine Fläche (transparent), Titel `twTextSecondary`, CheckCircle gefüllt; rutscht nach 0,6 s in den Bereich „Erledigt“ |
| Überzogen | Meta zeigt „+12 min“ in `twWarning` |
| Ziehen | Scale 1,02, Schatten wie Glas, Nachbarn weichen mit `TW.Motion.standard` aus, Haptik `.selection` |

- **Gesten (iPhone):** Tippen → Detail-Sheet; Wischen nach rechts (leading) → „Timer starten“ (getönt `twAccent`); nach links (trailing) → „Erledigt“ (`twSuccess`) und „Auf morgen“; langes Drücken → Kontextmenü (5.14); Ziehen am Griff → sortieren.
- **Mac:** Klick wählt aus, Doppelklick öffnet Inspektor, Leertaste startet/pausiert den Timer der Auswahl, Rechtsklick = Kontextmenü, Drag & Drop zum Sortieren und in die Seitenleiste (Vision ändern).
- **A11y:** ein Element mit kombiniertem Label „Onboarding-Flow skizzieren, Vision Tagwerk v1, Prototyp, Timer läuft, 42 Minuten“; Aktionen als `accessibilityAction(named:)` („Timer starten“, „Erledigt“, „Auf morgen“).

### 5.4 DeliverableProgress

- **Balken (Listen):** Höhe 8, Kapsel, Spur `twSurface2`, Füllung Vision-Farbe. Daneben Prozent `.twMeta`.
- **Ring (Übersichten, Inspektor, Vision-Karte):** Größen 44 / 48 / 76 pt; Strichstärke 6 % des Durchmessers (mind. 3 pt), runde Enden, Start oben (−90°), Spur `twSurface2`.
- **Fertig (100 %):** Ring voll, Label „Fertig“ in `twSuccess`.
- **Umsetzung:** `ProgressView(value:)` mit eigenem `ProgressViewStyle` für Balken; Ring via `Circle().trim(from: 0, to: p).stroke(style: StrokeStyle(lineWidth:, lineCap: .round))`.
- **A11y:** `accessibilityValue("62 Prozent")`.

### 5.5 QuestCard

- `twSurface1`, Radius 26, Innenabstand 16, Abstände 12.
- Kopf: Symbol-Kachel 40 × 40 (Radius 12, Vision-Farbe 18 % getönt, Symbol in Vision-Farbe) · Name (`.twTask` Semibold) + Meta („3 Missionen · bis 31. Januar“) · Gesamt-Ring 44.
- Darunter je Mission: CheckCircle · Name (15 pt) · Prozent · Balken. Missionen mit 0 % in `twTextSecondary`.
- Fuß: „12 h 40 erfasst diese Woche“ (`.twMeta`).

### 5.6 TimerPill (laufender Timer)

- **Ort:** iPhone `.tabViewBottomAccessory { TimerPill() }`; Mac `ToolbarItem(placement: .principal)`.
- **Aufbau:** Kapsel aus regulärem Glas, Höhe 48 (iPhone) / 36 (Mac). Live-Punkt 8 pt (`twAccent`, pulsiert) · Aufgabentitel (15 pt Semibold, einzeilig, abgeschnitten) · Zeit (`.twTimerInline`, `twAccent`) · runder Pause-Button 34 / 28 pt (Text-Primär 10 % getönt).
- **Zustände:** Läuft (wie oben) · Pausiert (Punkt und Zeit `twWarning`, kein Puls, Button zeigt `play.fill`) · Pomodoro-Pause (Label „Pause“, Zeit zählt herunter, Punkt `twSuccess`).
- **Neben der Ablage (iPhone):** Ist die Ablage zugeklappt, steht sie links in derselben Zeile (gleiche Höhe 48) und die Pille rückt an den rechten Rand. Offene Ablage: Pille wieder mittig darunter.
- **Tippen** auf die Pille → Fokus-Screen (iPhone: Sheet, iPad und Mac: füllt das ganze App-Fenster).
- **Morph beim Start:** Der getönte Start-Kreis (Swipe-Aktion, Fokus oder Detail) und die Pille teilen sich eine `glassEffectID` in einem `GlassEffectContainer`; Wechsel mit `withAnimation(TW.Motion.morph)`. Ablauf: (1) getönter Kreis → (2) Kapsel dehnt sich (getönt) → (3) neutrale Glas-Pille mit Zeit → (4) pausiert.
- **Minimierte Tab-Leiste:** mit `.tabBarMinimizeBehavior(.onScrollDown)` rückt die Pille beim Scrollen in die Zeile der verkleinerten Leiste (System-Verhalten).
- **A11y:** Label „Timer läuft: Onboarding-Flow skizzieren, 42 Minuten 17 Sekunden“; Pause-Button separat fokussierbar; `updatesFrequently`.

### 5.7 TabBar (iPhone)

- Standard-`TabView` mit vier `Tab`s: **Heute** (`sun.max`), **Woche** (`calendar`), **Visionen** (`flag`), **Logbuch** (`book.closed`). Wochenreflexion ist über Logbuch und am Sonntag über eine Karte in „Heute“ erreichbar.
- **Neu (+):** separater Glas-Kreis rechts. Umsetzung: `Tab(role: .search)`-Platzierung mit eigenem Inhalt (öffnet Schnelleingabe statt Suche) oder schwebender `.buttonStyle(.glass)`-Button; bevorzugt die Systemvariante.
- Tint `twAccent`. Accessory: TimerPill (nur wenn ein Timer läuft oder pausiert ist).
- `.tabBarMinimizeBehavior(.onScrollDown)`.
- **Fokus ist kein Tab.**

### 5.8 NavToolbar (iPhone, oben)

- Großtitel ist Inhalt (`.navigationTitle` mit `.large` Display Mode), darüber die Toolbar-Items als Glas (System).
- Heute: leading `calendar` (Datum wechseln), trailing Gruppe `line.3.horizontal.decrease` (Filter/Sortierung) + `ellipsis` (Menü) in **einer** Kapsel (`ToolbarItemGroup`); getrennte Gruppen mit `ToolbarSpacer(.fixed)`.
- Unter dem Titel: Datum (`.twMeta`, „Mittwoch, 2. Dezember“) und Tagessumme („3:10 geplant · 1:05 erfasst“).

### 5.9 MacSidebar und Toolbar (macOS)

- `NavigationSplitView` mit schwebender Glas-Seitenleiste (System, Breite 220).
- **Seitenleiste:** Heute (mit Anzahl offener Aufgaben), Woche planen, Fokus, Logbuch, Wochenreflexion; Abschnitt **Visionen** mit Farbpunkt 10 pt, Name, Fortschritt in % (`.twCaption`, `monospacedDigit`). Auswahl: System-Highlight.
- **Toolbar:** Seitenleisten-Umschalter · Segment „Liste | Zeitplan“ (in Heute) · flexibler Raum · TimerPill (Breite ca. 290) · Gruppe `scope` (Fokus) + `plus` (Neu).
- **Inspektor** (rechts, `.inspector`): Details der gewählten Aufgabe bzw. „Missionen im Fokus“.
- **Tastatur:** ⌘N Neu (öffnet Schnelleingabe), ⌘F Suche, Leertaste Start/Pause, ⌘⇧F Fokusfenster, ⌘1–⌘5 Bereiche, ⌘⌫ Löschen, ⌘Z Widerrufen.

### 5.10 Glas-Buttons

| Variante | Größe | Umsetzung |
| --- | --- | --- |
| Schwebend neutral | Kreis 62 (iPhone) | `Button { } label: { Image(systemName:) }.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.extraLarge)` |
| Primär getönt | Kreis 62 / Fokus 84 | `.buttonStyle(.glassProminent).tint(.twAccent)` |
| Fokus-Neben-Buttons | Kreis 60 | `.buttonStyle(.glass)`; auf Umgebungslicht `.glassEffect(.clear)` |
| Toolbar-Cluster | Kapsel 44–52, Items 36–44 | Items in einem `GlassEffectContainer`, ausgewähltes Item mit Akzent-Symbol auf 9 % Text-Primär |
| Verschmelzen | – | Stopp + Pause im Fokus nähern sich bei Pause und verschmelzen (`glassEffectUnion`) |

### 5.11 GlassControls (System-Steuerelemente)

Unverändert aus SwiftUI, nur `tint`:
- `Picker(.segmented)` – Woche planen: „Liste | Raster | Kalender“; Mac-Toolbar „Liste | Zeitplan“.
- `Slider` – Pomodoro-Länge (15–60 min, Schritt 5), Pausenlänge.
- `Toggle` – „Pausen automatisch starten“, „Live Activity zeigen“ (Tint `twSuccess` = System).
In iOS 26 wird der Knopf beim Ziehen automatisch zur Glas-Linse.

### 5.12 FocusTimerView

- **Hintergrund (Horizont, Daniel, 25.12.):** `FocusHorizonBackground`: goldener Schein um die Sonne, weiche Horizontlinie über die ganze Breite, darunter ein Boden in `twSunriseBlue` (16 % / Dunkel 20 %), der nach unten ausläuft. Beim Tippen in den Notizen, bei sehr großer Schrift und ohne Aufgabe `AmbientBackground` (Gold und Blau). Kein Blau-Lila-Verlauf. Bei „Transparenz reduzieren“ nur Grundfläche und Linie.
- **Ruhe zuerst (Daniel, 24.12.):** Jede Angabe steht nur einmal, nichts steht in Versalien. Keine Statuszeile, keine Fußzeile, kein Titel „Fokus“ in der Kopfzeile. Ob der Timer läuft, zeigen der Knopf und die Ziffern (`twTextPrimary`, pausiert mit 55 % Deckkraft). Die Ziffern rollen bei jedem Sekundenwechsel kurz weiter (`contentTransition(.numericText)`, `TW.Motion.quick`; Wunsch von Daniel, 24.12.), sonst bewegt sich nichts. Notizen liegen in beiden Designs auf einer hellen Karte (`twSurface1` 82 %, feiner Rand).
- **Aufbau (vertikal, zentriert, Abstände 20):** Aufgabentitel 22/28 Semibold · Vision als Farbpunkt mit Name („Tagwerk v1 · Prototyp“, `.twFocusMeta`, ohne Kapsel) · Bogen (`FocusHorizonArc`): immer ein echter Halbkreis, nie oval, bis 600 pt breit (quer 652), Strich 5 pt mit leicht weichen Kanten, Spur `twTextPrimary` 14 %; die Sonne wandert als Fortschritt von links nach rechts · darin Ziffern `.twTimerHero` und darunter nur bei Ziel „0:45 geplant“ bzw. im Pomodoro „Fokus“ oder „Pause“ (`.twFocusMeta`) · Pomodoro-Punkte (4 × 10 pt: erledigt gefüllt in Vision-Farbe, aktuell `twAccent` 35 % mit Rand, offen nur Rand `twTextSecondary`) · Steuerung: runde Knöpfe 56 pt, im Obsidian-Design Pause/Start 72 pt ohne Schein · Notizen.
- **Dauer des Bogens:** Pomodoro-Phase, sonst geplante Dauer, sonst eine Stunde (danach beginnt er für die nächste Stunde neu).
- **Notizen:** hoch offen, wenn etwas darin steht, sonst eingeklappt am unteren Rand; am Mac und quer immer offen in einer eigenen Spalte (Timer 66 %, Notizen mindestens 340 pt).
- **Kopfzeile:** nur `xmark` (Schließen) links, Glas-Kreis 44. Mac: Zurück in der Fensterleiste.
- **Notizen tippen (iPhone, iPad hoch):** Solange der Cursor in den Notizen steht, macht der Block aus Titel, Bogen und Knöpfen den Notizen Platz. Titel und Zeit stehen dann einzeilig neben dem `xmark` (`.twFocusLabel`). Tastatur zu → alles wieder da.
- **Mac:** eigenes Fenster bzw. Vollbild; rechts ein Glas-Panel (Radius 24, Breite 290) mit „Sitzung“ (Notiz) und „Als Nächstes“ (eine TaskCard).
- **Verhalten:** Ziffern zählen herunter (Pomodoro) bzw. hoch (freier Timer). Phase vorbei → Haptik `.success`, Ziffern wechseln auf Pause-Countdown, Bogen und Sonne färben sich `twSuccess`.
- **Bildschirm bleibt an** (`isIdleTimerDisabled`) solange der Fokus-Screen offen ist.
- **A11y:** Ziffern als ein Element „14 Minuten 32 Sekunden verbleibend“, Aktualisierung höchstens minütlich für VoiceOver.

### 5.13 UndoToast

- Glas-Kapsel, Höhe 50, unten über der Tab-Leiste/Pille, Innenabstand links 16. Inhalt: `checkmark` (`twSuccess`) · Text 15 pt („„Lauf, 5 km“ erledigt“) · Aktion „Widerrufen“ als getönte Kapsel (Akzent 14 %, Text `twAccent` Semibold).
- Erscheint nach Erledigen, Löschen, Verschieben; 4 s; Wischen nach unten schließt; neue Aktion ersetzt den Toast.
- A11y: `AccessibilityNotification.Announcement` mit Text; Aktion als `accessibilityAction`.

### 5.14 ContextMenu

`.contextMenu` auf TaskCard (System-Glas): Timer starten (`play.fill`) · Auf morgen (`moon`) · Vision ändern (`tag`, Untermenü mit Visionen und Farbpunkten) · In Woche planen (`calendar`) · Trenner · Löschen (`trash`, `role: .destructive`).

### 5.15 QuickInputBar (Schnelleingabe mit #)

- **Ort:** iPhone über der Tastatur (Glas-Kapsel, Höhe ≥ 52), geöffnet durch +; Mac unten im Inhaltsbereich (⌘N).
- **Aufbau:** Textfeld 17 pt · Senden-Button rund 40, getöntes Glas, `arrow.up`.
- **Kürzel (Tokenizer, live markiert):**
  - `#Name` → Vision oder Mission (Vorschlagsliste erscheint ab `#`; Token wird in Vision-Farbe auf 16 % Tönung markiert, Radius 6).
  - `~45m` / `~1h30` → geschätzte Dauer.
  - `!` → oben in Heute einsortieren.
  - `@morgen`, `@fr` → Datum.
- **Vorschläge:** Glas-Fläche über dem Feld (Radius 24, Innenabstand 6), Zeilen 44 hoch: Farbpunkt 12 · Name · Typ rechts („Vision“, „Mission“). Pfeiltasten/Tab wählen (Mac), Tippen übernimmt.
- **Fehlerfall:** unbekannte `#Vision` → Vorschlag „Neue Vision „…“ anlegen“.

### 5.16 Sheet „Neue Aufgabe / Aufgabe bearbeiten“

- `.sheet` mit `.presentationDetents([.medium, .large])`; in halber Höhe System-Glas, bei `.large` solide.
- Kopf: Schließen (Glas-Kreis `xmark`) · Titel `.twTitle` 17 pt · Sichern (getönter Glas-Kreis `checkmark`).
- Felder als getönte Mulden (Text-Primär 7 %, Radius 18, Höhe ≥ 48, Label links 92 pt `twTextSecondary`): Titel · Vision (Chip, Picker) · Mission · Dauer · Datum · Notiz (mehrzeilig, solide).

### 5.17 SectionHeader und EmptyState

- **SectionHeader:** `.twSection`, `twTextPrimary`, oben 12–24 Abstand, unten 8; optional rechts Summe („1 h 15“, `.twMeta`).
- **EmptyState:** zentriert, Symbol 44 pt `twTextSecondary` hierarchisch, Titel `.twSection`, eine Zeile `.twMeta`, eine Aktion (`.buttonStyle(.glass)`). Texte siehe Abschnitt 9.

### 5.18 Live Activity und Dynamic Island (iOS)

- **Compact leading:** Live-Punkt in `#0A84FF` + Aufgabentitel (13 pt Semibold Weiß, bis zu zwei Zeilen, verkleinert sich bis 70 %; mit einem Wort über 16 Zeichen nur eine Zeile, gekürzt statt mitten im Wort umbrochen). **Compact trailing:** Zeit `Text(timerInterval:countsDown:)`, 15 pt Semibold, `#0A84FF`, 46 pt breit (ab einer Stunde verkleinert sie sich).
- **Minimal** (eine zweite App nutzt die Island mit): laufende Zeit statt Fortschritts-Kreis, 13 pt Semibold, `#0A84FF`, mittig, 36 pt breit (mehr schneidet iOS ab; ab einer Stunde verkleinert sie sich).
- **Weg zur Sonne (Daniel, 25.12.):** Der Fortschrittsbalken ist der Horizont, reicht vom linken bis zum rechten Rand (in der Island bis 13 pt davor, mehr schneidet iOS ab) und läuft in Gold auf die halbe Sonne rechts zu. Ohne geplante Dauer und ohne Pomodoro geht er eine Stunde und beginnt danach links neu; ohne laufende App schafft iOS das nur einmal, danach bleibt er voll, bis die App aktualisiert. Sonne und Schein nur aus Verläufen; die Sonne steht still, weil iOS dort nur Timer-Text und Fortschrittsbalken selbst weiterlaufen lässt.
- **Knöpfe:** immer mittig, Reihenfolge Stopp · Pause/Start · Abschließen (App Intent), Sperrbildschirm 48/54/48 pt, Island 44/48/44 pt, Abstand 20. Kein Glas (Daniel, 25.12.): Pause/Start blau (`#3F6BD6`), die anderen `#23304F`, Symbole weiß. Pausiert: Ziffern mit 70 % Deckkraft, kein Statuswort.
- **Expanded:** leading Vision, darunter „Fokus 2 von 4“ (13 pt); trailing Zeit 34 pt **Semibold**; bottom über die volle Breite: Aufgabentitel (16 pt Semibold, eine Zeile, verkleinert sich bis 70 %), Horizont mit Sonne, Knöpfe. Seitlich 6 pt Einzug, sonst schneidet die Rundung den Farbpunkt ab.
- **Sperrbildschirm:** 160 pt hoch (Höchstmaß von iOS), immer dunkel, auch im hellen Modus (Daniel, 25.12.), Grund `#070C1A`, Boden ab 88 pt in Blau auslaufend. Links Vision + „Fokus 2 von 4“ und Titel (17 pt Semibold, bis zwei Zeilen), rechts Zeit 40 pt Semibold. Vision-Farbe in der Dunkel-Variante.
- Die Island ist immer schwarz; dort immer die **Dunkel**-Werte verwenden.

### 5.19 MenuBarTimer (macOS)

- `MenuBarExtra` mit `.menuBarExtraStyle(.window)`. Label: Fortschritts-Kreis 14 pt + Restzeit (13 pt Semibold, `monospacedDigit`); ohne Timer nur das Symbol.
- Popover (Glas, Breite 300, Radius 22, Innenabstand 16): QuestChip + „Fokus 2/4“ · Aufgabentitel · Zeit 46 pt Semibold · Stopp (Glas 38) und Pause (getönt 38) · „Heute 1:05 erfasst · nächste: Angebot überarbeiten“.

---

## 6. Screens

Layout-Grundregeln: iPhone Seitenrand 16, Mac Inhaltsrand 24–28, Abschnitte 24 auseinander, Karten 12 (Liste 10) auseinander. Listen laufen unter Tab-Leiste und Toolbar durch.

### 6.1 Heute

**Zweck:** gemischte, sortierbare Aufgabenliste des Tages mit laufendem Timer.

**iPhone**
1. Toolbar-Glas oben (5.8), Großtitel „Heute“, Datum, Tagessumme.
2. Abschnitte (Standard): **Vormittag**, **Nachmittag**, **Abend** (frei umbenennbar, optional ausgeblendet) – oder ohne Abschnitte, wenn der Nutzer manuell sortiert.
3. TaskCards; die aktive Karte bleibt an ihrer Position (kein Springen nach oben).
4. Abschnitt **Erledigt** eingeklappt am Ende („3 erledigt · 1:05“).
5. Sonntag: Karte „Woche reflektieren“ über der Liste (solide, Akzent-Symbol).
6. Unten: TimerPill (Accessory) und Tab-Leiste mit Plus.

**Mac:** Seitenleiste · Liste (max. Breite 720) · rechts Spalte 230 „Missionen im Fokus“ (Mission-Karten mit Ring 46) bzw. Inspektor bei Auswahl · Schnelleingabe als Glas-Kapsel unten im Inhalt · Segment „Liste | Zeitplan“ (Zeitplan = Tagesleiste mit Blöcken in Vision-Farbe).

**Leerer Zustand:** Symbol `sun.max`, „Noch nichts für heute“, „Plane aus der Woche oder lege mit + etwas an.“, Aktion „Aus Woche übernehmen“.

### 6.2 Woche planen

**Zweck:** Aufgaben auf Wochentage verteilen und Zeit pro Vision ausbalancieren.

- Segment „Liste | Raster | Kalender“ (System-Picker).
- **Liste:** Tage Mo–So als Abschnitte (`.twSection`, rechts geplante Summe), darunter TaskCards; Drag & Drop zwischen Tagen; Abschnitt **Ungeplant** oben.
- **Raster (Mac Standard, iPhone quer):** 7 Spalten, Karten kompakt (nur Titel + Farbpunkt), Spaltenkopf mit Tagessumme; Überbuchung (> Tageskapazität, Standard 6 h) → Summe in `twWarning`.
- **Kopf:** Wochen-Wähler (KW 49, Pfeile als Glas-Cluster) und Balken „Zeit pro Vision“ (gestapelter Balken in Vision-Farben, Höhe 8, darunter Legende mit Chips).
- Leer: `calendar`, „Diese Woche ist noch leer“, Aktion „Aufgaben aus Visionen holen“.

### 6.3 Fokus

Siehe 5.12. iPhone als `fullScreenCover` (Wischen nach unten minimiert in die Pille), Mac als eigenes Fenster (`WindowGroup(id: "focus")`) oder Vollbild. Einstellungen (Pomodoro-Länge, Pausen, Anzahl Runden) über `ellipsis` → Sheet mit GlassControls.

### 6.4 Visionen

- **Liste:** QuestCards (5.5) untereinander; Filter-Segment „Aktiv | Pausiert | Abgeschlossen“. Plus legt eine neue Vision an (Sheet: Name, Farbe aus 10 Kreisen à 36 pt mit Auswahlring, Zieldatum, Beschreibung).
- **Detail:** Kopf mit Symbol-Kachel 56, Name `.twLargeTitle`, Ring 76, Meta (Zieldatum, erfasste Zeit gesamt/Woche). Darunter **Missionen** als Karten (Name, Balken, „5 von 8 · 6 h 20 erfasst“, Fälligkeit); Tippen öffnet Mission mit ihren Aufgaben (offen/erledigt) und Zeit-Verlauf (kleines Balkendiagramm pro Woche, Swift Charts, Vision-Farbe).
- **Mac:** Visionen stehen auch in der Seitenleiste; Auswahl zeigt das Detail im Inhaltsbereich.

### 6.5 Logbuch

**Zweck:** chronologische Liste aller Zeiteinträge.

- Gruppiert nach Tag (`.twSection` „Mittwoch, 2. Dezember“ + Tagessumme rechts).
- Zeile (solide, `twSurface1`, Radius 16, Höhe ≥ 52): Farbbalken 4 × 28 in Vision-Farbe · Uhrzeit „09:12–09:54“ (`.twMeta`, `monospacedDigit`) · Aufgabentitel · Dauer rechts („42 min“). Pomodoro-Sitzungen mit kleinem `scope`-Symbol.
- Wischen: Bearbeiten (Zeiten ändern im Sheet) / Löschen. Plus: Eintrag nachtragen.
- **Zeiteintrag-Fenster** (`ManualEntrySheet`, auch im Kalender; kein System-Formular): Kopfzeile mit „Aufgabe | Vision“ (unterstrichen) und Schließen; Titel in `.twLargeTitle` mit Vision-Farbbalken, Tippen klappt die Auswahl darunter auf; Kapseln für Vision und Tag; Zeitkarte mit Beginn und Ende groß nebeneinander (SF Pro Semibold 40 pt), Tippen öffnet Rad (iPhone/iPad) bzw. Eingabefeld (Mac), darunter „Erfasst“ oder „Geplant“ mit Dauer; unten „Entfernen“ und „Sichern“.
- Kopf: Segment „Tag | Woche | Monat“ und Summe des Zeitraums; Filter nach Vision (Chips, horizontal scrollend).
- Leer: `book.closed`, „Noch keine Zeit erfasst“, „Starte einen Timer an einer Aufgabe.“

### 6.6 Wochenreflexion

**Zweck:** kurzer Rückblick am Wochenende, ohne Bewertung.

1. Kopf: „KW 49“ `.twLargeTitle`, Zeitraum.
2. Kennzahlen-Reihe (drei solide Kacheln): Erfasste Zeit · Erledigte Aufgaben · Fokus-Sitzungen. Zahl 28 pt Rounded Semibold, Label `.twMeta`, Veränderung zur Vorwoche neutral in `twTextSecondary` („+1 h 20 zur Vorwoche“).
3. **Zeit pro Vision:** horizontale Balken (Swift Charts) in Vision-Farben, sortiert absteigend, Werte rechts.
4. **Missionen:** Fortschritt dieser Woche (Ring + „+18 %“).
5. **Drei Fragen** (Textfelder, solide Mulden): „Was hat gut funktioniert?“, „Was hat dich aufgehalten?“, „Worauf konzentrierst du dich nächste Woche?“
6. Aktion (getönt): „Nächste Woche planen“ → Woche planen.

### 6.7 Einstellungen

System-`Form` (gruppiert): Fokus (Pomodoro-Länge, kurze/lange Pause, Runden, Pausen automatisch), Tag (Abschnitte, Tageskapazität), Benachrichtigungen, Live Activity, Erscheinungsbild (System/Hell/Dunkel), Daten (Export CSV des Logbuchs). Keine eigenen Glas-Elemente.

---

## 7. Interaktionen und Zustände (Übersicht)

| Aktion | iPhone | Mac | Feedback |
| --- | --- | --- | --- |
| Timer starten | Wisch rechts auf Karte, Kontextmenü, Play im Detail | Leertaste, Kontextmenü, Toolbar | Morph zur Pille, Haptik `.start`, Live Activity startet |
| Timer pausieren | Pause in Pille/Fokus/Island | Leertaste, Pille, Menüleiste | Pille `twWarning`, Haptik |
| Timer stoppen | Stopp im Fokus, langes Drücken auf Pille | Stopp im Fokus/Menüleiste | Zeiteintrag gespeichert, Toast „42 min erfasst“ mit Widerrufen |
| Nur ein Timer gleichzeitig | Start eines zweiten Timers stoppt den ersten (Toast mit Widerrufen) | gleich | |
| Erledigt | Kreis tippen, Wisch links | Kreis klicken, ⌘↩ | Haptik `.success`, Undo-Toast |
| Sortieren | Langes Drücken + Ziehen | Drag & Drop | Haptik `.selection` |
| Neu | +, Pull-down in Heute | ⌘N | Schnelleingabe mit Fokus im Feld |

**Zustände, die jede Liste können muss:** Laden (System-`ProgressView`, keine Skeletons nötig), Leer (5.17), Fehler (Inline-Hinweis `twDanger` + „Erneut versuchen“), Offline-unkritisch (lokale Daten, Sync im Hintergrund).

---

## 8. Barrierefreiheit (Pflicht)

- **Dynamic Type** bis `.accessibility5`: keine festen Höhen für Textcontainer; Karten wachsen; Metazeile bricht um; Tab-Labels übernimmt das System.
- **VoiceOver:** Karten als ein Element mit Aktionen (5.3); Timer mit `updatesFrequently`; Fortschritt mit `accessibilityValue`; Farbe nie einzige Information (Vision-Name immer lesbar).
- **Transparenz reduzieren / Kontrast erhöhen / Bewegung reduzieren:** siehe 3.5 und 3.6.
- **Farbunterscheidung:** Vision-Farben unterscheiden sich in Helligkeit und Ton; zusätzlich steht der Name im Chip.
- **Tastatur (Mac) und Full Keyboard Access (iOS):** alle Aktionen erreichbar, sichtbarer Fokusring `twAccent`.
- **Mindestkontrast:** Text 4,5:1, große Ziffern und Symbole 3:1 (in allen Modi geprüft).

---

## 9. Sprache und Formate

- **Sprache:** Deutsch, ruhig, kurz. Aufgaben im Infinitiv („Angebot überarbeiten“), Visionen und Missionen als Substantiv („Fit im Winter“, „Klickbarer Prototyp“). Keine Ausrufezeichen, kein Gamification-Vokabular.
- **Zeit:** laufend `0:42:17` (ab 1 h) bzw. `14:32` (Pomodoro); Dauer überall als Stunden:Minuten `0:45`, `1:05`, `16:00`, ohne „min“ oder „h“; Summen `3:10 geplant · 1:05 erfasst`; Uhrzeit `09:12`.
- **Datum:** „Mittwoch, 2. Dezember“ (ohne Jahr im laufenden Jahr), kurz „Mi. 2. Dez.“ (`TWFormat.shortDay`), Fristen „bis 31. Jan.“, Zeiträume „09:12–09:54“ ohne Leerzeichen; Wochen „KW 49“.
- **Prozent:** `62 %` (mit schmalem Leerzeichen `\u{202F}`).
- Formatierung immer über `Duration.formatted(...)`, `Date.FormatStyle` mit `Locale(identifier: "de_DE")`-fähigem Format bzw. der Nutzer-Locale; Helfer in Anhang A.

**Leere Zustände und Meldungen**

| Ort | Titel | Text | Aktion |
| --- | --- | --- | --- |
| Heute | Noch nichts für heute | Plane aus der Woche oder lege mit + etwas an. | Aus Woche übernehmen |
| Woche | Diese Woche ist noch leer | Hol dir Aufgaben aus deinen Visionen. | Aufgaben holen |
| Visionen | Noch keine Vision | Eine Vision ist ein großes Ziel mit eigener Farbe. | Vision anlegen |
| Logbuch | Noch keine Zeit erfasst | Starte einen Timer an einer Aufgabe. | – |
| Toast | „Lauf, 5 km“ erledigt | – | Widerrufen |
| Toast | 42 min erfasst | – | Widerrufen |

---

## 10. Umsetzungsreihenfolge und Abnahme

1. **Tokens** (3.1–3.7) inkl. Previews einer Farbtafel und Typo-Skala in Hell/Dunkel.
2. **Basis-Komponenten:** QuestChip, CheckCircle, DeliverableProgress, TaskCard, SectionHeader, EmptyState.
3. **Glas-Komponenten:** `.twGlass()`, TimerPill inkl. Morph, UndoToast, QuickInputBar.
4. **Navigation:** iPhone TabView + Accessory; Mac NavigationSplitView + Toolbar + Inspektor.
5. **Screens:** Heute → Fokus → Visionen → Woche planen → Logbuch → Wochenreflexion → Einstellungen.
6. **System:** Live Activity / Dynamic Island, MenuBarExtra, Tastaturkürzel.

**Abnahme-Checkliste je Screen**

- [ ] Keine Rohwerte (Hex, Punkte, Sekunden) außerhalb von `DesignSystem/`.
- [ ] Glas nur auf der Steuerebene; kein Glas auf Glas.
- [ ] Hell, Dunkel, `.accessibility3`, Transparenz reduzieren, Bewegung reduzieren, Kontrast erhöhen geprüft (Previews).
- [ ] Laufender Timer überall sichtbar und synchron (Pille, Fokus, Island, Menüleiste).
- [ ] VoiceOver-Labels und -Aktionen vorhanden.
- [ ] iPhone und Mac nutzen dieselben Komponenten; nur Layout/Navigation unterscheiden sich.

---

## Anhang A – Referenz-Code (SwiftUI, iOS 26 / macOS 26)

Ausgangspunkt für `DesignSystem/`. Werte entsprechen exakt Abschnitt 3. Bei SDK-Abweichungen Signaturen anpassen, Verhalten beibehalten.

### A.1 `Color+Tagwerk.swift`

```swift
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red:   Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8)  & 0xFF) / 255,
                  blue:  Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// Dynamische Farbe für Hell/Dunkel auf iOS und macOS.
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { trait in
            UIColor(Color(hex: trait.userInterfaceStyle == .dark ? dark : light))
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
        #endif
    }

    // Semantische Farben (3.1)
    static let twBackground    = Color(light: 0xF2F2F7, dark: 0x000000)
    static let twSurface1      = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let twSurface2      = Color(light: 0xE5E5EA, dark: 0x2C2C2E)
    static let twTextPrimary   = Color(light: 0x000000, dark: 0xFFFFFF)
    static let twTextSecondary = Color(light: 0x636366, dark: 0xAEAEB2)
    static let twAccent        = Color(light: 0x005BBF, dark: 0x409CFF)
    static let twOnAccent      = Color(light: 0xFFFFFF, dark: 0x000000)
    static let twSuccess       = Color(light: 0x1F7A37, dark: 0x30D158)
    static let twWarning       = Color(light: 0x985600, dark: 0xFFD60A)
    static let twDanger        = Color(light: 0xC90014, dark: 0xFF6961)
    static let twHairline      = Color(light: 0xD1D1D6, dark: 0x38383A)
}

/// Die zehn Quest-Farben (3.1). Persistiert als rawValue.
enum QuestColor: String, CaseIterable, Codable, Identifiable {
    case red, orange, mint, green, yellow, cyan, indigo, violet, pink, brown
    var id: String { rawValue }

    private var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .red:    (0xC4261E, 0xFF7A72)
        case .orange: (0xA65300, 0xFFA54F)
        case .mint:   (0x0A7268, 0x5AE0CF)
        case .green:  (0x1C7A3B, 0x4CD97B)
        case .yellow: (0x7F6400, 0xFFD54A)
        case .cyan:   (0x086A85, 0x5FD3F5)
        case .indigo: (0x4B47C9, 0x8E8BFF)
        case .violet: (0x7A35B8, 0xC78BFF)
        case .pink:   (0xB0215F, 0xFF7AB8)
        case .brown:  (0x7A5636, 0xC9A27E)
        }
    }
    /// Dynamisch für Hell/Dunkel.
    var color: Color { Color(light: hex.light, dark: hex.dark) }
    /// Immer die Dunkel-Variante (Dynamic Island, Live Activity auf Schwarz).
    var onBlack: Color { Color(hex: hex.dark) }

    var displayName: String {
        switch self {
        case .red:    "Rot"
        case .orange: "Orange"
        case .mint:   "Mint"
        case .green:  "Grün"
        case .yellow: "Gelb"
        case .cyan:   "Cyan"
        case .indigo: "Indigo"
        case .violet: "Violett"
        case .pink:   "Pink"
        case .brown:  "Braun"
        }
    }
}
```

### A.2 `Font+Tagwerk.swift`

```swift
import SwiftUI

extension Font {
    static let twLargeTitle  = Font.system(.largeTitle,  design: .rounded, weight: .bold)
    static let twTitle       = Font.system(.title2,      design: .rounded, weight: .bold)
    static let twSection     = Font.system(.title3,      design: .rounded, weight: .bold)
    static let twTask        = Font.system(.body,                          weight: .medium)
    static let twBody        = Font.system(.body)
    static let twMeta        = Font.system(.footnote,    design: .rounded, weight: .medium)
    static let twCaption     = Font.system(.caption,     design: .rounded, weight: .medium)
    static let twChip        = Font.system(.caption,     design: .rounded, weight: .semibold)
    static let twTimerInline = Font.system(.subheadline, weight: .semibold).monospacedDigit()
}

/// Fokus-Ziffern wie die Uhrzeit in der iPhone-Statusleiste (SF Pro Semibold), skaliert mit Dynamic Type bis 1,35×.
struct TimerHeroFont: ViewModifier {
    enum Platform { case phone, mac }
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat
    private let base: CGFloat
    private let tracking: CGFloat

    init(_ platform: Platform = .phone) {
        base = platform == .phone ? 64 : 84
        tracking = platform == .phone ? -2 : -3
        _size = ScaledMetric(wrappedValue: base, relativeTo: .largeTitle)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: min(size, base * 1.35), weight: .semibold))
            .monospacedDigit()
            .tracking(tracking)
    }
}

extension View {
    func twTimerHero(_ platform: TimerHeroFont.Platform = .phone) -> some View {
        modifier(TimerHeroFont(platform))
    }
}
```

### A.3 `Metrics.swift` und `Motion.swift`

```swift
import SwiftUI

enum TW {
    enum Space {
        static let xxs: CGFloat = 4
        static let xs:  CGFloat = 8
        static let s:   CGFloat = 12
        static let m:   CGFloat = 16
        static let l:   CGFloat = 24
        static let xl:  CGFloat = 32
        static let xxl: CGFloat = 48
    }
    enum Radius {
        static let xs:    CGFloat = 6
        static let s:     CGFloat = 10
        static let m:     CGFloat = 16
        static let field: CGFloat = 18
        static let panel: CGFloat = 24
        static let card:  CGFloat = 26
        static let sheet: CGFloat = 38
    }
    enum Size {
        static let tapTarget:    CGFloat = 44
        static let chipSmall:    CGFloat = 24
        static let chipLarge:    CGFloat = 30
        static let check:        CGFloat = 24
        static let pillPhone:    CGFloat = 48
        static let pillMac:      CGFloat = 36
        static let floatingButton: CGFloat = 62
        static let focusSecondary: CGFloat = 60
        static let focusPrimary:   CGFloat = 84
        static let focusRingPhone: CGFloat = 290
        static let focusRingMac:   CGFloat = 340
        static let ringStrokeRatio: CGFloat = 0.06
        static let progressBar:  CGFloat = 8
        static let questTint:    Double  = 0.16
        static let questTintReduced: Double = 0.24
    }
    enum Motion {
        static let morph    = Animation.spring(duration: 0.45, bounce: 0.15)
        static let standard = Animation.spring(duration: 0.35, bounce: 0.1)
        static let quick    = Animation.easeOut(duration: 0.2)
        static let pulse    = Animation.easeInOut(duration: 1).repeatForever(autoreverses: true) // 2 s Zyklus
        static let toastDuration: Duration = .seconds(4)

        /// Ersetzt Bewegung durch Überblendung, wenn „Bewegung reduzieren“ aktiv ist.
        static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation {
            reduceMotion ? quick : animation
        }
    }
}

extension RoundedRectangle {
    static func tw(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}
```

### A.4 `Glass.swift`

```swift
import SwiftUI

/// Liquid Glass mit Fallback für „Transparenz reduzieren“ (3.5).
struct TWGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    var tint: Color? = nil
    var interactive = false
    var clear = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(tint ?? .twSurface2, in: shape)
                .overlay(shape.stroke(Color.twHairline, lineWidth: 1))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }

    private var glass: Glass {
        var g: Glass = clear ? .clear : .regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}

extension View {
    /// Kapsel-Glas (Standard für Steuer-Elemente).
    func twGlass(tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        modifier(TWGlass(shape: Capsule(), tint: tint, interactive: interactive, clear: clear))
    }
    /// Glas in beliebiger Form (Panels, Sheets, Menüs).
    func twGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false, clear: Bool = false) -> some View {
        modifier(TWGlass(shape: shape, tint: tint, interactive: interactive, clear: clear))
    }
}
```

### A.5 Basis-Komponenten

```swift
import SwiftUI

// MARK: QuestChip (5.1)
struct QuestChip: View {
    enum Size { case small, large }
    let name: String
    let color: QuestColor
    var size: Size = .small
    var onGlass = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color.color).frame(width: 8, height: 8)
            Text(name).font(size == .small ? .twChip : .twMeta).lineLimit(1)
        }
        .foregroundStyle(color.color)
        .padding(.leading, size == .small ? 8 : 11)
        .padding(.trailing, size == .small ? 10 : 14)
        .frame(minHeight: size == .small ? TW.Size.chipSmall : TW.Size.chipLarge)
        .background {
            if !onGlass {
                Capsule().fill(color.color.opacity(reduceTransparency ? TW.Size.questTintReduced : TW.Size.questTint))
            }
        }
        .modifier(OptionalGlass(enabled: onGlass))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vision: \(name)")
    }
}

private struct OptionalGlass: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.twGlass() } else { content }
    }
}

// MARK: CheckCircle (5.2)
struct CheckCircle: View {
    let isDone: Bool
    let color: QuestColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(color.color, lineWidth: 2)
                if isDone {
                    Circle().fill(color.color)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color.twBackground)
                }
            }
            .frame(width: TW.Size.check, height: TW.Size.check)
            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(TW.Motion.quick, value: isDone)
        .sensoryFeedback(.success, trigger: isDone) { _, new in new }
        .accessibilityLabel(isDone ? "Erledigt" : "Nicht erledigt")
    }
}

// MARK: DeliverableProgress (5.4)
struct ProgressBarTW: View {
    let value: Double            // 0…1
    let color: QuestColor
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.twSurface2)
                Capsule().fill(color.color).frame(width: geo.size.width * value.clamped(to: 0...1))
            }
        }
        .frame(height: TW.Size.progressBar)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) Prozent")
    }
}

struct ProgressRingTW: View {
    let value: Double
    let color: Color
    var size: CGFloat = 48
    var body: some View {
        let line = max(3, size * TW.Size.ringStrokeRatio)
        ZStack {
            Circle().stroke(Color.twSurface2, lineWidth: line)
            Circle().trim(from: 0, to: value.clamped(to: 0...1))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) Prozent")
    }
}

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}
```

### A.6 `TaskCard.swift`

```swift
import SwiftUI

struct TaskCardModel: Identifiable {
    enum State { case normal, active(startedAt: Date), done }
    let id: UUID
    var title: String
    var questName: String
    var questColor: QuestColor
    var meta: String             // z. B. "Prototyp" oder "0:45"
    var state: State
}

struct TaskCard: View {
    let task: TaskCardModel
    var onToggleDone: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var isDone: Bool { if case .done = task.state { true } else { false } }
    private var startedAt: Date? { if case .active(let d) = task.state { d } else { nil } }

    var body: some View {
        HStack(alignment: .top, spacing: TW.Space.s) {
            CheckCircle(isDone: isDone, color: task.questColor, action: onToggleDone)
                .padding(-10) // 44-pt-Trefferfläche, optisch 24 pt

            VStack(alignment: .leading, spacing: 6) {
                Text(task.title)
                    .font(.twTask)
                    .foregroundStyle(isDone ? Color.twTextSecondary : Color.twTextPrimary)
                metaRow
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, TW.Space.m)
        .background {
            if !isDone { RoundedRectangle.tw(TW.Radius.card).fill(Color.twSurface1) }
        }
        .overlay {
            if startedAt != nil {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twAccent, lineWidth: 2)
            } else if contrast == .increased && !isDone {
                RoundedRectangle.tw(TW.Radius.card).strokeBorder(Color.twHairline, lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle.tw(TW.Radius.card))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var metaRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: TW.Space.xs))
        layout {
            QuestChip(name: task.questName, color: task.questColor)
            Text(task.meta).font(.twMeta).foregroundStyle(Color.twTextSecondary)
            if let startedAt { LiveTimeCapsule(start: startedAt) }
        }
    }
}

/// Live-Kapsel in der aktiven Karte: pulsierender Punkt + hochzählende Zeit.
struct LiveTimeCapsule: View {
    let start: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Color.twAccent).frame(width: 7, height: 7)
                .opacity(dim ? 0.35 : 1)
                .onAppear { if !reduceMotion { withAnimation(TW.Motion.pulse) { dim = true } } }
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
                .font(.twTimerInline)
        }
        .foregroundStyle(Color.twAccent)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Color.twAccent.opacity(0.16), in: Capsule())
    }
}
```

Einsatz in Listen (iPhone):

```swift
TaskCard(task: task)
    .swipeActions(edge: .leading)  { Button("Timer starten", systemImage: "play.fill") { start(task) }.tint(.twAccent) }
    .swipeActions(edge: .trailing) {
        Button("Erledigt", systemImage: "checkmark") { done(task) }.tint(.twSuccess)
        Button("Auf morgen", systemImage: "moon") { tomorrow(task) }
    }
    .contextMenu { TaskContextMenu(task: task) }
    .listRowSeparator(.hidden)
    .listRowBackground(Color.clear)
    .listRowInsets(EdgeInsets(top: 5, leading: TW.Space.m, bottom: 5, trailing: TW.Space.m))
```

### A.7 `TimerPill.swift` mit Morph

```swift
import SwiftUI

struct TimerPill: View {
    let title: String
    let startedAt: Date
    var isPaused = false
    var compact = false            // Mac-Toolbar
    var onTogglePause: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(isPaused ? Color.twWarning : Color.twAccent).frame(width: 8, height: 8)
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 4)
            Group {
                if isPaused { Text("Pausiert") }
                else { Text(timerInterval: startedAt...Date.distantFuture, countsDown: false) }
            }
            .font(.twTimerInline)
            .foregroundStyle(isPaused ? Color.twWarning : Color.twAccent)
            Button(action: onTogglePause) {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
                    .background(Color.twTextPrimary.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPaused ? "Fortsetzen" : "Pausieren")
        }
        .padding(.leading, compact ? 12 : 16).padding(.trailing, compact ? 4 : 7)
        .frame(height: compact ? TW.Size.pillMac : TW.Size.pillPhone)
        .twGlass(interactive: true)
    }
}

/// Start-Kreis → laufende Pille als ein Glas-Element (5.6).
struct TimerStartMorph: View {
    @Binding var startedAt: Date?
    let title: String
    @Namespace private var glassNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlassEffectContainer(spacing: TW.Space.s) {
            if let startedAt {
                TimerPill(title: title, startedAt: startedAt)
                    .glassEffectID("timer", in: glassNS)
            } else {
                Button {
                    withAnimation(TW.Motion.resolve(TW.Motion.morph, reduceMotion: reduceMotion)) { startedAt = .now }
                } label: {
                    Image(systemName: "play.fill").font(.title3.weight(.semibold))
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.twOnAccent)
                .glassEffect(.regular.tint(.twAccent).interactive(), in: .circle)
                .glassEffectID("timer", in: glassNS)
                .sensoryFeedback(.start, trigger: startedAt)
                .accessibilityLabel("Timer starten")
            }
        }
    }
}
```

iPhone-Einbindung:

```swift
TabView(selection: $tab) {
    Tab("Heute",   systemImage: "sun.max",     value: .today)   { TodayView() }
    Tab("Woche",   systemImage: "calendar",    value: .week)    { WeekPlanView() }
    Tab("Visionen",  systemImage: "flag",        value: .quests)  { QuestsView() }
    Tab("Logbuch", systemImage: "book.closed", value: .logbook) { LogbookView() }
    Tab("Neu", systemImage: "plus", value: .new, role: .search) { QuickInputView() }
}
.tint(.twAccent)
.tabBarMinimizeBehavior(.onScrollDown)
.tabViewBottomAccessory {
    if let running = timer.current {
        TimerPill(title: running.title, startedAt: running.startedAt, isPaused: running.isPaused,
                  onTogglePause: timer.togglePause)
            .onTapGesture { showFocus = true }
    }
}
.fullScreenCover(isPresented: $showFocus) { FocusView() }
```

### A.8 `FocusTimerView.swift` und `AmbientBackground.swift`

```swift
import SwiftUI

struct AmbientBackground: View {
    let primary: QuestColor
    var secondary: QuestColor = .orange
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.twBackground
            if !reduceTransparency {
                GeometryReader { geo in
                    Circle().fill(primary.color)
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.55)
                        .position(x: geo.size.width * 0.25, y: geo.size.height * 0.3)
                        .opacity(scheme == .dark ? 0.55 : 0.35)
                    Circle().fill(secondary.color)
                        .frame(width: geo.size.width * 0.8, height: geo.size.height * 0.5)
                        .position(x: geo.size.width * 0.9, y: geo.size.height * 0.85)
                        .opacity(scheme == .dark ? 0.35 : 0.22)
                }
                .blur(radius: 70)
            }
        }
        .ignoresSafeArea()
    }
}

struct FocusTimerView: View {
    let questName: String
    let deliverable: String
    let questColor: QuestColor
    let taskTitle: String
    let phaseEnd: Date
    let phaseLength: TimeInterval        // z. B. 25 * 60
    let round: Int, rounds: Int
    var isPaused = false
    var platform: TimerHeroFont.Platform = .phone
    var onStop: () -> Void = {}, onTogglePause: () -> Void = {}, onSkip: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 20) {
            QuestChip(name: "\(questName) · \(deliverable)", color: questColor, size: .large, onGlass: true)
            Text(taskTitle).font(.title2.weight(.semibold)).multilineTextAlignment(.center)

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let remaining = max(0, phaseEnd.timeIntervalSince(ctx.date))
                let progress = 1 - remaining / phaseLength
                ZStack {
                    if !typeSize.isAccessibilitySize {
                        ProgressRingTW(value: progress, color: questColor.color,
                                       size: platform == .phone ? TW.Size.focusRingPhone : TW.Size.focusRingMac)
                    }
                    VStack(spacing: 8) {
                        Text(Duration.seconds(remaining).formatted(.time(pattern: .minuteSecond)))
                            .twTimerHero(platform)
                        Text("Fokus \(round) von \(rounds)").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Int(remaining) / 60) Minuten \(Int(remaining) % 60) Sekunden verbleibend")
            }

            PomodoroDots(done: round - 1, current: round, total: rounds, color: questColor)

            GlassEffectContainer(spacing: 18) {
                HStack(spacing: 18) {
                    Button(action: onStop) { Image(systemName: "stop.fill").frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary) }
                        .buttonStyle(.plain).glassEffect(.clear.interactive(), in: .circle)
                        .accessibilityLabel("Stoppen")
                    Button(action: onTogglePause) {
                        Image(systemName: isPaused ? "play.fill" : "pause.fill").font(.title.weight(.semibold))
                            .frame(width: TW.Size.focusPrimary, height: TW.Size.focusPrimary)
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.twOnAccent)
                    .glassEffect(.regular.tint(.twAccent).interactive(), in: .circle)
                    .accessibilityLabel(isPaused ? "Fortsetzen" : "Pausieren")
                    Button(action: onSkip) { Image(systemName: "forward.end").frame(width: TW.Size.focusSecondary, height: TW.Size.focusSecondary) }
                        .buttonStyle(.plain).glassEffect(.clear.interactive(), in: .circle)
                        .accessibilityLabel("Überspringen")
                }
            }
        }
        .padding(TW.Space.l)
        .background(AmbientBackground(primary: questColor))
    }
}

struct PomodoroDots: View {
    let done: Int, current: Int, total: Int
    let color: QuestColor
    var body: some View {
        HStack(spacing: TW.Space.xs) {
            ForEach(1...total, id: \.self) { i in
                Circle()
                    .fill(i <= done ? color.color : (i == current ? Color.twAccent.opacity(0.35) : Color.clear))
                    .overlay(Circle().strokeBorder(i <= done ? color.color : (i == current ? Color.twAccent : Color.twTextSecondary), lineWidth: 1.5))
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Runde \(current) von \(total)")
    }
}
```

### A.9 `UndoToast.swift`

```swift
import SwiftUI

struct UndoToast: View {
    let message: String
    let onUndo: () -> Void
    var body: some View {
        HStack(spacing: TW.Space.s) {
            Image(systemName: "checkmark").foregroundStyle(Color.twSuccess)
            Text(message).font(.subheadline)
            Spacer(minLength: TW.Space.xs)
            Button("Widerrufen", action: onUndo)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.twAccent)
                .padding(.horizontal, 14).frame(height: 36)
                .background(Color.twAccent.opacity(0.14), in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(.leading, TW.Space.m).padding(.trailing, TW.Space.xs)
        .frame(height: 50)
        .twGlass()
        .padding(.horizontal, TW.Space.m)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .onAppear { AccessibilityNotification.Announcement(message).post() }
    }
}
```

### A.10 Formatierung

```swift
import Foundation

enum TWFormat {
    /// "0:45", "1:05"
    static func duration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        return String(format: "%d:%02d", m / 60, m % 60)
    }
    /// "Mittwoch, 2. Dezember"
    static func dayTitle(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
    /// "62 %" mit schmalem Leerzeichen
    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))\u{202F}%" }
    /// "3:10 geplant · 1:05 erfasst"
    static func daySummary(planned: TimeInterval, tracked: TimeInterval) -> String {
        "\(duration(planned)) geplant · \(duration(tracked)) erfasst"
    }
}
```

### A.11 Live Activity (Skizze)

```swift
import ActivityKit
import WidgetKit
import SwiftUI

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phaseEnd: Date
        var round: Int
        var rounds: Int
        var progress: Double
        var isPaused: Bool
    }
    var taskTitle: String
    var questName: String
    var questColor: QuestColor
}

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { ctx in
            // Sperrbildschirm: Glas-Karte (5.18)
            VStack(alignment: .leading, spacing: 12) {
                HStack { QuestChip(name: ctx.attributes.questName, color: ctx.attributes.questColor)
                         Text("Fokus \(ctx.state.round) von \(ctx.state.rounds)").font(.twMeta) }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(ctx.attributes.taskTitle).font(.headline)
                        ProgressBarTW(value: ctx.state.progress, color: ctx.attributes.questColor)
                    }
                    Text(timerInterval: Date.now...ctx.state.phaseEnd, countsDown: true)
                        .font(.system(size: 40, weight: .semibold)).monospacedDigit()
                        .frame(maxWidth: 120, alignment: .trailing)
                }
            }
            .padding(TW.Space.m)
        } dynamicIsland: { ctx in
            let accent = Color(hex: 0x0A84FF)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(ctx.attributes.questName) · Fokus \(ctx.state.round)/\(ctx.state.rounds)")
                            .font(.caption).foregroundStyle(.white.opacity(0.65))
                        Text(ctx.attributes.taskTitle).font(.headline)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date.now...ctx.state.phaseEnd, countsDown: true)
                        .font(.system(size: 34, weight: .semibold)).monospacedDigit()
                }
            } compactLeading: {
                HStack(spacing: 6) { Circle().fill(accent).frame(width: 8, height: 8); Text("Fokus").font(.caption.weight(.semibold)) }
            } compactTrailing: {
                Text(timerInterval: Date.now...ctx.state.phaseEnd, countsDown: true)
                    .font(.twTimerInline).foregroundStyle(accent).frame(width: 48)
            } minimal: {
                ProgressRingTW(value: ctx.state.progress, color: ctx.attributes.questColor.onBlack, size: 20)
            }
        }
    }
}
```

### A.12 Menüleisten-Timer (macOS, Skizze)

```swift
@main
struct TagwerkApp: App {
    @State private var timer = TimerStore()
    var body: some Scene {
        WindowGroup { RootView().environment(timer) }
        WindowGroup(id: "focus") { FocusView().environment(timer) }
        #if os(macOS)
        MenuBarExtra {
            MenuBarTimerPanel().environment(timer)     // Glas-Popover 300 pt (5.19)
        } label: {
            if let run = timer.current {
                Label { Text(timerInterval: Date.now...run.phaseEnd, countsDown: true).monospacedDigit() }
                      icon: { Image(systemName: "circle.lefthalf.filled") }
            } else {
                Image(systemName: "scope")
            }
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}
```

---

## Anhang B – Token-Export (JSON)

Für Tools und Tests: dieselben Werte maschinenlesbar.

```json
{
  "color": {
    "background":    { "dark": "#000000", "light": "#F2F2F7" },
    "surface1":      { "dark": "#1C1C1E", "light": "#FFFFFF" },
    "surface2":      { "dark": "#2C2C2E", "light": "#E5E5EA" },
    "textPrimary":   { "dark": "#FFFFFF", "light": "#000000" },
    "textSecondary": { "dark": "#AEAEB2", "light": "#636366" },
    "accent":        { "dark": "#409CFF", "light": "#005BBF" },
    "onAccent":      { "dark": "#000000", "light": "#FFFFFF" },
    "success":       { "dark": "#30D158", "light": "#1F7A37" },
    "warning":       { "dark": "#FFD60A", "light": "#985600" },
    "danger":        { "dark": "#FF6961", "light": "#C90014" },
    "hairline":      { "dark": "#38383A", "light": "#D1D1D6" }
  },
  "quest": {
    "red":    { "dark": "#FF7A72", "light": "#C4261E" },
    "orange": { "dark": "#FFA54F", "light": "#A65300" },
    "mint":   { "dark": "#5AE0CF", "light": "#0A7268" },
    "green":  { "dark": "#4CD97B", "light": "#1C7A3B" },
    "yellow": { "dark": "#FFD54A", "light": "#7F6400" },
    "cyan":   { "dark": "#5FD3F5", "light": "#086A85" },
    "indigo": { "dark": "#8E8BFF", "light": "#4B47C9" },
    "violet": { "dark": "#C78BFF", "light": "#7A35B8" },
    "pink":   { "dark": "#FF7AB8", "light": "#B0215F" },
    "brown":  { "dark": "#C9A27E", "light": "#7A5636" }
  },
  "space":  { "xxs": 4, "xs": 8, "s": 12, "m": 16, "l": 24, "xl": 32, "xxl": 48 },
  "radius": { "xs": 6, "s": 10, "m": 16, "field": 18, "panel": 24, "card": 26, "sheet": 38, "capsule": "capsule" },
  "type": {
    "largeTitle":  { "style": "largeTitle",  "size": 34, "weight": "bold",     "design": "rounded" },
    "title":       { "style": "title2",      "size": 22, "weight": "bold",     "design": "rounded" },
    "section":     { "style": "title3",      "size": 20, "weight": "bold",     "design": "rounded" },
    "task":        { "style": "body",        "size": 17, "weight": "medium",   "design": "default" },
    "body":        { "style": "body",        "size": 17, "weight": "regular",  "design": "default" },
    "meta":        { "style": "footnote",    "size": 13, "weight": "medium",   "design": "rounded" },
    "caption":     { "style": "caption",     "size": 12, "weight": "medium",   "design": "rounded" },
    "chip":        { "style": "caption",     "size": 12, "weight": "semibold", "design": "rounded" },
    "timerInline": { "style": "subheadline", "size": 15, "weight": "semibold", "design": "default", "monospacedDigit": true },
    "timerHero":   { "relativeTo": "largeTitle", "size": 64,  "weight": "semibold", "design": "default", "monospacedDigit": true, "tracking": -2, "maxScale": 1.35 },
    "timerHeroMac":{ "relativeTo": "largeTitle", "size": 84,  "weight": "semibold", "design": "default", "monospacedDigit": true, "tracking": -3, "maxScale": 1.35 }
  },
  "motion": {
    "morph":    { "type": "spring", "duration": 0.45, "bounce": 0.15 },
    "standard": { "type": "spring", "duration": 0.35, "bounce": 0.1 },
    "quick":    { "type": "easeOut", "duration": 0.2 },
    "pulse":    { "duration": 2.0, "opacityFrom": 1, "opacityTo": 0.35 },
    "toastSeconds": 4
  }
}
```
