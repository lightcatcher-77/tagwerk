import SwiftUI

/// Quest-Karte (5.5): Kopf mit Symbol-Kachel und Ring, darunter die Deliverables.
struct QuestCard: View {
    let quest: Quest

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }

    private var meta: String {
        let count = quest.deliverables?.count ?? 0
        var text = count == 1 ? "1 Deliverable" : "\(count) Deliverables"
        if let target = quest.targetDate { text += " · bis \(TWFormat.dayMonth(target))" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TW.Space.s) {
            HStack(spacing: TW.Space.s) {
                QuestTile(quest: quest, size: TW.Size.questTile)
                VStack(alignment: .leading, spacing: 2) {
                    Text(quest.name).font(.twTask.weight(.semibold))
                    Text(meta).font(.twMeta).foregroundStyle(Color.twTextSecondary)
                }
                Spacer()
                ProgressRingTW(value: quest.progress, color: quest.color.color, size: TW.Size.ringSmall)
            }
            ForEach(quest.sortedDeliverables) { d in
                VStack(alignment: .leading, spacing: TW.Space.xxs) {
                    HStack {
                        Text(d.name).font(.subheadline)
                        Spacer()
                        Text(TWFormat.percent(d.progress)).font(.twMeta).monospacedDigit()
                    }
                    .foregroundStyle(d.progress == 0 ? Color.twTextSecondary : Color.twTextPrimary)
                    ProgressBarTW(value: d.progress, color: quest.color.color)
                }
            }
            Text("\(TWFormat.duration(quest.trackedTime(since: weekStart))) erfasst diese Woche")
                .font(.twMeta).foregroundStyle(Color.twTextSecondary)
        }
        .padding(TW.Space.m)
        .background(Color.twSurface1, in: RoundedRectangle.tw(TW.Radius.card))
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
