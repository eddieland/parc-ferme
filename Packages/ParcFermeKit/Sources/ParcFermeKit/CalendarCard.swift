import SwiftUI
import WidgetKit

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
            VStack(alignment: .leading, spacing: size == .large ? 8 : 5) {
                Link(destination: race.link) { heading(race) }
                // As many as fit: that depends on the iPhone and on the text size.
                ViewThatFits(in: .vertical) {
                    ForEach((0...mostRows).reversed(), id: \.self) { count in
                        table(others.prefix(count))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(hasBackground ? theme.text : .primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // A widget cannot grow with its text, so very large text stops where a race's name still fits its line.
            .dynamicTypeSize(...(isLargeText ? DynamicTypeSize.accessibility2 : .xxLarge))
        } else {
            NextSessionCard(
                outlook: outlook.next, theme: theme, size: size == .large ? .small : .medium,
                hasBackground: hasBackground)
        }
    }

    private var mostRows: Int {
        switch size {
        case .medium: 6
        case .large: 14
        }
    }

    private func heading(_ race: Race) -> some View {
        // Very large text has no room for the countdown beside the name.
        let layout =
            isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(race.shortName)
                        .font(size == .large && !isLargeText ? .title2.bold() : .headline)
                        .accessibilityLabel(race.name)
                    if race.isSprintWeekend, !isLargeText { SprintMark() }
                }
                .foregroundStyle(hasBackground ? theme.accent : .primary)
                .widgetAccentable()
                if !isLargeText {
                    Text("\(race.dateText(in: outlook.next.timeZone)) · \(race.place ?? race.country)")
                        .font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                outlook.next.headline(short: outlook.next.countdown != nil)
                    .font(headlineFont)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                if !isLargeText {
                    Text(outlook.next.title)
                        .font(.footnote)
                }
            }
            // Words such as "Not confirmed" leave the room to the name.
            .layoutPriority(outlook.next.countdown == nil ? 0 : 1)
        }
        .accessibilityElement(children: .combine)
    }

    /// Words such as "Not confirmed" are longer than a countdown.
    private var headlineFont: Font {
        if isLargeText || outlook.next.countdown == nil { return .subheadline.bold() }
        return size == .large ? .title3.bold() : .headline
    }

    @ViewBuilder
    private func table(_ races: ArraySlice<Race>) -> some View {
        if isLargeText {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(races) { race in
                    line(race) {
                        VStack(alignment: .leading, spacing: 0) {
                            link(race) { name(race) }
                            link(race) {
                                HStack(spacing: 6) {
                                    Text(race.dateText(in: outlook.next.timeZone))
                                    mark(race)
                                }
                            }
                        }
                    }
                }
            }
            .font(.footnote)
        } else {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: size == .large ? 6 : 3) {
                ForEach(races) { race in
                    line(race) {
                        // A link around a whole row would take it out of the grid.
                        GridRow {
                            link(race) { Text(race.dateText(in: outlook.next.timeZone)).monospacedDigit() }
                            link(race) { name(race).frame(maxWidth: .infinity, alignment: .leading) }
                            link(race) { mark(race) }
                                .gridColumnAlignment(.trailing)
                        }
                    }
                }
            }
            .font(size == .large ? .subheadline : .footnote)
        }
    }

    private func line(_ race: Race, @ViewBuilder content: () -> some View) -> some View {
        content()
            .opacity(race.status == .cancelled ? Theme.quietOpacity : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(description(race))
            .accessibilityAddTraits(.isLink)
    }

    private func name(_ race: Race) -> some View {
        Text(race.shortName)
            .fontWeight(.semibold)
            .strikethrough(race.status == .cancelled)
    }

    @ViewBuilder
    private func mark(_ race: Race) -> some View {
        if let status = race.statusText {
            Text(status).font(.caption)
        } else if race.isSprintWeekend {
            SprintMark()
        }
    }

    /// Large enough for a line of its own for each race's date. The medium widget has no room for that.
    private var isLargeText: Bool { size == .large && textSize.isAccessibilitySize }

    private func link(_ race: Race, @ViewBuilder label: () -> some View) -> some View {
        Link(destination: race.link, label: label)
    }

    private func description(_ race: Race) -> Text {
        let text = Text("\(race.name), \(race.dateText(in: outlook.next.timeZone))")
        if let status = race.statusText { return Text("\(text), \(status)") }
        return race.isSprintWeekend ? Text("\(text), Sprint weekend") : text
    }
}

/// Says that a weekend has a Sprint.
struct SprintMark: View {
    var body: some View {
        Text("Sprint")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay { Capsule().strokeBorder(lineWidth: 1).opacity(0.6) }
            .fixedSize()
            .accessibilityLabel("Sprint weekend")
    }
}
