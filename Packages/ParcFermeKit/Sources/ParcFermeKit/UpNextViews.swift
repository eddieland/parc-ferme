import SwiftUI
import WidgetKit

// What each widget, complication and screen shows: the next session, or a big race that comes before it.

/// The widgets on the Home Screen, without the background. See `NextSessionCard`.
public struct UpNextCard: View {
    let upNext: UpNext
    let theme: Theme
    let size: NextSessionCard.Size
    let hasBackground: Bool

    @Environment(\.dynamicTypeSize) private var textSize

    public init(upNext: UpNext, theme: Theme, size: NextSessionCard.Size = .small, hasBackground: Bool = true) {
        self.upNext = upNext
        self.theme = theme
        self.size = size
        self.hasBackground = hasBackground
    }

    public var body: some View {
        if let bigRace = upNext.bigRace {
            card(bigRace)
                .foregroundStyle(hasBackground ? theme.text : .primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // `Text` takes the time zone from here, not from its format.
                .environment(\.timeZone, bigRace.timeZone)
        } else {
            NextSessionCard(outlook: upNext.session, theme: theme, size: size, hasBackground: hasBackground)
        }
    }

    @ViewBuilder private func card(_ bigRace: BigRaceOutlook) -> some View {
        switch size {
        case .large:
            if let race = upNext.session.session?.race {
                WeekendCard(
                    outlook: upNext.session, race: race, theme: theme, hasBackground: hasBackground, bigRace: bigRace)
            } else {
                medium(bigRace)
            }
        case .medium: medium(bigRace)
        case .small:
            // Large text needs the room more than the car does.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    text(bigRace).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    CarBelow(theme: theme, stage: upNext.session.stage, hasBackground: hasBackground)
                }
                text(bigRace)
            }
        }
    }

    private func medium(_ bigRace: BigRaceOutlook) -> some View {
        HStack(spacing: 8 + CarOnDisc.reach) {
            text(bigRace).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                CarOnDisc(theme: theme, stage: upNext.session.stage, hasBackground: hasBackground)
                    .layoutPriority(1)
            }
        }
    }

    private func text(_ bigRace: BigRaceOutlook) -> some View {
        BigRaceText(
            bigRace: bigRace, grandPrix: upNext.session, accent: hasBackground ? theme.accent : .primary,
            headlineFont: size == .small ? .title2.bold() : .title.bold(), isWide: size != .small
        )
        .liftedOffPattern(of: hasBackground ? theme : nil)
    }
}

/// The shapes of the iPhone's Lock Screen.
public struct UpNextAccessory: View {
    public enum Shape: Sendable { case circular, rectangular, inline }

    let upNext: UpNext
    let shape: Shape

    public init(upNext: UpNext, shape: Shape) {
        self.upNext = upNext
        self.shape = shape
    }

    public var body: some View {
        if let bigRace = upNext.bigRace {
            switch shape {
            case .circular: BigRaceCircular(bigRace: bigRace)
            case .rectangular: BigRaceRectangular(bigRace: bigRace, grandPrix: upNext.session)
            case .inline: BigRaceInline(bigRace: bigRace)
            }
        } else {
            switch shape {
            case .circular: NextSessionCircular(outlook: upNext.session)
            case .rectangular: NextSessionRectangular(outlook: upNext.session)
            case .inline: NextSessionInline(outlook: upNext.session)
            }
        }
    }
}

/// The shapes of a watch.
public struct UpNextComplication: View {
    let upNext: UpNext
    let shape: ComplicationShape
    let colors: ComplicationColors?

    public init(upNext: UpNext, shape: ComplicationShape, colors: ComplicationColors?) {
        self.upNext = upNext
        self.shape = shape
        self.colors = colors
    }

    public var body: some View {
        if let bigRace = upNext.bigRace {
            switch shape {
            case .circular: BigRaceCircular(bigRace: bigRace, accent: colors?.accent)
            case .corner: BigRaceCorner(bigRace: bigRace, accent: colors?.accent)
            case .rectangular:
                FittedToWatch { scale in
                    BigRaceRectangular(
                        bigRace: bigRace, grandPrix: upNext.session, accent: colors?.accent, scale: scale)
                }
                .accented(colors?.text)
            case .inline: BigRaceInline(bigRace: bigRace, isCurved: true)
            }
        } else {
            NextSessionComplication(outlook: upNext.session, shape: shape, colors: colors)
        }
    }
}

/// The first screen of the watch app.
public struct WatchUpNext: View {
    let upNext: UpNext
    let theme: Theme

    @Environment(\.dynamicTypeSize) private var textSize

    public init(upNext: UpNext, theme: Theme) {
        self.upNext = upNext
        self.theme = theme
    }

    public var body: some View {
        if let bigRace = upNext.bigRace {
            // Large text needs the room more than the car does.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    text(bigRace).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    CarBelow(theme: theme, stage: upNext.session.stage, height: 44)
                }
                // It does not scroll, so very large text is as large as the screen allows.
                ForEach(DynamicTypeSize.allCases.filter { $0 <= textSize }.reversed(), id: \.self) { size in
                    text(bigRace)
                        .fixedSize(horizontal: false, vertical: true)
                        .dynamicTypeSize(size)
                }
            }
            .foregroundStyle(theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.timeZone, bigRace.timeZone)
        } else {
            WatchNextSession(outlook: upNext.session, theme: theme)
        }
    }

    private func text(_ bigRace: BigRaceOutlook) -> some View {
        BigRaceText(bigRace: bigRace, grandPrix: upNext.session, accent: theme.accent, headlineFont: .title3.bold())
            .liftedOffPattern(of: theme)
    }
}

/// The car in the corner below the text, with the disc rising behind it.
private struct CarBelow: View {
    let theme: Theme
    let stage: CoverStage
    var hasBackground = true
    var height = 38.0

    var body: some View {
        ThemeCar(theme: theme, stage: stage)
            .frame(minHeight: height, idealHeight: height, maxHeight: .infinity)
            .background {
                if hasBackground, let disc = theme.disc { RisingDisc(color: disc) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
