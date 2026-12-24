import SwiftUI
import Testing

// To see what is behind the text of a drawn view.

typealias Pixel = SIMD4<UInt8>

@MainActor
func pixels(of view: some View) throws -> [Pixel] {
    let renderer = ImageRenderer(content: view)
    let image = try #require(renderer.cgImage)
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

/// Whether a text in this view does not fit. One that is cut off loses another part when its start goes instead of its
/// end.
@MainActor
func isTruncated(_ view: some View, in area: CGSize) throws -> Bool {
    // A second can pass between the two drawings, but not each time.
    for _ in 0..<3 {
        func draw(_ mode: Text.TruncationMode) throws -> [Pixel] {
            try pixels(of: view.truncationMode(mode).frame(width: area.width, height: area.height))
        }
        if try draw(.head) == draw(.tail) { return false }
    }
    return true
}

/// The height of the lowest line of text in this view, after shrinking. Compare it with `lineHeight(of:)`: the system
/// rounds both, so a size less than a point too small can pass.
@MainActor
func lowestLine(of view: some View, in area: CGSize) throws -> CGFloat? {
    let ruler = LineRuler()
    _ = try pixels(of: view.textRenderer(ruler).frame(width: area.width, height: area.height))
    return ruler.heights.all.min()
}

@MainActor
func lineHeight(of size: CGFloat) throws -> CGFloat {
    let text = Text(verbatim: "Ag").font(.system(size: size))
    return try #require(try lowestLine(of: text, in: CGSize(width: 100, height: 100)))
}

private struct LineRuler: TextRenderer {
    @MainActor final class Heights {
        var all: [CGFloat] = []
    }

    let heights = Heights()

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let bounds = line.typographicBounds
            MainActor.assumeIsolated { heights.all.append(bounds.ascent + bounds.descent) }
            context.draw(line)
        }
    }
}

func isClose(_ pixel: Pixel, to color: Color.Resolved) -> Bool {
    zip([pixel.x, pixel.y, pixel.z], [color.red, color.green, color.blue])
        .allSatisfy { abs(Float($0) - $1 * 255) <= 2 }
}

func luminance(_ pixel: Pixel) -> Float {
    luminance(
        Color.Resolved(red: Float(pixel.x) / 255, green: Float(pixel.y) / 255, blue: Float(pixel.z) / 255))
}

func luminance(_ color: Color.Resolved) -> Float {
    0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
}

func contrast(_ a: Float, _ b: Float) -> Float { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
