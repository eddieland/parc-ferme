import ImageIO
import SwiftUI

extension Theme {
    /// The Lime picture of this stage, repainted in the theme's colour.
    func carImage(_ stage: CoverStage) -> CGImage? {
        CarImages.shared.image(stage, theme: self)
    }
}

/// Keeps the last few pictures. Each takes about 1.5 MB.
///
/// `NSCache` is safe to use from any thread.
private final class CarImages: @unchecked Sendable {
    static let shared = CarImages()

    // swiftlint:disable:next legacy_objc_type - NSCache takes only classes.
    private let cache = NSCache<NSString, CGImage>()

    private init() {
        // iOS gives a widget little memory. The app's theme screen shows every theme at once, and a widget preview.
        let isWidget = Bundle.main.bundleURL.pathExtension == "appex"
        cache.countLimit = isWidget ? CoverStage.allCases.count : Theme.all.count + 1
    }

    func image(_ stage: CoverStage, theme: Theme) -> CGImage? {
        // swiftlint:disable:next legacy_objc_type - NSCache takes only classes.
        let key = "\(theme.id)-\(stage.rawValue)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let lime = limeCar(stage), let image = theme == .lime ? lime : repaint(lime, in: theme.car)
        else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// Read as a file, because `Image(_:bundle:)` finds only pictures in an asset catalog, which `swift test` cannot build.
private func limeCar(_ stage: CoverStage) -> CGImage? {
    guard let url = Bundle.module.url(forResource: "car-\(stage.rawValue)", withExtension: "png"),
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

/// Swaps the lime in each pixel for the new colour, as `design/recolor.py` does for the app icons.
private func repaint(_ image: CGImage, in color: Color) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = unsafe CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let bytes = unsafe context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }

    let new = color.resolve(in: EnvironmentValues())
    let lime = Theme.lime.car.resolve(in: EnvironmentValues())
    let (red, green, blue) = (new.red - lime.red, new.green - lime.green, new.blue - lime.blue)
    let bytesPerRow = context.bytesPerRow
    for row in 0..<image.height {
        for column in 0..<image.width {
            let pixel = unsafe bytes + row * bytesPerRow + column * 4
            let (r, g, b) = unsafe (Float(pixel[0]), Float(pixel[1]), Float(pixel[2]))
            // How much lime is in the pixel: the first column of the inverse of [lime, blue, white] in recolor.py.
            let car = -0.3866289 * r + 1.458977 * g - 1.0723481 * b
            guard car > 0 else { continue }
            // Every value here is already multiplied by the alpha, so the alpha is also the most a colour can be.
            let alpha = unsafe Float(pixel[3])
            unsafe pixel[0] = UInt8(min(max(r + car * red, 0), alpha) + 0.5)
            unsafe pixel[1] = UInt8(min(max(g + car * green, 0), alpha) + 0.5)
            unsafe pixel[2] = UInt8(min(max(b + car * blue, 0), alpha) + 0.5)
        }
    }
    return context.makeImage()
}
