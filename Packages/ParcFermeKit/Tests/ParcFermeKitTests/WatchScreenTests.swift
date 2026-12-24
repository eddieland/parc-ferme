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
                try expectLegible(view, in: area)
            }
        }
    }

    /// A start that has moved, and the last check. The longest ones: another day, and more than a week ago.
    @Test(arguments: [2, 24, 8 * 24] as [Double], areas)
    func aMovedSessionFits(hours: Double, area: CGSize) throws {
        for state in [ComplicationTests.State.onTheDay, .dayBefore] {
            let outlook = try MovedStartTests.moved(
                ComplicationTests.outlook(state, .sprintQualifying), hours: hours, checked: hours)
            let view = WatchNextSession(outlook: outlook, theme: .lime).dynamicTypeSize(Self.usualSize)
            #expect(try !isTruncated(view, in: area), "\(state)")
            try expectLegible(view, in: area)
        }
    }

    /// A start of one's own has a pencil. Four days away the line is the longest.
    @Test(arguments: ["2030-05-01T09:00:00Z", "2030-05-05T09:00:00Z"], areas)
    func anOwnStartFits(now: String, area: CGSize) throws {
        let race = Race.sample("Emilia-Romagna Grand Prix", times: [.race: "2030-05-05T10:00:00Z"])
        let season = Season(year: 2030, races: [race], source: .api(date(now)))
        var choices = SessionChoices()
        choices.setStart(date("2030-05-05T12:30:00Z"), of: .race, in: race, of: season)
        let outlook = season.with(choices).outlook(at: date(now), in: .gmt)
        #expect(outlook.session?.start == date("2030-05-05T12:30:00Z"))
        let view = WatchNextSession(outlook: outlook, theme: .lime).dynamicTypeSize(Self.usualSize)
        #expect(try !isTruncated(view, in: area))
        try expectLegible(view, in: area)
        #expect(try !isTruncated(NextSessionRectangular(outlook: outlook), in: CGSize(width: 150, height: 57)))
    }

    /// `ThemeTests` checks that the tint is readable on black.
    @Test(arguments: Theme.all)
    func alwaysOnIsLightTextOnBlack(theme: Theme) throws {
        let background = WatchNextSessionBackground(theme: theme).environment(\.isLuminanceReduced, true)
        let black = Color.black.resolve(in: EnvironmentValues())
        #expect(try pixels(of: background.frame(width: 40, height: 40)).allSatisfy { isClose($0, to: black) })
        let session = ComplicationTests.outlook(.daysAway, .race)
        let bigRace = BigRaceViewTests.upNext(try #require(BigRace.bundled.first), .daysAway)
        for upNext in [UpNext(session: session, bigRace: nil, handover: nil), bigRace] {
            // Too low for the car, whose colours could be the same.
            let (width, height) = (142.0, 90.0)
            let bare = WatchUpNext(upNext: upNext, theme: theme.with(text: .clear, accent: .clear))
            #expect(try pixels(of: bare.frame(width: width, height: height)).allSatisfy { $0.w == 0 })
            let drawn = try pixels(
                of: WatchUpNext(upNext: upNext, theme: theme)
                    .frame(width: width, height: height)
                    .background(.black)
                    // As on every watch.
                    .environment(\.colorScheme, .dark)
                    .environment(\.isLuminanceReduced, true))
            let tint = theme.tint(for: .dark).resolve(in: EnvironmentValues())
            #expect(drawn.count { isClose($0, to: tint) } > 50)
            // The rest is `.primary`, which is a little less than white on the Mac.
            #expect(drawn.count { min($0.x, $0.y, $0.z) > 200 } > 50)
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
        for size in [DynamicTypeSize.large, .xLarge, .xxxLarge] { try expectReadable(theme, area, size) }
    }

    private func expectReadable(_ theme: Theme, _ area: CGSize, _ size: DynamicTypeSize) throws {
        let outlook = ComplicationTests.outlook(.daysAway, .sprintQualifying)
        // The pattern goes on below the clock and into the margins.
        func draw(_ drawn: Theme) throws -> [Pixel] {
            try pixels(
                of: WatchNextSession(outlook: outlook, theme: drawn)
                    .frame(width: area.width, height: area.height)
                    .padding(.init(top: 35, leading: 10, bottom: 12, trailing: 10))
                    .background {
                        ThemeBackground(
                            theme: theme, hasCar: true, largestText: WatchNextSession.largestTextOnPattern)
                    }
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
            try expectLegible(row, in: CGSize(width: 142, height: 64))
        }
    }

    /// A driver can win about 650 points in a season, and a team twice that.
    @Test func aStandingFits() throws {
        for (name, points) in [("Hülkenberg", 437.5), ("Aston Martin", 1034), ("Racing Bulls", 98.5)] {
            let row = StandingsOutlook.Row(
                id: name, position: 22, name: name, fullName: name, code: "WWW", teams: [],
                plates: [Team(id: "", name: "WWW").plate(in: 2030)], points: points, gap: 0, isFavourite: true)
            for championship in Championship.allCases {
                let view = WatchStandingsRow(row: row, championship: championship).dynamicTypeSize(Self.usualSize)
                #expect(try !isTruncated(view, in: CGSize(width: 142, height: 30)), "\(name)")
                try expectLegible(view, in: CGSize(width: 142, height: 30))
            }
        }
    }

    #if os(watchOS)
        /// Large text is for people who cannot read small text, so a time that ends in "…" is no use to them.
        /// Only on a watch, whose large text is smaller than that of an iPhone.
        @Test(arguments: [DynamicTypeSize.xLarge, .xxxLarge, .accessibility1, .accessibility3])
        func nothingIsCutOffInLargeText(size: DynamicTypeSize) throws {
            for state in ComplicationTests.State.allCases {
                let view = WatchNextSession(outlook: ComplicationTests.outlook(state, .sprintQualifying), theme: .lime)
                #expect(try !isTruncated(view.dynamicTypeSize(size), in: Self.areas[0]), "\(state)")
            }
            let race = Race.sample(times: [.sprintQualifying: "2030-05-04T03:00:00Z"])
            let session = ScheduledSession(session: race.sessions[0], state: .underWay)
            let sessionRow = WatchSessionRow(item: session, timeZone: .gmt).dynamicTypeSize(size)
            #expect(try !isTruncated(sessionRow, in: CGSize(width: 142, height: 200)))
            let row = StandingsOutlook.Row(
                id: "", position: 22, name: "Aston Martin", fullName: "", code: "WWW", teams: [],
                plates: [Team(id: "", name: "WWW").plate(in: 2030)], points: 1034, gap: 0, isFavourite: true)
            for championship in Championship.allCases {
                let standing = WatchStandingsRow(row: row, championship: championship).dynamicTypeSize(size)
                #expect(try !isTruncated(standing, in: CGSize(width: 142, height: 60)))
            }
        }
    #endif

    /// 12 points is Apple's minimum on the watch. Other devices have smaller text styles.
    private func expectLegible(_ view: some View, in area: CGSize) throws {
        #if os(watchOS)
            let lowest = try #require(try lowestLine(of: view, in: area))
            #expect(try lowest >= lineHeight(of: 12))
        #endif
    }
}
