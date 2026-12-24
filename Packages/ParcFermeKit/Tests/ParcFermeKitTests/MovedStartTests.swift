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

    /// It moved, and moved back: what does not hold any more is the time in between.
    @Test func aStartThatIsBackShowsTheOneInBetween() throws {
        let first = Self.season(Self.old)
        let second = StartMove(
            session: first.moves[0].session, from: .at(date("2030-05-05T11:00:00Z")),
            noticed: date("2030-05-04T08:30:00Z"))
        let season = Season(year: 2030, races: first.races, source: first.source, moves: first.moves + [second])
        #expect(
            try Self.race(in: season.outlook(at: date("2030-05-04T09:00:00Z"), in: .gmt)).movedFrom
                == date("2030-05-05T11:00:00Z"))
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

    /// On the smallest iPhone and watch, with the longest name. The old start was on the same day, on another one, or a
    /// week before, and the calendar was checked today, on another day, or never.
    @Test(
        arguments: [ComplicationTests.State.daysAway, .dayBefore, .onTheDay, .notConfirmed, .timeToBeConfirmed],
        [(hours: 2.0, checked: 0.0), (30, 24), (-168, 240), (-0.5, .infinity)])
    func nothingIsCutOff(state: ComplicationTests.State, old: (hours: Double, checked: Double)) throws {
        let outlook = try Self.moved(
            ComplicationTests.outlook(state, .sprintQualifying), hours: old.hours, checked: old.checked)
        let cards: [(size: NextSessionCard.Size, area: CGSize)] = [
            (.small, CGSize(width: 116, height: 116)), (.medium, CGSize(width: 289, height: 116)),
            (.large, CGSize(width: 289, height: 292)),
        ]
        for card in cards {
            let view = NextSessionCard(outlook: outlook, theme: .lime, size: card.size)
            #expect(try !isTruncated(view, in: card.area), "\(card.size)")
        }
        #expect(
            try !isTruncated(WatchNextSession(outlook: outlook, theme: .lime), in: CGSize(width: 142, height: 150)))
        #expect(try !isTruncated(NextSessionRectangular(outlook: outlook), in: CGSize(width: 150, height: 57)))
    }

    /// The small widget on the smallest iPhone, on the day of each race. If two times of the last check look the same,
    /// neither is there. The simulator draws it in the sizes of an iPhone.
    @Test(arguments: PublishedCalendar.bundled.flatMap(\.races).map(\.name))
    func theCheckIsThereBesideEveryName(race: String) throws {
        let outlook = ComplicationTests.outlook(.onTheDay, .sprintQualifying, race: race)
        func draw(checked hours: Double) throws -> [Pixel] {
            let outlook = try Self.moved(outlook, hours: 2, checked: hours)
            return try pixels(
                of: NextSessionCard(outlook: outlook, theme: .lime).frame(width: 116, height: 116))
        }
        #expect(try draw(checked: 0) != draw(checked: 50))
        #expect(try draw(checked: 0) != draw(checked: .infinity))
    }

    /// Each place shows the old start and the last check, and the strike-through is there.
    @Test func everyPlaceSaysIt() throws {
        let plain = ComplicationTests.outlook(.onTheDay, .race)
        let moved = try Self.moved(plain, hours: 2, checked: nil)
        let checked = try Self.moved(plain, hours: nil, checked: 0)
        func differ(_ view: (SessionOutlook) -> some View, _ other: SessionOutlook, _ area: CGSize) throws -> Bool {
            func draw(_ outlook: SessionOutlook) throws -> [Pixel] {
                // The countdown runs on between two drawings.
                try pixels(of: view(outlook).frame(width: area.width, height: area.height))
            }
            for _ in 0..<3 {
                let before = try draw(plain)
                let changed = try draw(other)
                let after = try draw(plain)
                if before == after { return before != changed }
            }
            return false
        }
        for size in [NextSessionCard.Size.small, .medium, .large] {
            let area = CGSize(width: size == .small ? 138 : 306, height: size == .large ? 322 : 138)
            func card(_ outlook: SessionOutlook) -> some View {
                NextSessionCard(outlook: outlook, theme: .lime, size: size)
            }
            #expect(try differ(card, moved, area), "\(size)")
            #expect(try differ(card, checked, area), "\(size)")
        }
        func watch(_ outlook: SessionOutlook) -> some View { WatchNextSession(outlook: outlook, theme: .lime) }
        #expect(try differ(watch, moved, CGSize(width: 162, height: 170)))
        #expect(try differ(watch, checked, CGSize(width: 162, height: 170)))
        #expect(
            try differ({ NextSessionRectangular(outlook: $0) }, moved, CGSize(width: 170, height: 60)))
        func row(_ outlook: SessionOutlook) -> some View {
            ForEach(outlook.session.map { outlook.schedule(of: $0.race) } ?? []) { item in
                WatchSessionRow(item: item, timeZone: outlook.timeZone)
            }
        }
        #expect(try differ(row, moved, CGSize(width: 162, height: 60)))

        let session = Session(kind: .race, time: .at(date(Self.old)))
        let old = session.oldTimeText(date("2030-05-05T14:00:00Z"), in: .gmt)
        let same = Text(date("2030-05-05T14:00:00Z"), format: Date.FormatStyle(timeZone: .gmt).hour().minute())
        #expect(try pixels(of: old) != pixels(of: same.fontWeight(.regular)))
        #expect(try pixels(of: old) == pixels(of: same.fontWeight(.regular).strikethrough()))
    }

    /// The same, with a session that started so many hours later until it moved, and a calendar that was checked so
    /// many hours ago. An infinite number is a calendar that was never checked.
    static func moved(_ outlook: SessionOutlook, hours: Double?, checked: Double? = 0) throws -> SessionOutlook {
        let next = try #require(outlook.session)
        var session = next.session
        session.earlier = hours.map { hours in
            EarlierStart(
                start: (session.time.start ?? outlook.now) + hours * 3600, until: outlook.now + 86400)
        }
        var race = next.race
        race.sessions = race.sessions.map { $0.kind == session.kind ? session : $0 }
        var moved = SessionOutlook(
            now: outlook.now, timeZone: outlook.timeZone,
            content: .next(NextSession(race: race, session: session, until: next.until)))
        moved.source = checked.map { checked in
            checked.isFinite ? .api(outlook.now - checked * 3600) : .bundled(Day("2029-12-01")!)
        }
        return moved
    }
}
