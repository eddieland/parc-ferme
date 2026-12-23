import ImageIO
import SwiftUI
import WidgetKit

/// The theme's field colour and pattern, for the back of a widget or card.
///
/// A wide card has the pattern on the right. A square one has it at the bottom, so that text at the top stays readable.
public struct ThemeBackground: View {
    let theme: Theme

    @Environment(\.dynamicTypeSize) private var textSize

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        Canvas { context, size in
            // Very large text covers the whole card, and would not be readable on a pattern.
            guard let pattern = theme.pattern, !textSize.isAccessibilitySize else { return }
            if size.width < size.height * 1.5 {
                context.clipToLayer { mask in
                    let fade = Gradient(stops: [
                        .init(color: .clear, location: 0.45), .init(color: .black, location: 0.85),
                    ])
                    mask.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .linearGradient(fade, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                }
            }
            // Fill the space, keeping the right edge and the middle of the pattern in view.
            let scale = max(size.width / ThemePattern.size.width, size.height / ThemePattern.size.height)
            context.translateBy(
                x: size.width - ThemePattern.size.width * scale,
                y: (size.height - ThemePattern.size.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.opacity = pattern.opacity
            context.fill(pattern.path, with: .color(theme.patternColor))
            if let accentPath = pattern.accentPath {
                context.fill(accentPath, with: .color(theme.accent))
            }
        }
        .background(theme.field)
        .accessibilityHidden(true)
    }
}

/// The car under its sheet, in the theme's colour.
public struct ThemeCar: View {
    let theme: Theme

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        if let image = theme.carImage {
            Image(decorative: image, scale: 1)
                .resizable()
                // Keeps the drawing's light and shade when the Home Screen is tinted or clear.
                .widgetAccentedRenderingMode(.desaturated)
                .scaledToFit()
        }
    }
}

extension Theme {
    /// Read as a file, because `Image(_:bundle:)` finds only pictures in an asset catalog, which `swift test` cannot build.
    var carImage: CGImage? {
        guard let url = Bundle.module.url(forResource: "car-\(id)", withExtension: "png"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
