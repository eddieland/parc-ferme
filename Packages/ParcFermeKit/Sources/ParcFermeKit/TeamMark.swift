import SwiftUI
import WidgetKit

/// A team's mark: its code on a small plate, with a band at the front. One drawing for every team and every size, from
/// what `TeamPlate` says, in the system's own type.
///
/// The plate brings its own background, so it reads the same on every theme, and the outline in the colour of the text
/// around it keeps its edge visible. Where the system has only one colour, on tinted and clear Home Screens, the plate
/// is a pale fill, and the code and the band still tell the teams apart.
public struct TeamMark: View {
    let plate: TeamPlate

    @Environment(\.widgetRenderingMode) private var renderingMode
    @ScaledMetric private var height: Double

    /// The height is the one at the default text size, and grows with that style. At 19 points the letters have 13.
    /// Its width for a height of 1.
    private static var shape: Double {
        #if os(watchOS)
            // The watch's own type is wider, and must not shrink below 12 pt.
            2.1
        #else
            1.95
        #endif
    }

    public init(_ plate: TeamPlate, height: Double = 19, relativeTo style: Font.TextStyle = .body) {
        self.plate = plate
        _height = ScaledMetric(wrappedValue: height, relativeTo: style)
    }

    public var body: some View {
        HStack(spacing: 0) {
            if plate.pattern != .plain { Band(plate: plate).frame(width: height * 0.34) }
            Text(verbatim: plate.code)
                .font(.system(size: height * 0.68, weight: .bold).width(.condensed))
                .foregroundStyle(renderingMode == .fullColor ? AnyShapeStyle(plate.ink) : AnyShapeStyle(.foreground))
                .lineLimit(1)
                // For three very wide letters, such as "WWW": no team has had such a code yet.
                .minimumScaleFactor(0.75)
                .padding(.horizontal, height * 0.04)
                .frame(maxWidth: .infinity)
        }
        .frame(width: height * Self.shape, height: height)
        .background { Ground(plate: plate) }
        .modifier(Outline(height: height))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plate.name)
    }
}

/// The marks of a driver's teams, or a constructor's own: only the last ones, because there is no room for more.
public struct TeamMarks: View {
    let plates: [TeamPlate]
    let axis: Axis

    public init(_ plates: [TeamPlate], most: Int = 2, axis: Axis = .horizontal) {
        self.plates = plates.suffix(most)
        self.axis = axis
    }

    public var body: some View {
        let layout =
            axis == .horizontal
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4)) : AnyLayout(VStackLayout(spacing: 3))
        layout {
            ForEach(plates, id: \.self) { TeamMark($0) }
        }
    }
}

/// Only the front of the plate, with its colour and its band, for a row without room for the letters. Two teams share
/// the height. Without colours it is left out, because the patterns alone do not tell all teams apart. It only repeats
/// what the row says to VoiceOver.
struct TeamMarkFront: View {
    let plates: [TeamPlate]

    @ScaledMetric(relativeTo: .body) private var height = 17.0
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor {
            VStack(spacing: 0) {
                ForEach(plates.suffix(2), id: \.self) { plate in
                    Band(plate: plate)
                        .padding(.trailing, height * 0.14)
                        .background { Ground(plate: plate) }
                }
            }
            .frame(width: height * 0.48, height: height)
            .modifier(Outline(height: height))
            // A favourite without a result this season has no team yet, but keeps the place, so that the codes line up.
            .opacity(plates.isEmpty ? 0 : 1)
            .accessibilityHidden(true)
        }
    }
}

private struct Ground: View {
    let plate: TeamPlate

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor { Color(plate.ground) } else { Rectangle().fill(.foreground.opacity(0.18)) }
    }
}

private struct Outline: ViewModifier {
    let height: Double

    @Environment(\.widgetRenderingMode) private var renderingMode

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: height * 0.2)
        content
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    .foreground.opacity(renderingMode == .fullColor ? 0.4 : 0.7), lineWidth: max(0.5, height * 0.025))
            }
            // Its middle is at the middle of the capitals beside it.
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + height * 0.32 }
    }
}

private struct Band: View {
    let plate: TeamPlate

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        BandShape(pattern: plate.pattern)
            .fill(
                renderingMode == .fullColor
                    ? AnyShapeStyle(plate.ink) : AnyShapeStyle(.foreground))
    }
}

/// It leaves a gap before the letters.
private struct BandShape: Shape {
    let pattern: TeamPlate.Pattern

    func path(in rect: CGRect) -> Path {
        func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(
                x: rect.minX + rect.width * x, y: rect.minY + rect.height * y, width: rect.width * width,
                height: rect.height * height)
        }
        return Path { path in
            switch pattern {
            case .plain: break
            case .bar: path.addRect(block(0, 0, 0.62, 1))
            case .bars: path.addRects([block(0, 0, 0.34, 1), block(0.62, 0, 0.34, 1)])
            case .halves: path.addRect(block(0, 0.5, 0.9, 0.5))
            case .steps:
                path.addRects([
                    block(0, 0, 0.45, 0.25), block(0.45, 0.25, 0.45, 0.25), block(0, 0.5, 0.45, 0.25),
                    block(0.45, 0.75, 0.45, 0.25),
                ])
            case .slant:
                path.addLines([
                    block(0, 0, 0, 0).origin, block(1, 0, 0, 0).origin, block(0.2, 1, 0, 0).origin,
                    block(0, 1, 0, 0).origin,
                ])
            case .chevron:
                path.addLines([block(0, 0, 0, 0).origin, block(1, 0.5, 0, 0).origin, block(0, 1, 0, 0).origin])
            case .dots:
                let size = rect.height * 0.2
                for y in [0.22, 0.5, 0.78] {
                    let middle = block(0.55, y, 0, 0).origin
                    path.addEllipse(
                        in: CGRect(x: middle.x - size / 2, y: middle.y - size / 2, width: size, height: size))
                }
            }
        }
    }
}

#Preview("Every size") {
    VStack {
        ForEach([19.0, 38, 120], id: \.self) { height in
            TeamMark(Team(id: "ferrari", name: "Ferrari").plate(in: 2026), height: height)
        }
    }
}
