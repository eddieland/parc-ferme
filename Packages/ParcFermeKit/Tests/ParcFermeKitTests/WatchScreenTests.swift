import SwiftUI
import Testing

@testable import ParcFermeKit

/// Draws what is on the watch app's screens, as wide as it is on the smallest and the largest watch.
///
/// The type is that of the device that runs the tests. Only a watch simulator has the watch's own, so run them there
/// too after a change to these views.
@MainActor
struct WatchScreenTests {
    /// Below the clock and inside the margins.
    nonisolated private static let areas = [CGSize(width: 142, height: 150), CGSize(width: 188, height: 200)]

    /// The size at which the body text has 16 points, as on the smallest watch.
    private static var usualSize: DynamicTypeSize {
        #if os(iOS)
            .medium
        #else
            .large
        #endif
    }

    @Test(arguments: ComplicationTests.State.allCases, areas)
    func theNextSessionFits(state: ComplicationTests.State, area: CGSize) throws {
        for kind in [SessionKind.sprintQualifying, .race] {
            let outlook = ComplicationTests.outlook(state, kind)
            for isDimmed in [false, true] {
                let view = WatchNextSession(outlook: outlook, theme: .lime)
                    .environment(\.isLuminanceReduced, isDimmed)
                    .dynamicTypeSize(Self.usualSize)
                #expect(try !isTruncated(view, in: area), "\(kind), always on: \(isDimmed)")
            }
        }
    }

    @Test(arguments: areas)
    func theCarIsThereAtTheUsualTextSize(area: CGSize) throws {
        let outlook = ComplicationTests.outlook(.daysAway, .sprintQualifying)
        // Without its text, only the car is left.
        let view = WatchNextSession(outlook: outlook, theme: .lime.with(text: .clear, accent: .clear))
            .frame(width: area.width, height: area.height)
        #expect(try pixels(of: view).count { $0.w > 200 } > 500)
    }

    /// The theme's text can be dark, which nobody could read without the field behind it.
    @Test(arguments: Theme.all)
    func onlyTextIsLeftWithTheWristDown(theme: Theme) throws {
        let area = Self.areas[0]
        func draw(_ theme: Theme, isDimmed: Bool) throws -> [Pixel] {
            try pixels(
                of: WatchNextSession(outlook: ComplicationTests.outlook(.daysAway, .sprintQualifying), theme: theme)
                    .frame(width: area.width, height: area.height)
                    .environment(\.isLuminanceReduced, isDimmed)
                    .environment(\.colorScheme, .dark))
        }
        let dimmed = try draw(theme, isDimmed: true).filter { $0.w == 255 }
        #expect(dimmed.isEmpty == false)
        #expect(try dimmed.count < draw(theme, isDimmed: false).count { $0.w == 255 })
        #expect(dimmed.allSatisfy { contrast(luminance($0), 0) >= 4.5 })
    }

    /// It cannot scroll, so nothing may leave the area.
    @Test(arguments: [DynamicTypeSize.xxxLarge, .accessibility1, .accessibility3], areas)
    func veryLargeTextStaysOnTheScreen(size: DynamicTypeSize, area: CGSize) throws {
        let margin = 30.0
        let drawn = try pixels(
            of: WatchNextSession(outlook: ComplicationTests.outlook(.dayBefore, .sprintQualifying), theme: .lime)
                .dynamicTypeSize(size)
                .frame(width: area.width, height: area.height)
                .padding(margin))
        let width = Int(area.width + 2 * margin)
        let letters = Theme.lime.text.resolve(in: EnvironmentValues())
        let rows = drawn.indices.filter { drawn[$0].w > 200 && isClose(drawn[$0], to: letters) }.map { $0 / width }
        #expect(try #require(rows.min()) >= Int(margin))
        #expect(try #require(rows.max()) < Int(margin + area.height))
    }

    /// With a countdown, whose lines reach lowest, and in the largest text that still has a pattern behind it.
    @Test(arguments: Theme.all, areas)
    func textIsReadableOnThePattern(theme: Theme, area: CGSize) throws {
        for size in [DynamicTypeSize.large, .xxxLarge] { try expectReadable(theme, area, size) }
    }

    private func expectReadable(_ theme: Theme, _ area: CGSize, _ size: DynamicTypeSize) throws {
        let outlook = ComplicationTests.outlook(.daysAway, .sprintQualifying)
        // The pattern goes on below the clock and into the margins.
        func draw(_ drawn: Theme) throws -> [Pixel] {
            try pixels(
                of: WatchNextSession(outlook: outlook, theme: drawn)
                    .frame(width: area.width, height: area.height)
                    .padding(.init(top: 35, leading: 10, bottom: 12, trailing: 10))
                    .background { ThemeBackground(theme: theme, hasCar: true) }
                    .dynamicTypeSize(size))
        }
        let front = try draw(theme)
        let bare = try draw(theme.with(text: .clear, accent: .clear))
        var found = 0
        for color in [theme.text, theme.accent] {
            let expected = color.resolve(in: EnvironmentValues())
            let behind = zip(front, bare).filter { $0 != $1 && isClose($0, to: expected) }.map(\.1)
            found += behind.count
            for pixel in Set(behind) { #expect(contrast(luminance(expected), luminance(pixel)) >= 4.5, "\(size)") }
        }
        #expect(found > 100)
    }

    /// A night of its own line, "TBC", and the longest state.
    @Test(arguments: ["2030-05-04T03:00:00Z", "2030-05-04T22:30:00Z", "2030-05-04"])
    func aSessionFits(time: String) throws {
        let race = Race.sample(times: [.sprintQualifying: time])
        for state in [ScheduledSession.State.over, .underWay, .next, .later] {
            let row = WatchSessionRow(
                item: ScheduledSession(session: race.sessions[0], state: state), timeZone: .gmt
            ).dynamicTypeSize(Self.usualSize)
            #expect(try !isTruncated(row, in: CGSize(width: 142, height: 64)), "\(state)")
        }
    }

    /// A driver can win about 650 points in a season, and a team twice that.
    @Test func aStandingFits() throws {
        for (name, points) in [("Hülkenberg", 437.5), ("Aston Martin", 1034), ("Racing Bulls", 98.5)] {
            let row = StandingsOutlook.Row(
                id: name, position: 22, name: name, fullName: name, code: "WWW", teams: [], points: points, gap: 0,
                isFavourite: true)
            let view = WatchStandingsRow(row: row, championship: .drivers).dynamicTypeSize(Self.usualSize)
            #expect(try !isTruncated(view, in: CGSize(width: 142, height: 30)), "\(name)")
        }
    }
}
