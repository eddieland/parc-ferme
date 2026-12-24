import SwiftUI
import WidgetKit

// The Lock Screen shapes. A watch has the wide one too: see `NextSessionComplication`.

/// A round one: the session, the countdown and its unit.
public struct NextSessionCircular: View {
    let outlook: SessionOutlook

    public init(outlook: SessionOutlook) {
        self.outlook = outlook
    }

    public var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -3) {
                if let session = outlook.session {
                    Text(session.session.kind.shortName)
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityLabel(outlook.startTime == nil ? outlook.spokenTitle : Text(outlook.title))
                    outlook.headline(short: true)
                        .font(.system(size: 16, weight: .bold))
                        .monospacedDigit()
                        .textVariant(.sizeDependent)
                        // Without a start time below it, "79 days" has two lines, so that the number can be large.
                        .lineLimit(outlook.startTime == nil ? 2 : 1)
                        .minimumScaleFactor(0.85)
                        .multilineTextAlignment(.center)
                        .widgetAccentable()
                    outlook.startTime?
                        .font(.system(size: 11))
                        .accessibilityLabel(outlook.spokenStartTime ?? Text(verbatim: ""))
                } else {
                    Image(systemName: "flag.checkered")
                        .font(.title3)
                        .widgetAccentable()
                        .accessibilityLabel(outlook.title)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A wide one, with three lines. Its height is just enough for these sizes. The Lock Screen has its own, larger sizes
/// for text styles such as `title3`.
public struct NextSessionRectangular: View {
    let outlook: SessionOutlook
    var accent: Color?
    /// Above 1 on a large watch.
    var scale = 1.0

    public init(outlook: SessionOutlook) {
        self.outlook = outlook
    }

    init(outlook: SessionOutlook, accent: Color?, scale: Double) {
        self.outlook = outlook
        self.accent = accent
        self.scale = scale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            firstLine
                .font(.system(size: 15 * scale, weight: .semibold))
            outlook.headline
                .font(.system(size: 23 * scale, weight: .bold))
                .monospacedDigit()
                .textVariant(.sizeDependent)
                // A countdown gets shorter instead, and "No 2028 dates yet" cannot.
                .minimumScaleFactor(outlook.countdown == nil ? 0.6 : 0.85)
                .accented(accent)
                .widgetAccentable()
            WhenText(outlook: outlook)
                .font(.system(size: 14 * scale))
        }
        .lineLimit(1)
        // To 12 points, the smallest type on a watch.
        .minimumScaleFactor(0.86)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var firstLine: some View {
        if let session = outlook.session {
            ViewThatFits(in: .horizontal) {
                Text("\(outlook.title) · \(session.race.shortName)")
                let short = Text("\(session.session.kind.shortName) · \(session.race.shortName)")
                short
                short.font(.system(size: 13 * scale, weight: .semibold))
                // The name of the longest races, which shrinks the least without "GP".
                Text("\(session.session.kind.shortName) · \(session.race.nameAlone)")
                    .font(.system(size: 13 * scale, weight: .semibold))
            }
            .accessibilityElement()
            .accessibilityLabel("\(outlook.title), \(session.race.name)")
        } else {
            Text(outlook.title)
        }
    }
}

/// One line of text, beside the date on the Lock Screen.
public struct NextSessionInline: View {
    let outlook: SessionOutlook

    public init(outlook: SessionOutlook) {
        self.outlook = outlook
    }

    public var body: some View {
        if outlook.session == nil {
            Text(outlook.title)
        } else if outlook.countdown != nil {
            Text("\(outlook.title) in \(outlook.headline(short: true))")
        } else {
            // "Sprint Qualifying: Under way" is cut off at its end, so "Now". Short for "Not confirmed" is "TBC", which
            // says less.
            Text("\(outlook.title): \(outlook.headline(short: outlook.isUnderWay))")
        }
    }
}
