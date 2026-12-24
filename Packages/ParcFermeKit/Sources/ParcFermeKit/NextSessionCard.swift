import SwiftUI

/// What the next-session widgets on the Home Screen show, without the background. The app previews the widget with it.
public struct NextSessionCard: View {
    public enum Size: Sendable { case small, medium, large }

    let outlook: SessionOutlook
    let theme: Theme
    let size: Size
    let hasBackground: Bool

    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - outlook: what to say.
    ///   - theme: the theme to show.
    ///   - size: the widget's size.
    ///   - hasBackground: false where the system removes the background, and the theme's text colours with it.
    public init(outlook: SessionOutlook, theme: Theme, size: Size = .small, hasBackground: Bool = true) {
        self.outlook = outlook
        self.theme = theme
        self.size = size
        self.hasBackground = hasBackground
    }

    public var body: some View {
        Group {
            switch size {
            case .small: small
            case .medium: medium
            case .large:
                if let race = outlook.session?.race {
                    WeekendCard(outlook: outlook, race: race, theme: theme, hasBackground: hasBackground)
                } else {
                    small
                }
            }
        }
        .foregroundStyle(hasBackground ? theme.text : .primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Where to say when the calendar was last checked.
    private enum CheckPlace {
        /// A line of its own.
        case below
        /// In place of the town.
        case besideName
    }

    @ViewBuilder private var small: some View {
        if let race = outlook.session?.race, let check = outlook.checkOfToday, !isLargeText {
            // The car goes before the check does. Only the width says whether the check fits beside the name.
            ViewThatFits(in: .horizontal) {
                VStack(spacing: 0) {
                    small(besideName: true).frame(idealWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    shortestCheck(race, check).frame(height: 0).hidden()
                }
                small(besideName: false)
            }
        } else {
            small(besideName: true)
        }
    }

    private func small(besideName: Bool) -> some View {
        // Large text needs the room more than the car does.
        ViewThatFits(in: .vertical) {
            if outlook.checkOfToday != nil { smallWithCar(check: .below) }
            if besideName { smallWithCar(check: .besideName) }
            if outlook.checkOfToday != nil { text(check: .below) }
            text(check: .besideName)
        }
    }

    private func smallWithCar(check: CheckPlace) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            text(check: check).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            CarBelow(theme: theme, stage: outlook.stage, hasBackground: hasBackground)
                .intoWidgetMargins()
        }
    }

    private var medium: some View {
        HStack(spacing: 8 + CarOnDisc.reach) {
            text(check: .below).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !isLargeText {
                CarOnDisc(theme: theme, stage: outlook.stage, hasBackground: hasBackground)
                    .layoutPriority(1)
            }
        }
    }

    private func text(check: CheckPlace) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            // Only this line has room for the flag beside every name.
            FlaggedText(Text(outlook.title), country: outlook.session?.race.country)
                .font(.headline)
            headline
                .monospacedDigit()
                .painted(hasBackground ? theme.accent : .primary)
            if let race = outlook.session?.race {
                raceName(race, check: check == .besideName ? outlook.checkOfToday : nil)
            }
            WhenText(outlook: outlook, isNarrow: size == .small && !isLargeText)
                .font(.footnote)
                .lineLimit(isLargeText && size == .small ? 2 : 1)
            if check == .below { outlook.checkOfToday?.font(.caption) }
        }
        .lineLimit(1)
        // A widget cannot grow with its text, so very large text is as large as its line allows.
        .minimumScaleFactor(isLargeText ? 0.2 : 0.6)
        .liftedOffPattern(of: hasBackground ? theme : nil)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var headline: some View {
        if isLargeText {
            outlook.headline(short: outlook.countdown != nil)
                .font(size == .small ? .title2.bold() : .title.bold())
        } else {
            outlook.headline
                .font(size == .small || outlook.countdown == nil ? .title2.bold() : .largeTitle.bold())
                // "26 hr, 12 min" where "26 hours, 12 minutes" does not fit, before the text gets smaller.
                .textVariant(.sizeDependent)
                .minimumScaleFactor(outlook.countdown == nil ? 0.55 : 0.85)
        }
    }

    @ViewBuilder private func raceName(_ race: Race, check: Text?) -> some View {
        switch size {
        case .small, .large:
            let name = race.spokenName(withPlace: true)
            smallRaceName(race, check: check)
                .accessibilityElement()
                .accessibilityLabel(check.map { Text("\(name), \($0)") } ?? Text(name))
        case .medium:
            Text(race.name)
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel(race.spokenName(withPlace: true))
            // On the day, the line with the last check takes its place.
            if outlook.checkOfToday == nil {
                Text(race.place.map { "\($0), \(race.country)" } ?? race.country)
                    .font(.footnote)
                    .accessibilityHidden(true)
            }
        }
    }

    /// With the town if there is room for it, or with the last check, which gets smaller instead.
    @ViewBuilder private func smallRaceName(_ race: Race, check: Text?) -> some View {
        let name = Text(race.shortName).fontWeight(.semibold)
        if let detail = check ?? race.place.map({ Text($0) }), !isLargeText {
            let full = Text("\(name) · \(detail)")
            ViewThatFits(in: .horizontal) {
                full.font(.subheadline)
                full.font(.footnote)
                full.font(.caption2)
                if let check { shortestCheck(race, check) }
                name.font(.subheadline)
            }
        } else {
            name.font(.subheadline)
        }
    }

    /// The name and the last check, as short as they get.
    private func shortestCheck(_ race: Race, _ check: Text) -> some View {
        let text =
            if let brief = outlook.briefCheckOfToday {
                Text("\(Text(race.name.replacing(" Grand Prix", with: "")).fontWeight(.semibold)) \(brief)")
            } else {
                Text("\(Text(race.shortName).fontWeight(.semibold)) · \(check)")
            }
        return text.font(.caption2)
    }

    private var isLargeText: Bool { textSize.isAccessibilitySize }
}
