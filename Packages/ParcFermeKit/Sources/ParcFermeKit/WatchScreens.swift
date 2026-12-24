import SwiftUI

// What is on the screens of the watch app. The lists around the rows are in the app: a test cannot draw a list.

/// The next session, its countdown and the car, as in the small widget on the iPhone.
///
/// In Always On it is on black, because a field of colour would light the whole screen, and dimmed text on a dimmed
/// field is hard to read. `WatchNextSessionBackground` goes behind it.
public struct WatchNextSession: View {
    /// The usual size on a large watch. Above it, the text needs the whole screen.
    static let largestTextOnPattern = DynamicTypeSize.xLarge

    let outlook: SessionOutlook
    let theme: Theme

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.isLuminanceReduced) private var isDimmed

    public init(outlook: SessionOutlook, theme: Theme) {
        self.outlook = outlook
        self.theme = theme
    }

    public var body: some View {
        // Large text needs the room more than the car does.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 0) {
                text.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                CarBelow(theme: theme, stage: outlook.stage, hasBackground: !isDimmed, height: 44)
            }
            // It does not scroll, so very large text is as large as the screen allows.
            ForEach(DynamicTypeSize.allCases.filter { $0 <= textSize }.reversed(), id: \.self) { size in
                text
                    .fixedSize(horizontal: false, vertical: true)
                    .dynamicTypeSize(size)
            }
        }
        .foregroundStyle(isDimmed ? .primary : theme.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // `Text` takes the time zone from here, not from its format.
        .environment(\.timeZone, outlook.timeZone)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(outlook.title)
                .font(.headline)
                .lineLimit(textSize.mostLines)
            outlook.headline
                // On the text itself: live text keeps a colour from around it when that one changes.
                .foregroundStyle(isDimmed ? theme.tint(for: .dark) : theme.accent)
                .font(outlook.countdown == nil ? .title3.bold() : .title.bold())
                .monospacedDigit()
                // "23h 47m" where "23 hr, 47 min" does not fit, before the text gets smaller.
                .textVariant(.sizeDependent)
                .lineLimit(outlook.countdown == nil ? textSize.mostLines : 1)
            if let race = outlook.session?.race {
                Text(race.shortName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(textSize.mostLines)
                    .accessibilityLabel(race.spokenName(withPlace: true))
            }
            Group {
                WhenText(outlook: outlook).font(.footnote)
                outlook.checkOfToday?.font(.caption2)
            }
            .lineLimit(textSize.mostLines)
            .minimumScaleFactor(textSize.smallestFootnote)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .liftedOffPattern(of: isDimmed ? nil : theme)
        .accessibilityElement(children: .combine)
    }
}

public struct WatchNextSessionBackground: View {
    let theme: Theme

    @Environment(\.isLuminanceReduced) private var isDimmed

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        if isDimmed {
            // swiftlint:disable:next literal_color - the screen's own black, whose pixels are off
            Color.black
        } else {
            ThemeBackground(theme: theme, hasCar: true, largestText: WatchNextSession.largestTextOnPattern)
        }
    }
}

/// One session of the weekend: its name, and below it when it starts and where it stands.
public struct WatchSessionRow: View {
    let item: ScheduledSession
    let timeZone: TimeZone

    @Environment(\.dynamicTypeSize) private var textSize

    public init(item: ScheduledSession, timeZone: TimeZone) {
        self.item = item
        self.timeZone = timeZone
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.session.kind.name)
                .font(.headline)
            // Next to each other as long as there is room, also in the usual size of a large watch.
            let layout =
                textSize > .xLarge ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                item.timeText(in: timeZone, isCompact: true)
                    .monospacedDigit()
                if let stateText {
                    Text(stateText)
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                }
            }
            // The day above is that of the morning after.
            if let night {
                Text(night)
                    .font(.footnote)
                    .minimumScaleFactor(textSize.smallestFootnote)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(textSize.mostLines)
        .minimumScaleFactor(0.75)
        .foregroundStyle(item.state == .over ? .secondary : .primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(night.map { Text("\(description), \($0)") } ?? description)
    }

    private var description: Text { item.description(in: timeZone) }
    private var night: String? { item.session.time.start?.nightName(in: timeZone) }

    private var stateText: LocalizedStringResource? {
        switch item.state {
        case .underWay: "Under way"
        case .next: "Next"
        case .over, .later: nil
        }
    }
}

/// One line of a championship: the place, the name and the points. The favourite is in the theme's colour.
public struct WatchStandingsRow: View {
    let row: StandingsOutlook.Row
    let championship: Championship

    public init(row: StandingsOutlook.Row, championship: Championship) {
        self.row = row
        self.championship = championship
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            row.positionText
                .frame(minWidth: 20, alignment: .trailing)
            Group {
                if championship == .constructors, !row.plates.isEmpty {
                    // There is no room for the name as well.
                    TeamMarks(row.plates)
                        // Its letters are large enough then, and it cannot shrink as text can.
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                } else {
                    ViewThatFits(in: .horizontal) {
                        Text(row.name)
                        Text(row.name).font(.footnote)
                        // "VER" in large text, instead of a long name in small text.
                        Text(row.code)
                    }
                    .fontWeight(.semibold)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            row.pointsText
                .layoutPriority(1)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(row.isFavourite ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.description(championship))
    }
}

/// What is still covered, above the standings from before it: "Monaco GP", and below it "Under the sheet. Below:
/// 2027, round 4".
public struct WatchCoverRow: View {
    let cover: StandingsOutlook.Cover
    let label: StandingsOutlook.Label?

    @Environment(\.dynamicTypeSize) private var textSize

    public init(cover: StandingsOutlook.Cover, label: StandingsOutlook.Label?) {
        self.cover = cover
        self.label = label
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(cover.title)
                .font(.headline)
            Group {
                if let label {
                    Text("Under the sheet. Below: \(Text(label.text)).")
                } else {
                    Text(cover.explanation(hasTable: false))
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .minimumScaleFactor(textSize.smallestFootnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension SessionOutlook {
    /// What the weekend screen says when there is no race to show, such as "No 2028 dates yet".
    public var emptyText: Text { headline }
}

extension DynamicTypeSize {
    /// In large text a line takes a second row, because it may not shrink enough to fit in one.
    fileprivate var mostLines: Int { self > .xLarge ? 2 : 1 }

    /// How far a footnote shrinks to reach 12 points, the smallest type on a watch: from 13 in the usual size of a
    /// small one, and from 14 in that of a large one.
    fileprivate var smallestFootnote: Double { self > .large ? 0.86 : 0.93 }
}
