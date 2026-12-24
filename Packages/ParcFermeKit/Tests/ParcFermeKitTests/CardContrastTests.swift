import SwiftUI
import Testing

@testable import ParcFermeKit

/// Draws the widgets and looks at the pixels behind their letters: a pattern may be there.
@MainActor
struct CardContrastTests {
    private static let weekend = Race.sample(
        "Emilia-Romagna Grand Prix", circuit: "long",
        times: [
            .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
            .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
        ])

    /// On the smallest and the largest iPhone.
    nonisolated private static let sizes: [(size: NextSessionCard.Size, area: CGSize)] = [
        (.small, CGSize(width: 148, height: 148)), (.small, CGSize(width: 170, height: 170)),
        (.medium, CGSize(width: 321, height: 148)), (.medium, CGSize(width: 364, height: 170)),
        (.large, CGSize(width: 321, height: 324)), (.large, CGSize(width: 364, height: 382)),
    ]

    @Test(arguments: Theme.all, sizes)
    func textIsReadableOnThePattern(theme: Theme, card: (size: NextSessionCard.Size, area: CGSize)) throws {
        let outlook = SessionOutlook(
            now: date("2030-05-03T14:10:00Z"), timeZone: .gmt,
            content: .underWay(
                NextSession(
                    race: Self.weekend, session: Self.weekend.sessions[1], until: date("2030-05-03T14:45:00Z"))))
        func pixels(_ drawn: Theme) throws -> [Pixel] {
            try self.pixels(
                of: NextSessionCard(outlook: outlook, theme: drawn, size: card.size)
                    .padding(16)
                    .frame(width: card.area.width, height: card.area.height)
                    .background { ThemeBackground(theme: theme, isForWeekend: card.size == .large) })
        }
        var found = 0
        // One at a time: the filled row is in the accent's colour too, and must not go with the text.
        for (color, bare) in [
            (theme.text, theme.with(text: .clear, accent: theme.accent)),
            (theme.accent, theme.with(text: theme.text, accent: .clear)),
        ] {
            let expected = color.resolve(in: EnvironmentValues())
            // Only the pixels that a letter fills: its edges are a mix.
            let behind = try zip(pixels(theme), pixels(bare)).filter { $0 != $1 && isClose($0, to: expected) }.map(\.1)
            found += behind.count
            for pixel in Set(behind) { #expect(contrast(luminance(expected), luminance(pixel)) >= 4.5) }
        }
        #expect(found > 200)
    }

    private typealias Pixel = SIMD4<UInt8>

    private func pixels(of view: some View) throws -> [Pixel] {
        let image = try #require(ImageRenderer(content: view).cgImage)
        let (width, height) = (image.width, image.height)
        let context = try #require(
            unsafe CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = try unsafe #require(unsafe context.data).assumingMemoryBound(to: Pixel.self)
        return (0..<width * height).map { unsafe bytes[$0] }
    }

    private func isClose(_ pixel: Pixel, to color: Color.Resolved) -> Bool {
        zip([pixel.x, pixel.y, pixel.z], [color.red, color.green, color.blue])
            .allSatisfy { abs(Float($0) - $1 * 255) <= 2 }
    }

    private func luminance(_ pixel: Pixel) -> Float {
        luminance(
            Color.Resolved(red: Float(pixel.x) / 255, green: Float(pixel.y) / 255, blue: Float(pixel.z) / 255))
    }

    private func luminance(_ color: Color.Resolved) -> Float {
        0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
    }

    private func contrast(_ a: Float, _ b: Float) -> Float { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
}

extension Theme {
    fileprivate func with(text: Color, accent: Color) -> Theme {
        Theme(
            id: id, name: name, emoji: emoji, car: car, ground: ground, field: field, text: text, accent: accent,
            pattern: pattern, patternColor: patternColor, lightTint: lightTint, darkTint: darkTint)
    }
}
