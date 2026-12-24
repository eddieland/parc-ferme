import SwiftUI
import WidgetKit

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

    private var small: some View {
        // Large text needs the room more than the car does.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 0) {
                text.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ThemeCar(theme: theme, stage: outlook.stage)
                    .frame(minHeight: 38, idealHeight: 38, maxHeight: .infinity)
                    .background {
                        // Rises behind the car, out of the corner, and stays clear of the text above.
                        if hasBackground, let disc = theme.disc {
                            Circle()
                                .fill(disc)
                                .frame(width: 124, height: 124)
                                .mask {
                                    LinearGradient(
                                        stops: [
                                            .init(color: .clear, location: 0.34), .init(color: .black, location: 0.7),
                                        ],
                                        startPoint: .top, endPoint: .bottom)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    // Into the margins: the picture has room around the car.
                    .padding(.init(top: 1, leading: 0, bottom: -10, trailing: -8))
            }
            text
        }
    }

    private var medium: some View {
        HStack(spacing: 8) {
            text.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !isLargeText {
                CarOnDisc(theme: theme, stage: outlook.stage, hasBackground: hasBackground)
                    .layoutPriority(1)
            }
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(outlook.title)
                .font(.headline)
            headline
                .monospacedDigit()
                .foregroundStyle(hasBackground ? theme.accent : .primary)
                .widgetAccentable()
            if let race = outlook.session?.race {
                raceName(race)
            }
            if let when = outlook.when {
                when
                    .font(.footnote)
                    .lineLimit(isLargeText && size == .small ? 2 : 1)
            }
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

    @ViewBuilder private func raceName(_ race: Race) -> some View {
        switch size {
        case .small, .large:
            smallRaceName(race)
                .accessibilityElement()
                .accessibilityLabel([race.name, race.place].compactMap(\.self).joined(separator: ", "))
        case .medium:
            Text(race.name)
                .font(.subheadline.weight(.semibold))
            Text(race.place.map { "\($0), \(race.country)" } ?? race.country)
                .font(.footnote)
        }
    }

    /// With the town if there is room for it.
    @ViewBuilder private func smallRaceName(_ race: Race) -> some View {
        let name = Text(race.shortName).fontWeight(.semibold)
        if let place = race.place, !isLargeText {
            let full = Text("\(name) · \(place)")
            ViewThatFits(in: .horizontal) {
                full.font(.subheadline)
                full.font(.footnote)
                full.font(.caption2)
                name.font(.subheadline)
            }
        } else {
            name.font(.subheadline)
        }
    }

    private var isLargeText: Bool { textSize.isAccessibilitySize }
}
