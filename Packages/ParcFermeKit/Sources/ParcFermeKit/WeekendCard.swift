import SwiftUI
import WidgetKit

/// The large next-session widget: the race, the countdown and the car, and below them every session of the weekend.
///
/// A big race takes over the header, and the Grand Prix then has a line of its own above its sessions.
struct WeekendCard: View {
    let outlook: SessionOutlook
    let race: Race
    let theme: Theme
    let hasBackground: Bool
    var bigRace: BigRaceOutlook?

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: bigRace == nil ? 12 : 6) {
            header
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            if bigRace != nil {
                GrandPrixLine(outlook: outlook)
                    .font(.subheadline.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .accessibilityAddTraits(.isHeader)
            }
            rows.frame(maxHeight: .infinity)
        }
        .lineLimit(1)
        // `Text` takes the time zone from here, not from its format.
        .environment(\.timeZone, outlook.timeZone)
    }

    private var header: some View {
        HStack(spacing: 8 + CarOnDisc.reach) {
            headerText
                .minimumScaleFactor(0.7)
                .liftedOffPattern(of: hasBackground ? theme : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            if !textSize.isAccessibilitySize {
                CarOnDisc(theme: theme, stage: outlook.stage, hasBackground: hasBackground)
                    .frame(height: 90)
            }
        }
    }

    @ViewBuilder private var headerText: some View {
        if let bigRace {
            VStack(alignment: .leading, spacing: 0) {
                FlaggedText(Text(bigRace.race.name), country: bigRace.race.country)
                    .font(.headline)
                    .accessibilityElement()
                    .accessibilityLabel("\(bigRace.race.name), \(bigRace.race.country)")
                bigRace.headline
                    .font(.title.bold())
                    .monospacedDigit()
                    .textVariant(.sizeDependent)
                    .foregroundStyle(hasBackground ? theme.accent : .primary)
                    .widgetAccentable()
                bigRace.when
                    .font(.subheadline.weight(.medium))
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                FlaggedText(Text(race.shortName), country: race.country)
                    .font(.headline)
                    .accessibilityElement()
                    .accessibilityLabel(race.spokenName(withPlace: false))
                outlook.headline
                    // Words such as "Not confirmed" are longer than a countdown.
                    .font(outlook.countdown == nil && !outlook.isUnderWay ? .title2.bold() : .largeTitle.bold())
                    .monospacedDigit()
                    // "23h 47m" where "23 hr, 47 min" does not fit, before the text gets smaller.
                    .textVariant(.sizeDependent)
                    .minimumScaleFactor(outlook.countdown == nil ? 0.7 : 0.85)
                    .foregroundStyle(hasBackground ? theme.accent : .primary)
                    .widgetAccentable()
                Text(outlook.title)
                    .font(.subheadline.weight(.medium))
            }
        }
    }

    /// They share the height evenly, in the largest type in which the longest one fits.
    private var rows: some View {
        let sessions = outlook.schedule(of: race)
        return LargestTextThatFits {
            VStack(spacing: 0) {
                ForEach(sessions) { row($0, in: sessions) }
            }
            .font(.title3)
        }
        // Into the margins, so that the text of the rows lines up with the header.
        .padding(.horizontal, -Self.rowInset)
        .padding(.bottom, -8)
    }

    private static let rowInset = 10.0

    private func row(_ item: ScheduledSession, in sessions: [ScheduledSession]) -> some View {
        // The one that the header is about.
        let isCurrent = bigRace == nil && item.state != .later && item.session == outlook.session?.session
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            ZStack(alignment: .leading) {
                // As wide as the widest day.
                ForEach(sessions) { $0.session.dayText(in: outlook.timeZone).hidden() }
                if isFirstOfItsDay(item, in: sessions) {
                    item.session.dayText(in: outlook.timeZone)
                }
            }
            .fontWeight(.medium)
            Text(item.session.kind.name)
                .fontWeight(isCurrent ? .semibold : .regular)
                .frame(maxWidth: .infinity, alignment: .leading)
            item.session.timeText(in: outlook.timeZone)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .padding(.horizontal, Self.rowInset)
        .padding(.vertical, 3)
        .frame(maxHeight: .infinity)
        .foregroundStyle(hasBackground ? (isCurrent ? theme.field : theme.text) : .primary)
        .opacity(item.state == .over ? Theme.quietOpacity : 1)
        .background {
            if isCurrent {
                AccentFill(theme: theme, hasBackground: hasBackground)
            } else if item.state == .next {
                // The next one, while another is under way or a big race comes first.
                AccentFill.shape
                    .strokeBorder(hasBackground ? theme.accent : .primary.opacity(0.5), lineWidth: 1.5)
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.description(in: outlook.timeZone))
    }

    private func isFirstOfItsDay(_ item: ScheduledSession, in sessions: [ScheduledSession]) -> Bool {
        let day = item.session.time.day(in: outlook.timeZone)
        return sessions.first { $0.session.time.day(in: outlook.timeZone) == day } == item
    }
}

/// What stands behind the line of a table that matters most now, with text in the theme's field colour on it.
struct AccentFill: View {
    let theme: Theme
    let hasBackground: Bool

    static let shape = RoundedRectangle(cornerRadius: 14)

    var body: some View {
        // Where the system colours the widget, the text keeps its own colour, so the fill must stay pale behind it.
        Self.shape
            .fill(hasBackground ? theme.accent : Color.primary.opacity(0.2))
            .widgetAccentable()
    }
}

/// Shows its content in the largest text size that fits, up to the viewer's own.
struct LargestTextThatFits<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ViewThatFits(in: [.horizontal, .vertical]) {
            ForEach(DynamicTypeSize.allCases.filter { $0 <= textSize }.reversed(), id: \.self) { size in
                content.dynamicTypeSize(size)
            }
        }
    }
}
