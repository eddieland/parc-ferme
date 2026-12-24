import SwiftUI
import Testing

@testable import ParcFermeKit

/// Draws the car and the disc behind it, and measures where they are.
@MainActor
struct CarPlaceTests {
    /// Of medium and large widgets, on the smallest and the largest iPhone.
    nonisolated private static let sizes: [(size: NextSessionCard.Size, area: CGSize)] = [
        (.medium, CGSize(width: 321, height: 148)), (.medium, CGSize(width: 364, height: 170)),
        (.large, CGSize(width: 321, height: 324)), (.large, CGSize(width: 364, height: 382)),
    ]

    @Test(arguments: CoverStage.allCases)
    func theDrawnCarIsInTheMiddle(stage: CoverStage) throws {
        let car = try drawing(of: ThemeCar(theme: .lime, stage: stage), in: CGSize(width: 360, height: 258.5)).solid
        #expect(abs(car.midX - 180) <= 1 && abs(car.midY - 129.25) <= 1, "\(car)")
    }

    /// One day in each stage before a race on May 5.
    @Test(arguments: ["2030-03-01", "2030-04-20", "2030-04-30", "2030-05-03", "2030-05-05"], sizes)
    func theCarIsOnTheDisc(day: String, card: (size: NextSessionCard.Size, area: CGSize)) throws {
        let car = try drawing(of: view(card.size, day: day, disc: .clear), in: card.area)
        let disc = try drawing(of: view(card.size, day: day, disc: .red), in: card.area).solid
        #expect(abs(car.solid.midX - disc.midX) <= 1 && abs(car.solid.midY - disc.midY) <= 1, "\(car.solid) \(disc)")

        let margins =
            [disc.minY, card.area.width - disc.maxX]
            + (card.size == .medium ? [card.area.height - disc.maxY] : [])
        #expect(margins.allSatisfy { abs($0 - 8) <= 1 }, "\(margins)")

        let reach = car.points.map { hypot($0.x - disc.midX, $0.y - disc.midY) }.max() ?? .infinity
        #expect(reach <= disc.width / 2, "\(reach) of \(disc.width / 2)")
    }

    /// Also when the season is over and there is little text, which the large widget shows like the small one.
    @Test(arguments: ["2030-03-01", "2030-05-05", "2030-06-01"], [148.0, 170, 382])
    func theDiscRisesBehindTheCar(day: String, height: Double) throws {
        let size = height > 200 ? NextSessionCard.Size.large : .small
        guard size == .small || day == "2030-06-01" else { return }
        // With room around the widget, to see where the disc goes past its edges.
        let room = 200.0
        let area = CGSize(width: min(height, 364) + 2 * room, height: height + 2 * room)
        func drawing(disc: Color, from alpha: UInt8) throws -> (solid: CGRect, points: [CGPoint]) {
            try self.drawing(of: view(size, day: day, disc: disc).padding(room), in: area, from: alpha)
        }
        let car = try drawing(disc: .clear, from: 200)
        // It fades out at the top, so its middle is measured from the bottom.
        let disc = try drawing(disc: .red, from: 60).solid
        let (x, y, radius) = (disc.midX, disc.maxY - disc.width / 2, disc.width / 2)
        #expect(abs(car.solid.midX - x) <= 1.5 && abs(car.solid.midY - y) <= 1.5, "\(car.solid) \(disc)")
        let reach = car.points.map { hypot($0.x - x, $0.y - y) }.max() ?? .infinity
        #expect(reach <= radius, "\(reach) of \(radius)")
    }

    @Test(arguments: sizes)
    func theTextIsBesideTheMiddleOfTheDisc(card: (size: NextSessionCard.Size, area: CGSize)) throws {
        let disc = try drawing(of: view(card.size, day: "2030-03-01", disc: .red), in: card.area).solid
        let text = try drawing(
            of: view(card.size, day: "2030-03-01", disc: .clear, text: .black), in: card.area,
            within: CGRect(x: 0, y: 0, width: disc.minX, height: disc.maxY)
        ).solid
        #expect(abs(text.midY - disc.midY) <= 2.5, "\(text) \(disc)")
        #expect(text.maxX <= disc.minX - 7, "\(text) \(disc)")
    }

    /// The card alone: only the car, the disc and the text are drawn.
    private func view(
        _ size: NextSessionCard.Size, day: String, disc: Color, text: Color = .clear
    ) -> some View {
        let race = Race.sample(
            "Emilia-Romagna Grand Prix", circuit: "long",
            times: [.practice1: "2030-05-03T10:00:00Z", .race: "2030-05-05T13:00:00Z"])
        let theme = Theme(
            id: "test", name: "Test", emoji: nil, car: Theme.lime.car, ground: .clear, field: .clear, text: text,
            accent: text, pattern: disc == .clear ? nil : .sun, patternColor: disc, lightTint: .clear, darkTint: .clear)
        var outlook =
            KnownSeasons(seasons: [.sample(race)])
            .outlook(at: date(day + "T09:00:00Z"), in: .gmt) as SessionOutlook
        // Beside a long name, the car would make way for the last check.
        outlook.source = nil
        return NextSessionCard(outlook: outlook, theme: theme, size: size).padding(16)
    }

    /// Where something is drawn that is not a shadow or a soft edge.
    private func drawing(
        of view: some View, in area: CGSize, within part: CGRect = .infinite, from alpha: UInt8 = 200
    ) throws -> (solid: CGRect, points: [CGPoint]) {
        let width = Int(area.width)
        let points = try pixels(of: view.frame(width: area.width, height: area.height)).enumerated()
            .filter { $0.element.w >= alpha }
            .map { CGPoint(x: Double($0.offset % width) + 0.5, y: Double($0.offset / width) + 0.5) }
            .filter(part.contains)
        let (xs, ys) = (points.map(\.x), points.map(\.y))
        let left = try #require(xs.min())
        let right = try #require(xs.max())
        let top = try #require(ys.min())
        let bottom = try #require(ys.max())
        return (CGRect(x: left - 0.5, y: top - 0.5, width: right - left + 1, height: bottom - top + 1), points)
    }
}
