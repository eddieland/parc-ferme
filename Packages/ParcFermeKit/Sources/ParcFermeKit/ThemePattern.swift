import SwiftUI

/// A theme's decoration, drawn for a card of 380 by 190 points with its text on the left.
public enum ThemePattern: Sendable {
    case rays, band, sun, swoosh, ribbon, slashes, blocks, dots, waves, pinstripes, chevrons

    static let size = CGSize(width: 380, height: 190)

    var opacity: Double {
        switch self {
        case .ribbon: 1
        case .sun: 0.95
        case .band: 0.9
        case .swoosh: 0.85
        case .dots: 0.75
        case .rays, .waves, .pinstripes, .chevrons: 0.28
        case .slashes: 0.16
        case .blocks: 0.1
        }
    }

    var path: Path {
        Path { path in
            switch self {
            case .rays:
                for x in stride(from: 40.0, to: 380, by: 48) {
                    path.addPolygon((380, 95), (x, 0), (x + 22, 0))
                    path.addPolygon((380, 95), (x, 190), (x + 22, 190))
                }
            case .band:
                path.addPolygon((242, 0), (286, 0), (232, 190), (188, 190))
                path.addPolygon((298, 0), (310, 0), (256, 190), (244, 190))
            case .sun:
                path.addEllipse(in: CGRect(x: 206, y: 11, width: 168, height: 168))
            case .swoosh:
                path.move(to: CGPoint(x: 120, y: 190))
                path.addCurve((190, 170), (250, 90), to: (380, 60))
                path.addLine(to: CGPoint(x: 380, y: 120))
                path.addCurve((290, 130), (240, 180), to: (210, 190))
                path.closeSubpath()
                path.move(to: CGPoint(x: 250, y: 190))
                path.addCurve((290, 160), (330, 145), to: (380, 138))
                path.addLine(to: CGPoint(x: 380, y: 160))
                path.addCurve((340, 166), (310, 180), to: (296, 190))
                path.closeSubpath()
            case .ribbon:
                path.addPolygon((258, 0), (274, 0), (220, 190), (204, 190))
            case .slashes:
                for x in stride(from: 250.0, to: 490, by: 36) {
                    path.addPolygon((x, 0), (x + 16, 0), (x - 38, 190), (x - 54, 190))
                }
            case .blocks:
                for row in 0..<7 {
                    for column in 0..<7 where (row + column).isMultiple(of: 2) {
                        path.addRect(CGRect(x: 208 + column * 28, y: row * 28, width: 28, height: 28))
                    }
                }
            case .dots:
                for x in stride(from: 200.0, to: 400, by: 20) {
                    let radius = 1.5 + (x - 190) / 50
                    for y in stride(from: 10.0, to: 190, by: 20) {
                        path.addEllipse(
                            in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
                    }
                }
            case .waves:
                for y in stride(from: 15.0, to: 200, by: 32) {
                    path.move(to: CGPoint(x: 188, y: y))
                    path.addCurve((238, y - 30), (278, y + 30), to: (328, y))
                    path.addCurve((378, y - 30), (418, y - 30), to: (458, y))
                }
                path = path.strokedPath(StrokeStyle(lineWidth: 7))
            case .pinstripes:
                for x in stride(from: 160.0, to: 240, by: 16) {
                    path.move(to: CGPoint(x: x, y: 190))
                    path.addCurve((x + 60, 150), (x + 70, 60), to: (x + 170, 0))
                }
                path = path.strokedPath(StrokeStyle(lineWidth: 3))
            case .chevrons:
                for x in stride(from: 186.0, to: 386, by: 40) {
                    path.addPolygon((x, 0), (x + 46, 95), (x, 190), (x + 16, 190), (x + 62, 95), (x + 16, 0))
                }
            }
        }
    }

    /// A thinner line beside the main shape, in the theme's accent colour.
    var accentPath: Path? {
        guard self == .ribbon else { return nil }
        return Path { $0.addPolygon((280, 0), (284, 0), (230, 190), (226, 190)) }
    }
}

extension Path {
    fileprivate mutating func addPolygon(_ points: (Double, Double)...) {
        addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        closeSubpath()
    }

    fileprivate mutating func addCurve(
        _ control1: (Double, Double), _ control2: (Double, Double), to end: (Double, Double)
    ) {
        addCurve(
            to: CGPoint(x: end.0, y: end.1),
            control1: CGPoint(x: control1.0, y: control1.1), control2: CGPoint(x: control2.0, y: control2.1))
    }
}
