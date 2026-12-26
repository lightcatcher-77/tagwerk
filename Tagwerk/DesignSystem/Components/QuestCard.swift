import SwiftUI

/// Quest-Karte (5.5) im Aufbau von Quests Karten: Symbol-Kachel und Titel oben,
/// groß die Zeit dieser Woche, klein die Gesamtzeit. Darunter (Tagwerk) die Deliverables.
struct QuestCard: View {
    let quest: Quest
    @Environment(\.dynamicTypeSize) private var typeSize

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack(alignment: .top, spacing: TW.Space.s) {
                QuestTile(quest: quest, size: TW.Size.questTile)
                VStack(alignment: .leading, spacing: 2) {
                    Text(quest.compactName).font(.twTask.weight(.semibold))
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    if let done = quest.completedAt {
                        Text("Abgeschlossen am \(TWFormat.dayMonth(done))")
                            .font(.twMeta).foregroundStyle(Color.twSuccess)
                    } else if let target = quest.targetDate {
                        Text("bis \(TWFormat.dayMonth(target))").font(.twMeta).foregroundStyle(Color.twTextSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: TW.Space.xxs))
                                                      : AnyLayout(HStackLayout(alignment: .lastTextBaseline))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TWFormat.duration(quest.trackedTime(since: weekStart)))
                        .font(.twNumber).monospacedDigit()
                    Text("diese Woche").font(.twCaption).foregroundStyle(Color.twTextSecondary)
                }
                if !typeSize.isAccessibilitySize { Spacer() }
                Text("\(TWFormat.duration(quest.trackedTime(since: .distantPast))) insgesamt")
                    .font(.twMeta).monospacedDigit().foregroundStyle(Color.twTextSecondary)
            }
            ForEach(quest.sortedDeliverables) { d in
                HStack(spacing: TW.Space.s) {
                    DeliverableCheck(deliverable: d)
                    VStack(alignment: .leading, spacing: TW.Space.xxs) {
                        HStack {
                            Text(d.name).font(.twSubheadline).lineLimit(1)
                                .strikethrough(d.completedAt != nil, color: .twTextSecondary)
                            Spacer()
                            Text("\(d.doneCount) von \(d.totalCount)").font(.twMeta).monospacedDigit()
                        }
                        .foregroundStyle(d.progress == 0 || d.completedAt != nil ? Color.twTextSecondary : Color.twTextPrimary)
                        ProgressBarTW(value: d.progress, color: quest.color.color)
                    }
                }
            }
        }
        .padding(TW.Space.m)
        .frame(maxWidth: .infinity, minHeight: TW.Size.statTileMinHeight * 2, alignment: .topLeading)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.card))
        .twCardLift(TW.Radius.card)
        .contentShape(RoundedRectangle.tw(TW.Radius.card))
        .accessibilityElement(children: .combine)
    }
}

/// Symbol-Kachel in Quest-Farbe.
struct QuestTile: View {
    let quest: Quest
    var size: CGFloat
    var body: some View {
        Image(systemName: quest.symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(quest.color.color)
            .frame(width: size, height: size)
            .background(quest.color.color.opacity(TW.Size.tileTint), in: RoundedRectangle.tw(TW.Radius.tile))
    }
}
