import SwiftUI
import WidgetKit

/// The theme's field colour and pattern, for the back of a widget or card.
///
/// A wide card has the pattern on the right. A square one has it at the bottom, so that text at the top stays readable.
/// For the weekend it is only behind the header, and gone where the rows start.
public struct ThemeBackground: View {
    let theme: Theme
    let isForWeekend: Bool
    let hasCar: Bool
    let largestText: DynamicTypeSize

    /// Where the rows of the weekend start, from the top of the widget.
    private static let headerHeight = 114.0

    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - theme: the theme to show.
    ///   - isForWeekend: true under the large next-session widget.
    ///   - hasCar: true under a `NextSessionCard`, which draws a disc itself, behind its car.
    ///   - largestText: the largest text that leaves room for the pattern.
    public init(
        theme: Theme, isForWeekend: Bool = false, hasCar: Bool = false, largestText: DynamicTypeSize = .xxxLarge
    ) {
        self.theme = theme
        self.isForWeekend = isForWeekend
        self.hasCar = hasCar
        self.largestText = largestText
    }

    public var body: some View {
        Canvas { context, size in
            // Larger text covers the whole card, and would not be readable on a pattern.
            guard let pattern = theme.pattern, textSize <= largestText, !(hasCar && pattern == .sun) else {
                return
            }
            var area = size
            if isForWeekend {
                // As in a wide card, but a little smaller, so that it starts to the right of the text.
                area.width = size.width * 0.84
                area.height = area.width * ThemePattern.size.height / ThemePattern.size.width
                fade(&context, size: size, from: (.black, Self.headerHeight * 0.8), to: (.clear, Self.headerHeight))
            } else if size.width < size.height * 1.5 {
                fade(&context, size: size, from: (.clear, size.height * 0.6), to: (.black, size.height * 0.95))
            }
            // Fill the space, keeping the right edge and the middle of the pattern in view.
            let scale = max(area.width / ThemePattern.size.width, area.height / ThemePattern.size.height)
            context.translateBy(
                x: size.width - ThemePattern.size.width * scale,
                y: (area.height - ThemePattern.size.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.opacity = pattern.opacity
            context.fill(pattern.path, with: .color(theme.patternColor))
            if let accentPath = pattern.accentPath { context.fill(accentPath, with: .color(theme.accent)) }
        }
        .background(theme.field)
        .accessibilityHidden(true)
    }

    /// Shows what is drawn next only where the mask is black, with a soft edge between two heights.
    private func fade(
        _ context: inout GraphicsContext, size: CGSize, from: (color: Color, y: Double), to: (color: Color, y: Double)
    ) {
        context.clipToLayer { mask in
            mask.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(colors: [from.color, to.color]), startPoint: CGPoint(x: 0, y: from.y),
                    endPoint: CGPoint(x: 0, y: to.y)))
        }
    }
}

extension View {
    /// A soft, tight shadow in a shade of the theme's field, for text that can lie on its pattern. It parts a letter
    /// from a stripe behind it, and does not replace the contrast.
    ///
    /// Nil where the system removes the background: a shadow would be a smudge there.
    func liftedOffPattern(of theme: Theme?) -> some View {
        shadow(color: theme?.lift ?? .clear, radius: theme == nil ? 0 : 1.5, y: 0.5)
    }
}

extension View {
    /// Colours live text, such as a countdown, in a widget: it paints the shape of the letters.
    ///
    /// The system sometimes draws `Text(.currentDate, format:)` in black there, whatever its `foregroundStyle`, and
    /// goes on until the process that draws the widgets ends.
    func painted(_ color: Color) -> some View {
        foregroundStyle(color)
            .overlay { color.blendMode(.sourceAtop) }
            .compositingGroup()
    }
}

/// The car under its sheet, in the theme's colour. What is drawn, without its shadow, is in the middle at every stage.
public struct ThemeCar: View {
    let theme: Theme
    let stage: CoverStage

    public init(theme: Theme, stage: CoverStage = .halo) {
        self.theme = theme
        self.stage = stage
    }

    public var body: some View {
        if let image = theme.carImage(stage) {
            GeometryReader { frame in
                Image(decorative: image, scale: 1)
                    .resizable()
                    // Keeps the drawing's light and shade when the Home Screen is tinted or clear.
                    .widgetAccentedRenderingMode(.desaturated)
                    .offset(
                        x: (0.5 - stage.middle.x) * frame.size.width, y: (0.5 - stage.middle.y) * frame.size.height)
            }
            .aspectRatio(CGFloat(image.width) / CGFloat(image.height), contentMode: .fit)
        }
    }
}

/// The car in a square, and behind it the disc of a theme that has one. One view draws both, so that they share their
/// middle.
///
/// Both reach out of the square, into the margins of the widget. In a corner, or as high as the widget, the disc then
/// has the same margin on each side.
struct CarOnDisc: View {
    let theme: Theme
    let stage: CoverStage
    let hasBackground: Bool

    /// How far the disc goes past the square.
    static let reach = 8.0

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { ThemeCar(theme: theme, stage: stage).padding(-4) }
            .background {
                if hasBackground, let disc = theme.disc { Circle().fill(disc).padding(-Self.reach) }
            }
    }
}

/// The disc behind a car that has text right above it, for the background of that car. There is no room for all of it,
/// so it rises: it fades out below the text, and goes past the widget's edges.
struct RisingDisc: View {
    let color: Color

    var body: some View {
        GeometryReader { car in
            // The whole car is on it, also where little text leaves the car much room.
            let diameter = max(124, car.size.width * 1.1)
            let top = 0.5 - car.size.height / diameter / 2
            Circle()
                .fill(color)
                .mask {
                    LinearGradient(
                        stops: [.init(color: .clear, location: top + 0.05), .init(color: .black, location: top + 0.4)],
                        startPoint: .top, endPoint: .bottom)
                }
                .frame(width: diameter, height: diameter)
                .position(x: car.size.width / 2, y: car.size.height / 2)
        }
    }
}

extension Theme {
    /// The colour of the disc behind the car, if the theme's pattern is one.
    var disc: Color? { pattern == .sun ? patternColor.opacity(ThemePattern.sun.opacity) : nil }
}

/// The car in the corner below the text, with the disc rising behind it.
struct CarBelow: View {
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

    /// The picture has room around the car, which can lie in the margins.
    func intoWidgetMargins() -> some View {
        padding(.init(top: 1, leading: 0, bottom: -10, trailing: -8))
    }
}
