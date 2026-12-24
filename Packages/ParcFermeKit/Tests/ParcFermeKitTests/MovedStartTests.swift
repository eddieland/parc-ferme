import SwiftUI
import Testing

@testable import ParcFermeKit

/// A start that has moved, as the widgets and the watch show it.
@MainActor
struct MovedStartTests {
    nonisolated private static let old = "2030-05-05T13:00:00Z"

    /// The race has moved from `old` to this time, noticed at this moment.
    private static func season(_ time: String, from old: String = old, noticed: String = "2030-05-04T08:00:00Z")
        -> Season
    {
        let race = Race.sample(
            "Emilia-Romagna Grand Prix", circuit: "long",
            times: [
                .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
                .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: time,
            ])
        let session = SessionReference(year: 2030, race: race.name, circuitID: race.circuitID, kind: .race)
        return Season(
            year: 2030, races: [race], source: .api(date(noticed)),
            moves: [StartMove(session: session, from: .at(date(old)), noticed: date(noticed))])
    }

    private static func race(in outlook: SessionOutlook) throws -> ScheduledSession {
        let race = try #require(outlook.session?.race)
        return try #require(outlook.schedule(of: race).last)
    }

    @Test(arguments: [("2030-05-05T11:00:00Z", old), ("2030-05-05T15:30:00Z", old), ("2030-05-06T13:00:00Z", old)])
    func showsTheOldStartUntilTheSessionStarts(new: String, old: String) throws {
        let season = Self.season(new)
        let before = season.outlook(at: date("2030-05-04T09:00:00Z"), in: .gmt)
        #expect(try Self.race(in: before).movedFrom == date(old))
        #expect(before.schedule(of: season.races[0]).filter { $0.movedFrom != nil }.count == 1)
        let during = season.outlook(at: date(new) + 60, in: .gmt)
        #expect(try Self.race(in: during).movedFrom == nil)
    }

    @Test func showsTheOldStartForAWeek() throws {
        let season = Self.season("2030-05-05T15:00:00Z", noticed: "2030-04-20T08:00:00Z")
        let end = date("2030-04-27T08:00:00Z")
        let last = season.outlook(at: end - 60, in: .gmt)
        #expect(try Self.race(in: last).movedFrom == date(Self.old))
        // A widget draws again then.
        #expect(last.nextChange == end)
        #expect(try Self.race(in: season.outlook(at: end, in: .gmt)).movedFrom == nil)
    }

    @Test func aStartThatIsBackHasNoOldOne() throws {
        let season = Self.season(Self.old)
        #expect(try Self.race(in: season.outlook(at: date("2030-05-04T09:00:00Z"), in: .gmt)).movedFrom == nil)
    }

    @Test func theLatestOldStartCounts() throws {
        let first = Self.season("2030-05-05T12:00:00Z")
        let second = StartMove(
            session: first.moves[0].session, from: .at(date("2030-05-05T11:00:00Z")),
            noticed: date("2030-05-04T09:00:00Z"))
        let lost = StartMove(
            session: second.session, from: .timeUnknown(Day("2030-05-05")!), noticed: date("2030-05-04T10:00:00Z"))
        let season = Season(
            year: 2030, races: first.races, source: first.source, moves: first.moves + [second, lost])
        let outlook = season.outlook(at: date("2030-05-04T11:00:00Z"), in: .gmt)
        #expect(try Self.race(in: outlook).movedFrom == date("2030-05-05T11:00:00Z"))
    }

    /// Never saved with the calendar: it would come back as if the API had said it.
    @Test func theOldStartIsNotSavedInTheSession() throws {
        let session = try #require(Self.season("2030-05-05T15:00:00Z").races[0].sessions.last)
        #expect(session.earlier != nil)
        let saved = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session))
        #expect(saved == Session(kind: .race, time: session.time))
    }

    /// The day of the session is the viewer's: in Auckland the race is on Monday.
    @Test(arguments: [
        ("Europe/London", "2030-05-05T08:00:00Z", true), ("Pacific/Auckland", "2030-05-05T08:00:00Z", false),
        ("Pacific/Auckland", "2030-05-05T12:30:00Z", true), ("Europe/London", "2030-05-04T20:00:00Z", false),
    ])
    func saysOnTheDayWhenItWasChecked(zoneID: String, now: String, isTheDay: Bool) {
        let outlook = Self.season("2030-05-05T14:30:00Z").outlook(at: date(now), in: zone(zoneID))
        #expect((outlook.checkOfToday != nil) == isTheDay)
        #expect(outlook.lastCheck != nil)
    }

    @Test func aCalendarFromTheAppIsNotChecked() {
        let race = Race.sample(times: [.race: Self.old])
        let outlook = Season.sample(race).outlook(at: date("2030-05-05T08:00:00Z"), in: .gmt)
        #expect(outlook.checkOfToday == Text("Not checked yet"))
    }

    /// On the smallest iPhone, with the longest name, and also from another day, which makes the longest text.
    @Test(arguments: [ComplicationTests.State.daysAway, .dayBefore, .onTheDay, .timeToBeConfirmed], [2.0, 30])
    func nothingIsCutOff(state: ComplicationTests.State, hours: Double) throws {
        let outlook = try Self.moved(ComplicationTests.outlook(state, .sprintQualifying), hours: hours)
        let cards: [(size: NextSessionCard.Size, area: CGSize)] = [
            (.small, CGSize(width: 116, height: 116)), (.medium, CGSize(width: 289, height: 116)),
            (.large, CGSize(width: 289, height: 292)),
        ]
        for card in cards {
            let view = NextSessionCard(outlook: outlook, theme: .lime, size: card.size)
            #expect(try !isTruncated(view, in: card.area), "\(card.size)")
        }
        // The smallest watch.
        #expect(
            try !isTruncated(WatchNextSession(outlook: outlook, theme: .lime), in: CGSize(width: 142, height: 150)))
        #expect(try !isTruncated(NextSessionRectangular(outlook: outlook), in: CGSize(width: 150, height: 57)))
    }

    /// The same, with a session that started so many hours later until it moved.
    static func moved(_ outlook: SessionOutlook, hours: Double) throws -> SessionOutlook {
        let next = try #require(outlook.session)
        var session = next.session
        let start = session.time.start ?? outlook.now
        session.earlier = EarlierStart(start: start + hours * 3600, until: outlook.now + 86400)
        var race = next.race
        race.sessions = [session]
        var moved = SessionOutlook(
            now: outlook.now, timeZone: outlook.timeZone,
            content: .next(NextSession(race: race, session: session, until: next.until)))
        moved.source = .api(outlook.now)
        return moved
    }
}
