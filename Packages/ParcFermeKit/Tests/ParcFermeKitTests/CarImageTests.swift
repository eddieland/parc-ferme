import CoreGraphics
import Testing

@testable import ParcFermeKit

struct CarImageTests {
    /// One size for all, so that the car does not move from stage to stage.
    @Test(arguments: Theme.all, CoverStage.allCases)
    func everyStageHasAPicture(theme: Theme, stage: CoverStage) throws {
        let image = try #require(theme.carImage(stage))
        #expect([image.width, image.height] == [720, 517])
    }

    /// The expected colours are worked out with the method in `design/recolor.py`.
    @Test(arguments: [
        ("lime", [[91, 171, 1], [247, 254, 178], [242, 244, 253], [76, 96, 138]]),
        ("redHot", [[149, 0, 18], [255, 187, 185], [242, 244, 253], [76, 96, 138]]),
        ("blackTie", [[7, 37, 53], [214, 201, 198], [242, 244, 253], [76, 96, 138]]),
    ])
    func repaintsOnlyTheBodywork(id: String, expected: [[Int]]) throws {
        let image = try #require(Theme.all.first { $0.id == id }?.carImage(.halo))
        // Bodywork in shade and in light, the sheet, and a tyre.
        let points = [(180, 400), (200, 360), (480, 60), (345, 350)]
        for (point, color) in zip(points, expected) {
            let pixel = try pixel(of: image, x: point.0, y: point.1)
            #expect(zip(pixel, color + [255]).allSatisfy { abs($0 - $1) <= 2 }, "\(pixel) is not \(color)")
        }
        #expect(try pixel(of: image, x: 0, y: 0) == [0, 0, 0, 0])
    }

    /// Red, green, blue and alpha.
    private func pixel(of image: CGImage, x: Int, y: Int) throws -> [Int] {
        let context = try #require(
            unsafe CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let part = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        context.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let bytes = try unsafe #require(unsafe context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<4).map { unsafe Int(bytes[$0]) }
    }
}
