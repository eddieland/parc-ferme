import SwiftUI
import WidgetKit

/// What the weekend schedule widgets show, without the background.
public struct WeekendCard: View {
    let outlook: SeasonOutlook
    let theme: Theme
    let size: TableSize
    let hasBackground: Bool

    /// `hasBackground` is as in `NextSessionCard`.
    public init(outlook: SeasonOutlook, theme: Theme, size: TableSize, hasBackground: Bool = true) {
        self.outlook = outlook
        self.theme = theme
        self.size = size
        self.hasBackground = hasBackground
    }

    public var body: some View {
        if let race = outlook.race {
            // Every session always shows, so text that is too large for that gets smaller.
            LargestTextThatFits {
                VStack(alignment: .leading, spacing: size == .large ? 8 : 4) {
                    Group {
                        switch size {
                        case .medium: mediumHeading(race)
                        case .large: LargeHeading(outlook: outlook, race: race, theme: theme, accent: accent)
                        }
                    }
                    // The table alone decides whether the width will do.
                    .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                    SessionTable(
                        sessions: outlook.next.schedule(of: race), timeZone: outlook.next.timeZone, size: size,
                        text: text, accent: accent)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            NextSessionCard(
                outlook: outlook.next, theme: theme, size: size == .large ? .small : .medium,
                hasBackground: hasBackground)
        }
    }

    private func mediumHeading(_ race: Race) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(race.shortName)
                    .font(.headline)
                    .accessibilityLabel(race.name)
                Text(race.dateText(in: outlook.next.timeZone))
                    .font(.caption)
                Spacer(minLength: 0)
                WeekendHeadline(outlook: outlook.next, accent: accent)
                    .font(.headline)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            CancelledLine(races: outlook.cancelledBefore)
        }
    }

    private var text: Color { hasBackground ? theme.text : .primary }
    private var accent: Color { hasBackground ? theme.accent : .primary }
}

private struct LargeHeading: View {
    let outlook: SeasonOutlook
    let race: Race
    let theme: Theme
    let accent: Color

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(race.name)
                        .font(.headline)
                    WeekendHeadline(outlook: outlook.next, accent: accent)
                        .font(.title2.bold())
                    Text(race.placeAndCountry)
                    if !textSize.isAccessibilitySize { Text(race.dateText(in: outlook.next.timeZone)) }
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                CancelledLine(races: outlook.cancelledBefore)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                ThemeCar(theme: theme, stage: outlook.next.stage)
                    .frame(maxWidth: 110, maxHeight: 84)
            }
        }
    }
}

/// The countdown to the next session, or the words that take its place.
private struct WeekendHeadline: View {
    let outlook: SessionOutlook
    let accent: Color

    var body: some View {
        outlook.headline
            .monospacedDigit()
            .textVariant(.sizeDependent)
            .foregroundStyle(accent)
            .widgetAccentable()
    }
}

/// A race that is cancelled would otherwise only be missing.
private struct CancelledLine: View {
    let races: [Race]

    var body: some View {
        ForEach(races) { race in
            Text("\(Image(systemName: "xmark.circle")) \(race.shortName) cancelled")
                .font(.caption)
                .accessibilityLabel("\(race.name) cancelled")
        }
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

/// The two shapes of a widget with room for a table.
public enum TableSize: Sendable { case medium, large }

/// The sessions of a weekend, one on each line: a mark for where it stands, the day, the name and the time.
struct SessionTable: View {
    let sessions: [ScheduledSession]
    let timeZone: TimeZone
    let size: TableSize
    let text: Color
    let accent: Color

    @Environment(\.dynamicTypeSize) private var textSize

    /// The full date above each day's sessions, where there is room for it.
    private var hasDayHeadings: Bool { size == .large && textSize <= .xLarge }

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 6, verticalSpacing: size == .large ? 5 : 1) {
            ForEach(sessions) { item in
                if hasDayHeadings, isFirstOfItsDay(item) {
                    item.session.fullDayText(in: timeZone)
                        .font(.footnote)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                }
                line(item)
            }
        }
        .font(size == .large ? .subheadline : .footnote)
    }

    private func line(_ item: ScheduledSession) -> some View {
        GridRow {
            Image(systemName: symbol(item.state))
                .font(.caption2)
                .opacity(item.state == .later ? 0 : 1)
                .accessibilityHidden(true)
                .gridColumnAlignment(.center)
            if !hasDayHeadings {
                item.session.dayText(in: timeZone)
                    .opacity(isFirstOfItsDay(item) ? 1 : 0)
            }
            Text(item.session.kind.name)
                .frame(maxWidth: .infinity, alignment: .leading)
            item.session.timeText(in: timeZone)
                .monospacedDigit()
                .gridColumnAlignment(.trailing)
        }
        .fontWeight(isCurrent(item) ? .bold : nil)
        .foregroundStyle(isCurrent(item) ? accent : text)
        .opacity(item.state == .over ? Theme.quietOpacity : 1)
        .widgetAccentable(isCurrent(item))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.description(in: timeZone))
    }

    private func symbol(_ state: ScheduledSession.State) -> String {
        switch state {
        case .over: "checkmark"
        case .underWay: "record.circle"
        case .next: "arrowtriangle.right.fill"
        case .later: "circle"
        }
    }

    private func isCurrent(_ item: ScheduledSession) -> Bool { item.state == .underWay || item.state == .next }

    private func isFirstOfItsDay(_ item: ScheduledSession) -> Bool {
        let day = item.session.time.day(in: timeZone)
        return sessions.first { $0.session.time.day(in: timeZone) == day } == item
    }
}
