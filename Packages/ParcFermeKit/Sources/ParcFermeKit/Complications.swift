import SwiftUI
import WidgetKit

// The complications of the watch app. The tests draw them on the Mac too, all but the labels along the dial and the
// corner.

/// The shapes of a watch complication. `WidgetFamily` has the corner only on watchOS.
public enum ComplicationShape: CaseIterable, Sendable {
    case circular, corner, rectangular, inline
}

/// The colours of a complication where the face lets it have some. Elsewhere the system tints everything itself.
public struct ComplicationColors: Equatable, Sendable {
    let text: Color
    let accent: Color

    /// Nil where the face has one tint for everything: the system then uses `widgetAccentable()`.
    ///
    /// In the Smart Stack a complication has the theme's field behind it. On a face it has none, so the text is on
    /// black, and the theme's tint for dark mode is made for that.
    public init?(theme: Theme, isFullColor: Bool, hasBackground: Bool) {
        guard isFullColor else { return nil }
        text = hasBackground ? theme.text : .primary
        accent = hasBackground ? theme.accent : theme.tint(for: .dark)
    }
}

extension View {
    /// In this colour, or without one in that of what is around it.
    @ViewBuilder func accented(_ color: Color?) -> some View {
        if let color { foregroundStyle(color) } else { self }
    }
}

extension View {
    /// Bends the content along the corner of the screen, with a label on the curve inside it. Only a watch has that.
    func inCorner(@ViewBuilder label: () -> some View) -> some View {
        #if os(watchOS)
            widgetCurvesContent().widgetLabel(label: label)
        #else
            self
        #endif
    }

    /// Adds a label along the dial, for which the top of the Infograph face has room. Other places leave it out.
    fileprivate func alongDial(@ViewBuilder label: () -> some View) -> some View {
        #if os(watchOS)
            widgetLabel(label: label)
        #else
            self
        #endif
    }
}

/// The next session on a watch.
public struct NextSessionComplication: View {
    let outlook: SessionOutlook
    let shape: ComplicationShape
    let colors: ComplicationColors?

    public init(outlook: SessionOutlook, shape: ComplicationShape, colors: ComplicationColors?) {
        self.outlook = outlook
        self.shape = shape
        self.colors = colors
    }

    public var body: some View {
        switch shape {
        case .circular: CircularComplication(outlook: outlook, accent: colors?.accent)
        case .corner: CornerComplication(outlook: outlook, accent: colors?.accent)
        case .rectangular:
            FittedToWatch { NextSessionRectangular(outlook: outlook, accent: colors?.accent, scale: $0) }
                .accented(colors?.text)
        case .inline: InlineComplication(outlook: outlook)
        }
    }
}

/// The standings on a watch, in the one shape that has room for a table.
public struct StandingsComplication: View {
    let outlook: StandingsOutlook
    let colors: ComplicationColors?

    public init(outlook: StandingsOutlook, colors: ComplicationColors?) {
        self.outlook = outlook
        self.colors = colors
    }

    public var body: some View {
        FittedToWatch { StandingsRectangular(outlook: outlook, accent: colors?.accent, scale: $0) }
            .accented(colors?.text)
    }
}

/// The wide shape is 57 points high on the smallest watch, which the Lock Screen's sizes just fill. A larger watch gets
/// larger type.
struct FittedToWatch<Content: View>: View {
    @ViewBuilder let content: (_ scale: Double) -> Content

    var body: some View {
        GeometryReader { area in
            content(min(max(area.size.height / 57, 1), 1.2))
                .frame(maxHeight: .infinity)
        }
    }
}

/// 42 points on the smallest watch, against 72 on a Lock Screen: room for two lines, so the countdown has one unit.
private struct CircularComplication: View {
    let outlook: SessionOutlook
    let accent: Color?

    var body: some View {
        GeometryReader { area in
            let scale = min(area.size.width, area.size.height) / 42
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2 * scale) {
                    if let session = outlook.session {
                        Text(session.session.kind.shortName)
                            .font(.system(size: 12 * scale, weight: .semibold))
                            .minimumScaleFactor(1)
                            .accessibilityLabel(outlook.spokenTitle)
                        outlook.briefHeadline
                            .font(.system(size: 17 * scale, weight: .bold))
                            .monospacedDigit()
                            .textVariant(.sizeDependent)
                            // Live text fills the width, so "3d" would start at the edge of the circle.
                            .multilineTextAlignment(.center)
                            .accented(accent)
                            .widgetAccentable()
                            .padding(.horizontal, 3 * scale)
                    } else {
                        SeasonOverSymbol(outlook: outlook, accent: accent)
                            .font(.system(size: 18 * scale))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
        .alongDial {
            if let race = outlook.session?.race { Text(race.shortName).accessibilityLabel(race.name) }
        }
    }
}

/// The session along the corner of the screen, and the countdown on the longer curve inside it.
///
/// Not the other way round: text that the system keeps up to date does not bend along the corner, and has only 32
/// points there.
private struct CornerComplication: View {
    let outlook: SessionOutlook
    let accent: Color?

    var body: some View {
        if let session = outlook.session {
            Text(session.session.kind.shortName)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .accessibilityLabel(outlook.spokenTitle)
                .widgetAccentable()
                .inCorner { outlook.curvedHeadline.foregroundStyle(accent ?? .primary) }
        } else {
            SeasonOverSymbol(outlook: outlook, accent: accent)
                .font(.title2)
                .inCorner { Text(outlook.title) }
        }
    }
}

/// One line, which many faces bend around the dial. It has the short name, because there is no room for "Sprint
/// Qualifying" and a countdown.
private struct InlineComplication: View {
    let outlook: SessionOutlook

    var body: some View {
        if let session = outlook.session {
            let name = session.session.kind.shortName
            if outlook.countdown == nil {
                Text("\(name): \(outlook.curvedHeadline)").accessibilityLabel(
                    "\(outlook.spokenTitle): \(outlook.curvedHeadline)")
            } else {
                Text("\(name) in \(outlook.curvedHeadline)").accessibilityLabel(
                    "\(outlook.spokenTitle) in \(outlook.curvedHeadline)")
            }
        } else {
            Text(outlook.title)
        }
    }
}

private struct SeasonOverSymbol: View {
    let outlook: SessionOutlook
    let accent: Color?

    var body: some View {
        Image(systemName: "flag.checkered")
            .accented(accent)
            .widgetAccentable()
            .accessibilityLabel(outlook.title)
    }
}
