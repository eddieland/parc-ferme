import SwiftUI
import WidgetKit

/// The theme's field colour and pattern, for the back of a widget or card.
///
/// A wide card has the pattern on the right. A square one has it at the bottom, so that text at the top stays readable.
/// For the weekend it is only behind the header, and gone where the rows start.
public struct ThemeBackground: View {
    let theme: Theme
    let isForWeekend: Bool

    /// Where the rows of the weekend start, from the top of the widget.
    private static let headerHeight = 104.0

    @Environment(\.dynamicTypeSize) private var textSize

    public init(theme: Theme, isForWeekend: Bool = false) {
        self.theme = theme
        self.isForWeekend = isForWeekend
    }

    public var body: some View {
        Canvas { context, size in
            // Very large text covers the whole card, and would not be readable on a pattern.
            guard let pattern = theme.pattern, !textSize.isAccessibilitySize else { return }
            var area = size
            if isForWeekend {
                // As in a wide card, but a little smaller, so that it starts to the right of the text.
                area.width = size.width * 0.88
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

/// The car under its sheet, in the theme's colour. The car stays in the same place at every stage.
public struct ThemeCar: View {
    let theme: Theme
    let stage: CoverStage

    public init(theme: Theme, stage: CoverStage = .halo) {
        self.theme = theme
        self.stage = stage
    }

    public var body: some View {
        if let image = theme.carImage(stage) {
            Image(decorative: image, scale: 1)
                .resizable()
                // Keeps the drawing's light and shade when the Home Screen is tinted or clear.
                .widgetAccentedRenderingMode(.desaturated)
                .scaledToFit()
        }
    }
}
