import SwiftUI
import WidgetKit

/// The two shapes of a widget with room for a table.
public enum TableSize: Sendable { case medium, large }

/// What the season calendar widgets show, without the background.
public struct CalendarCard: View {
    let outlook: SeasonOutlook
    let theme: Theme
    let size: TableSize
    let hasBackground: Bool

    @Environment(\.dynamicTypeSize) private var textSize

    /// `hasBackground` is as in `NextSessionCard`.
    public init(outlook: SeasonOutlook, theme: Theme, size: TableSize, hasBackground: Bool = true) {
        self.outlook = outlook
        self.theme = theme
        self.size = size
        self.hasBackground = hasBackground
    }

    public var body: some View {
        if let race = outlook.race {
            let others = outlook.races.filter { $0.id != race.id }
            VStack(alignment: .leading, spacing: size == .large ? 6 : 3) {
                Link(destination: race.link) { heading(race) }
                // As many as fit: that depends on the iPhone and on the text size.
                ViewThatFits(in: .vertical) {
                    ForEach((0...mostRows).reversed(), id: \.self) { count in
                        rows(others.prefix(count))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .lineLimit(1)
            .foregroundStyle(text)
            // A widget cannot grow with its text, so very large text stops where a race's name still fits its line.
            .dynamicTypeSize(...(isLargeText ? DynamicTypeSize.accessibility2 : .xxLarge))
            .environment(\.timeZone, outlook.next.timeZone)
        } else {
            NextSessionCard(
                outlook: outlook.next, theme: theme, size: size == .large ? .small : .medium,
                hasBackground: hasBackground)
        }
    }

    private var text: Color { hasBackground ? theme.text : .primary }

    private var mostRows: Int {
        switch size {
        // More would be too low to tap.
        case .medium: 4
        case .large: 12
        }
    }

    // MARK: The next race

    private func heading(_ race: Race) -> some View {
        Group {
            if isLargeText {
                VStack(alignment: .leading, spacing: 0) {
                    headingName(race)
                    headingCountdown
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // The name matters most: without room for all, the least important goes first.
                ViewThatFits(in: .horizontal) {
                    wideHeading(race, hasFlag: true, hasSprintMark: race.isSprintWeekend, hasTitle: true)
                    wideHeading(race, hasFlag: false, hasSprintMark: race.isSprintWeekend, hasTitle: true)
                    wideHeading(race, hasFlag: false, hasSprintMark: race.isSprintWeekend, hasTitle: false)
                    wideHeading(race, hasFlag: false, hasSprintMark: false, hasTitle: false)
                }
            }
        }
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 10)
        .padding(.vertical, size == .large ? 8 : 5)
        .foregroundStyle(hasBackground ? theme.field : .primary)
        .background { AccentFill(theme: theme, hasBackground: hasBackground) }
        // Into the margins, so that the text lines up with the rows.
        .padding(.horizontal, -10)
        .padding(.top, -6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headingDescription(race))
        .accessibilityAddTraits(.isLink)
    }

    private func wideHeading(_ race: Race, hasFlag: Bool, hasSprintMark: Bool, hasTitle: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    headingName(race)
                    if hasFlag { CountryFlag(race.country) }
                    if hasSprintMark { SprintMark() }
                }
                let dates = race.dateText(in: outlook.next.timeZone)
                ViewThatFits(in: .horizontal) {
                    Text("\(dates) · \(race.place ?? race.country)")
                    Text(dates)
                }
                .font(size == .large ? .subheadline : .footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                headingCountdown
                if hasTitle {
                    Text(outlook.next.title)
                        .font(size == .large ? .subheadline : .footnote)
                }
            }
        }
    }

    private func headingName(_ race: Race) -> some View {
        Text(race.shortName).font(headingFont)
    }

    @ViewBuilder private var headingCountdown: some View {
        let next = outlook.next
        if let countdown = next.countdown {
            // A widget gives live text far more width than it needs, so a plain copy takes its place in the layout.
            Text(countdown.longestShortText(from: next.now, in: next.timeZone))
                .font(headingFont)
                .monospacedDigit()
                .hidden()
                .overlay(alignment: isLargeText ? .leading : .trailing) {
                    next.headline(short: true)
                        .font(headingFont)
                        .monospacedDigit()
                        .multilineTextAlignment(isLargeText ? .leading : .trailing)
                        .painted(hasBackground ? theme.field : .primary)
                }
        } else {
            // "Not confirmed" is longer than any countdown.
            next.headline(short: next.isUnderWay).font(next.isUnderWay ? headingFont : .subheadline.bold())
        }
    }

    private func headingDescription(_ race: Race) -> Text {
        Text("\(description(race)). \(Text(outlook.next.title)): \(outlook.next.headline)")
    }

    private var headingFont: Font { size == .large && !isLargeText ? .title2.bold() : .headline }

    // MARK: The races after it

    private func rows(_ races: ArraySlice<Race>) -> some View {
        VStack(spacing: 0) {
            ForEach(races) { race in
                Link(destination: race.link) {
                    row(race)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .opacity(race.status == .cancelled ? Theme.quietOpacity : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(description(race))
                .accessibilityAddTraits(.isLink)
            }
        }
        .font(size == .large ? .body : .subheadline)
        .padding(.bottom, -6)
    }

    private func line(_ race: Race, date: Text?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            name(race).minimumScaleFactor(0.8)
            mark(race)
            Spacer(minLength: 0)
            date.layoutPriority(1)
        }
    }

    @ViewBuilder
    private func row(_ race: Race) -> some View {
        let date = Text(race.dateText(in: outlook.next.timeZone)).monospacedDigit()
        if isLargeText {
            VStack(alignment: .leading, spacing: 0) {
                name(race)
                HStack(spacing: 6) {
                    date
                    mark(race)
                }
                .font(.footnote)
            }
            .minimumScaleFactor(0.7)
        } else {
            // Beside "Not confirmed" the longest names need smaller type on the smallest iPhone. The dates go last.
            ViewThatFits(in: .horizontal) {
                line(race, date: date)
                if race.statusText != nil {
                    line(race, date: date).font(.footnote)
                    line(race, date: nil)
                }
            }
            .padding(.vertical, size == .large ? 2.5 : 1)
        }
    }

    private func name(_ race: Race) -> some View {
        Text(race.shortName)
            .fontWeight(.semibold)
            .strikethrough(race.status == .cancelled)
    }

    @ViewBuilder
    private func mark(_ race: Race) -> some View {
        if let status = race.statusText {
            Text(status).font(.footnote).fixedSize()
        } else if race.isSprintWeekend {
            SprintMark()
                .foregroundStyle(hasBackground ? theme.accent : .primary)
                .widgetAccentable()
        }
    }

    /// Large enough for a line of its own for each race's date. The medium widget has no room for that.
    private var isLargeText: Bool { size == .large && textSize.isAccessibilitySize }

    private func description(_ race: Race) -> Text {
        let text = Text("\(race.spokenName(withPlace: false)), \(race.dateText(in: outlook.next.timeZone))")
        if let status = race.statusText { return Text("\(text), \(status)") }
        return race.isSprintWeekend ? Text("\(text), Sprint weekend") : text
    }
}

/// Says that a weekend has a Sprint.
struct SprintMark: View {
    var body: some View {
        Text("Sprint")
            .font(.footnote.weight(.semibold))
            .fixedSize()
            .accessibilityLabel("Sprint weekend")
    }
}
