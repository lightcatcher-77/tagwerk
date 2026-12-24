# AGENTS.md – Tagwerk

Verbindliche Regeln für alle Agenten, die an Tagwerk arbeiten. Grundlage: die Karpathy-Leitlinien
(Plugin „andrej-karpathy-skills“ 1.0.0, MIT, von forrestchang; Originaltext auch unter
`.claude/skills/karpathy-guidelines/SKILL.md`).

**Abwägung:** Die Regeln setzen auf Sorgfalt statt Tempo. Bei trivialen Aufgaben mit
Augenmaß anwenden.

## Projektkontext

- Native App in SwiftUI für macOS, iPhone und iPad, Daten lokal mit SwiftData
  und geräteübergreifend in der privaten CloudKit-Datenbank. Modelle CloudKit-kompatibel halten.
- Verbindliche Designvorgabe: `docs/Tagwerk-Design-System.md`. Farben, Schriften,
  Abstände und Glas-Effekte nur über die Tokens in `Tagwerk/DesignSystem/` verwenden.
- Design-Skill Impeccable (`.claude/skills/impeccable/`, Aufruf `/impeccable`): Bei Widerspruch gilt das
  Design-System. Kein eigenes `DESIGN.md` anlegen; `live`, `generate` und der Detektor sind nur fürs Web.
- Antworten an Daniel auf Deutsch.

## 1. Erst denken, dann coden

**Nichts unterstellen. Unklarheit nicht verstecken. Abwägungen offenlegen.**

- Annahmen ausdrücklich nennen. Bei Unsicherheit fragen.
- Gibt es mehrere Deutungen, sie aufzeigen, nicht stillschweigend eine wählen.
- Gibt es einen einfacheren Weg, ihn nennen. Wenn nötig widersprechen.
- Ist etwas unklar: anhalten, benennen, was unklar ist, und fragen.

## 2. Einfachheit zuerst

**So wenig Code wie nötig. Nichts auf Vorrat.**

- Keine Funktionen über die Anfrage hinaus.
- Keine Abstraktionen für Code, der nur einmal gebraucht wird.
- Keine „Flexibilität“ oder Konfigurierbarkeit, die niemand verlangt hat.
- Keine Fehlerbehandlung für unmögliche Fälle.
- Wenn 200 Zeilen auch 50 sein könnten: neu schreiben.

Prüffrage: Würde eine erfahrene Entwicklerin das überkompliziert finden? Dann vereinfachen.

## 3. Chirurgische Änderungen

**Nur anfassen, was nötig ist. Nur den eigenen Dreck wegräumen.**

- Benachbarten Code, Kommentare oder Formatierung nicht „verbessern“.
- Nichts umbauen, was nicht kaputt ist.
- Den vorhandenen Stil übernehmen, auch wenn du es anders machen würdest.
- Unbenutzten Fremdcode erwähnen, nicht löschen.
- Was durch deine Änderung verwaist (Imports, Variablen, Funktionen), entfernst du.

Prüfstein: Jede geänderte Zeile lässt sich direkt auf die Anfrage zurückführen.

## 4. Zielgerichtet arbeiten

**Erfolgskriterien festlegen. Wiederholen, bis sie nachweislich erfüllt sind.**

Aufgaben in überprüfbare Ziele übersetzen:
- „Validierung hinzufügen“ → Tests für ungültige Eingaben schreiben, dann grün machen.
- „Bug beheben“ → Test schreiben, der den Bug zeigt, dann grün machen.
- „X umbauen“ → Tests laufen vorher und nachher durch.

Bei mehrstufigen Aufgaben kurz planen:
```
1. [Schritt] → prüfen: [Kriterium]
2. [Schritt] → prüfen: [Kriterium]
```

Für Tagwerk heißt „prüfen“ mindestens: das Projekt baut in Xcode ohne neue Warnungen,
und die geänderte Ansicht wurde im Simulator bzw. auf dem Mac angesehen.

---

**Die Regeln wirken, wenn:** Diffs weniger unnötige Änderungen enthalten, seltener wegen
Überkomplizierung neu geschrieben werden muss und Rückfragen vor der Umsetzung kommen
statt nach dem Fehler.

## Speicherplatz bei Builds

- Für lokale Tagwerk-Builds denselben Derived-Data-Ordner `/Volumes/Tagwerk Arbeit/Build-Daten` wiederverwenden
  (`xcodebuild -derivedDataPath "/Volumes/Tagwerk Arbeit/Build-Daten"`). Keine neuen Build-Ordner pro Test anlegen.
- Projektdateien und Bildressourcen bleiben erhalten. Build-Zwischenspeicher nur gezielt bereinigen;
  Simulatorgeräte oder ihre Daten nicht ohne ausdrückliche Zustimmung löschen.
