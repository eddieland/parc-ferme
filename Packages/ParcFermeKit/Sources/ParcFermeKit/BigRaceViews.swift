import SwiftUI
import WidgetKit

// A big race in every shape that otherwise shows the next session, with the same type and colours.

/// The lines of the widgets and of the watch's first screen, with the Grand Prix as the last one.
struct BigRaceText: View {
    let bigRace: BigRaceOutlook
    /// Nil where it has a place of its own.
    var grandPrix: SessionOutlook?
    let accent: Color
    var headlineFont = Font.title2.bold()
    var progressFont = Font.title2.bold()
    /// With the town and the flag.
    var isWide = false

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            BigRaceName(race: bigRace.race)
            bigRace.headline(short: textSize.isAccessibilitySize && bigRace.countdown != nil)
                // "Hour 22 of 24" is longer than a countdown, and would reach a pattern in the larger type.
                .font(bigRace.progress == nil ? headlineFont : progressFont)
                .monospacedDigit()
                // "23h 47m" where "23 hr, 47 min" does not fit, before the text gets smaller.
                .textVariant(.sizeDependent)
                .painted(accent)
            if isWide {
                ViewThatFits(in: .horizontal) {
                    Text("\(bigRace.race.locality), \(bigRace.race.country)")
                    Text(bigRace.race.locality)
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)
            }
            ViewThatFits(in: .horizontal) {
                bigRace.when
                bigRace.shortWhen
            }
            .font(isWide ? .footnote : .footnote.weight(.semibold))
            .accessibilityElement()
            .accessibilityLabel(bigRace.when)
            if let grandPrix {
                GrandPrixLine(outlook: grandPrix)
                    .font(.footnote)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(textSize.isAccessibilitySize ? 0.2 : 0.8)
        .accessibilityElement(children: .combine)
    }
}

/// The name with the flag if there is room, in smaller type if there is not, and at last the short name.
struct BigRaceName: View {
    let race: BigRace

    var body: some View {
        ViewThatFits(in: .horizontal) {
            FlaggedText(Text(race.name), country: race.country).font(.headline)
            Text(race.name).font(.headline)
            Text(race.name).font(.subheadline.weight(.semibold))
            Text(race.name).font(.footnote.weight(.semibold))
            Text(race.shortName).font(.headline)
        }
        .accessibilityElement()
        .accessibilityLabel("\(race.name), \(race.country)")
    }
}

/// The wide shape of the Lock Screen and of a watch: three lines, with the date beside the name.
struct BigRaceRectangular: View {
    let bigRace: BigRaceOutlook
    let grandPrix: SessionOutlook
    var accent: Color?
    /// Above 1 on a large watch.
    var scale = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            firstLine
                .font(.system(size: 15 * scale, weight: .semibold))
            bigRace.headline
                .font(.system(size: 23 * scale, weight: .bold))
                .monospacedDigit()
                .textVariant(.sizeDependent)
                .minimumScaleFactor(0.85)
                .accented(accent)
                .widgetAccentable()
            Group {
                if grandPrix.session == nil { bigRace.when } else { GrandPrixLine(outlook: grandPrix) }
            }
            .font(.system(size: 14 * scale))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var firstLine: some View {
        ViewThatFits(in: .horizontal) {
            let whens = bigRace.briefWhens
            if let when = whens.first { Text("\(bigRace.race.name) · \(when)") }
            ForEach(whens.indices, id: \.self) { Text("\(bigRace.race.shortName) · \(whens[$0])") }
            Text(bigRace.race.name)
            Text(bigRace.race.shortName)
        }
        .accessibilityElement()
        .accessibilityLabel("\(bigRace.race.name), \(bigRace.when)")
    }
}

/// The round shape: 72 points on the Lock Screen, and 42 to 50 on a watch.
struct BigRaceCircular: View {
    let bigRace: BigRaceOutlook
    var accent: Color?

    var body: some View {
        GeometryReader { area in
            let scale = min(area.size.width, area.size.height) / 42
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2 * scale) {
                    Text(bigRace.race.shortName)
                        .font(.system(size: 10 * scale, weight: .semibold))
                        .padding(.horizontal, 4 * scale)
                        .accessibilityLabel(bigRace.race.name)
                    bigRace.briefHeadline
                        .font(.system(size: 17 * scale, weight: .bold))
                        .monospacedDigit()
                        .textVariant(.sizeDependent)
                        // Live text fills the width.
                        .multilineTextAlignment(.center)
                        .accented(accent)
                        .widgetAccentable()
                        .padding(.horizontal, 2 * scale)
                        .accessibilityLabel(bigRace.countdown == nil ? bigRace.headline : bigRace.briefHeadline)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The name along the corner of a watch, and the countdown on the curve inside it.
struct BigRaceCorner: View {
    let bigRace: BigRaceOutlook
    let accent: Color?

    var body: some View {
        Text(bigRace.race.shortName)
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .accessibilityLabel(bigRace.race.name)
            .widgetAccentable()
            .inCorner { bigRace.curvedHeadline.foregroundStyle(accent ?? .primary) }
    }
}

/// One line of text, beside the date on the Lock Screen or around a watch's dial.
struct BigRaceInline: View {
    let bigRace: BigRaceOutlook
    /// Whether it is bent: a live countdown is not drawn there.
    var isCurved = false

    var body: some View {
        let headline = isCurved ? bigRace.curvedHeadline : bigRace.headline(short: bigRace.countdown != nil)
        if bigRace.countdown == nil {
            Text("\(bigRace.race.shortName): \(headline)")
                .accessibilityLabel("\(bigRace.race.name): \(headline)")
        } else {
            Text("\(bigRace.race.shortName) in \(headline)")
                .accessibilityLabel("\(bigRace.race.name) in \(headline)")
        }
    }
}
