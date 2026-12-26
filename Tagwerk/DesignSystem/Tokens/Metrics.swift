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
        /// Abstand Punkt ↔ Text in Chips und Kapseln
        static let dot: CGFloat = 6
        /// vertikaler Innenabstand der Aufgabenkarte
        static let cardVertical: CGFloat = 10
        /// Abstand zwischen Karten in Listen (halb, pro Zeile oben/unten)
        static let rowGap: CGFloat = 5
        /// Abstand zwischen Elementen im Fokus
        static let focusStack: CGFloat = 20
    }
    enum Radius {
        static let xs:    CGFloat = 6
        static let s:     CGFloat = 10
        static let tile:  CGFloat = 12
        static let m:     CGFloat = 16
        /// Zeitblöcke im Kalender, Gerätetermine
        static let block: CGFloat = 14
        /// Kopfkarte im iPhone-Kalender
        static let headerCard: CGFloat = 22
        static let field: CGFloat = 18
        static let panel: CGFloat = 24
        static let card:  CGFloat = 26
        static let sheet: CGFloat = 38
    }
    enum Size {
        static let tapTarget:      CGFloat = 44
        static let chipSmall:      CGFloat = 24
        static let chipLarge:      CGFloat = 30
        static let chipDot:        CGFloat = 8
        static let check:          CGFloat = 24
        static let checkStroke:    CGFloat = 2
        static let liveDot:        CGFloat = 7
        static let liveCapsule:    CGFloat = 26
        static let pillPhone:      CGFloat = 48
        static let pillMac:        CGFloat = 36
        static let pillMacWidth:   CGFloat = 290
        static let pillButtonPhone: CGFloat = 34
        static let pillButtonMac:  CGFloat = 28
        static let toastHeight:    CGFloat = 50
        static let toastButton:    CGFloat = 36
        static let focusHeader:    CGFloat = 44
        static let focusControl:   CGFloat = 56
        /// Fokus-Bogen (Halbkreis, halb so hoch): größte Breite iPhone, iPad/Mac hoch und quer, kleinste Breite im kleinen Fenster
        static let focusArcPhone:     CGFloat = 340
        static let focusArcMax:       CGFloat = 600
        static let focusArcLandscape: CGFloat = 652
        static let focusArcMin:       CGFloat = 200
        /// Fokus im Querformat (Timer links, Notizen rechts): Anteil der Timer-Spalte, kleinste Notizenspalte
        /// und ab welchem Verhältnis Breite : Höhe umgeschaltet wird
        static let focusTimerColumnRatio: CGFloat = 0.66
        static let focusNotesColumnMin: CGFloat = 340
        static let focusLandscapeRatio: CGFloat = 1.2
        /// Fokus: Platz für Notizen (Formatleiste + einige Zeilen), der beim Bogen freigehalten wird
        static let focusNotesMin:  CGFloat = 160
        /// Anteil der Bogenbreite, den Zeit und Beschriftung höchstens einnehmen
        static let focusArcTextRatio: CGFloat = 0.6
        /// Mac: kleinste Fenstergröße; darunter passt der Fokus-Timer nicht mehr ganz hinein
        static let windowMinWidth:  CGFloat = 400
        static let windowMinHeight: CGFloat = 480
        /// Darunter steht der Titel im Plan-Kopf in einer eigenen Zeile
        static let narrowHeader:    CGFloat = 500
        /// Ab dieser Breite stehen Liste und Zeitleiste (Start) bzw. Diagramm und Liste (Rückblick) nebeneinander
        static let wideLayoutMinWidth: CGFloat = 760
        static let pomodoroDot:    CGFloat = 10
        static let ringStrokeRatio: CGFloat = 0.06
        static let ringMinStroke:  CGFloat = 3
        static let ringMedium:     CGFloat = 48
        static let ringLarge:      CGFloat = 76
        static let progressBar:    CGFloat = 8
        static let questTile:      CGFloat = 40
        static let questTileLarge: CGFloat = 56
        static let colorSwatch:    CGFloat = 36
        static let logColorBar:    CGFloat = 4
        static let logColorBarHeight: CGFloat = 28
        static let logRowMinHeight: CGFloat = 52
        static let emptyIcon:      CGFloat = 44
        /// iPhone: runde Glas-Knöpfe im Seitenkopf (mit Glas-Rand ca. 44 pt Trefferfläche)
        static let headerButton:   CGFloat = 36
        static let formatButtonWidth: CGFloat = 40
        static let sheetMinWidth:  CGFloat = 440
        static let sheetMinHeight: CGFloat = 480
        static let sendButton:     CGFloat = 40
        static let quickInputHeight: CGFloat = 52
        static let suggestionDot:  CGFloat = 12
        static let boardColumn:    CGFloat = 260
        /// Knopf zum Ein-/Ausklappen der Plan-Seitenleiste (Mac)
        static let sidebarToggle:  CGFloat = 44
        /// iPad: genug Platz für lesbare Ablagekarten und drei Reiter mit Touch-Zielen.
        static let ablageSidebarPad: CGFloat = 260
        static let statTileMinHeight: CGFloat = 92
        static let chartHeight:    CGFloat = 180
        static let pastDayOpacity: Double  = 0.6
        static let reflectionMinHeight: CGFloat = 72
        /// Zeitleiste (Start) und Kalender: Höhe einer Stunde, Breite der Uhrzeit-Spalte
        static let hourHeight:     CGFloat = 56
        static let hourLabelWidth: CGFloat = 44
        /// Vertikaler Abstand zur Jetzt-Linie für die Schriftfarbe im Kern und am Rand des Leuchtens.
        static let hourGlowCore: CGFloat = 20
        static let hourGlowEdge: CGFloat = 72
        static let timelineColumn: CGFloat = 340
        /// Breite für die automatische Wochenansicht. Eine manuelle Auswahl hat Vorrang.
        static let calendarDayWidth: CGFloat = 96
        static let compactBlockWidth: CGFloat = 190
        static let timeBlockControlWidth: CGFloat = 30
        static let timeBlockInset: CGFloat = 2
        static let timeBlockMinHeight: CGFloat = 3
        /// Farbbalken links im Zeitblock (Gerätetermin: 3)
        static let blockStripe:    CGFloat = 4
        /// iPhone: Höhe der Tageskachel in der Wochenleiste (inkl. Zeile mit Plan-Punkt und Zeit)
        static let weekStripHeight: CGFloat = 76
        static let timeBlockTitleMinHeight: CGFloat = 18
        /// Kalender-Zoom: ab dieser Stundenhöhe zeigen Uhrzeit-Spalte und Raster auch die halbe Stunde.
        static let halfHourZoom:   CGFloat = 112
        /// Griffe zum Ziehen von Anfang und Ende eines Zeitblocks (Punkt und Trefferfläche)
        static let timeHandleDot:  CGFloat = 12
        static let timeHandleHit:  CGFloat = 32
        static let nowDot:         CGFloat = 7
        static let weekBarWidth:   CGFloat = 120
        /// Mac: Breite der Wochensumme im Kopf (Text und Balken)
        static let weekSumWidth:   CGFloat = 200
        /// Schwebender Plus-Knopf unten rechts (iPhone)
        static let addButton:      CGFloat = 56
        /// Platz rechts neben Kalenderblöcken, damit das Plus nichts verdeckt
        static let addButtonReserve: CGFloat = addButton + Space.l
        static let questGridMin:   CGFloat = 280
        /// Größte Breite einspaltiger Listen wie dem Quest-Detail (Mac, 6.x: „Liste max. Breite 720“)
        static let listMaxWidth:   CGFloat = 720
        /// Gestrichelter Rand für Eingabefelder („hier etwas hinzufügen“)
        static let inputDash:      [CGFloat] = [4, 3]
        static let inputHeight:    CGFloat = 40
        /// Habit-Tracker: Kartenbreite, Wochentags-Balken, Fortschrittsringe
        static let habitCardMin:   CGFloat = 160
        static let habitBarHeight: CGFloat = 92
        static let habitRings:     CGFloat = 116
        static let questTint:      Double  = 0.16
        static let questTintReduced: Double = 0.24
        /// Kalender: erfasste Zeit, blasse Timebox, Gerätetermin
        static let entryTint:      Double  = 0.18
        /// Platz unter einem zu niedrigen Block für sein hängendes Etikett (muss in der Tippfläche liegen)
        static let calloutHitSpace: CGFloat = 26
        static let timeboxGhost:   Double  = 0.16
        static let deviceFill:     Double  = 0.09
        static let tileTint:       Double  = 0.18
        static let accentTint:     Double  = 0.16
        static let toastActionTint: Double = 0.14
        static let pillButtonTint: Double  = 0.10
        /// Rand der runden Filter-Knöpfe (Textfarbe), damit sie sich in jedem Design vom Grund abheben
        static let controlBorder:  Double  = 0.75
        static let controlBorderDark: Double = 0.50
        static let dragHandleOpacity: Double = 0.45
    }
    enum Motion {
        static let completionDuration: Double = 0.7
        static let morph    = Animation.spring(duration: 0.45, bounce: 0.15)
        static let standard = Animation.spring(duration: 0.35, bounce: 0.1)
        static let quick    = Animation.easeOut(duration: 0.2)

        // Ablage: Die Fläche dehnt sich erst zur Seite, dann nach oben; die Karten folgen nacheinander. Zu geht es ruhiger.
        static func trayWidth(open: Bool) -> Animation {
            open ? .spring(duration: 0.46, bounce: 0.2) : .spring(duration: 0.42, bounce: 0.12).delay(0.04)
        }
        static func trayHeight(open: Bool) -> Animation {
            open ? .spring(duration: 0.52, bounce: 0.28).delay(0.05) : .spring(duration: 0.36, bounce: 0.08)
        }
        static func trayFade(open: Bool) -> Animation {
            open ? .easeOut(duration: 0.22).delay(0.06) : .easeOut(duration: 0.16)
        }
        static func trayCard(open: Bool, index: Int) -> Animation {
            open ? .spring(duration: 0.48, bounce: 0.26).delay(0.1 + 0.045 * Double(min(index, 4))) : .easeOut(duration: 0.18)
        }
        /// Das Plus kommt erst zurück, wenn die Ablage Platz gemacht hat.
        static func trayPlus(open: Bool) -> Animation {
            open ? quick : .spring(duration: 0.48, bounce: 0.3).delay(0.14)
        }
        static let toastDuration: Duration = .seconds(4)
        /// Verzögerung, bevor eine erledigte Karte in „Erledigt“ rutscht
        static let doneSlideDelay: Duration = .milliseconds(600)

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

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}
