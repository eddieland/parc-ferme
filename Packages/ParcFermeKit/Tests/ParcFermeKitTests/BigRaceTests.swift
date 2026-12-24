import Foundation
import Testing

@testable import ParcFermeKit

/// The yearly list, and what it must not accept.
struct BigRaceTests {
    private static let complete: [String: any Sendable] = [
        "name": "Example 24 Hours", "shortName": "Example", "locality": "Town", "country": "Land",
        "timeZoneID": "Europe/Paris", "weekday": "Saturday", "date": "2030-05-11", "time": "16:00", "hours": 24,
        "sources": ["https://example.com/race"], "read": "2030-01-05",
    ]

    /// The complete entry with other values, or without those that are nil.
    private static func list(_ changes: [String: (any Sendable)?] = [:]) throws -> [BigRace] {
        var entry = complete
        for (key, value) in changes { entry[key] = value }
        return try BigRace.list(from: Answer.json(["races": [entry]]))
    }

    @Test func readsACompleteEntry() throws {
        let race = try #require(try Self.list().first)
        #expect(race.id == "Example 24 Hours, 2030")
        #expect(race.start == .at(date("2030-05-11T14:00:00Z")))
        #expect(race.length == .hours(24))
        #expect(race.span == DateInterval(start: date("2030-05-11T14:00:00Z"), duration: 86400))
        #expect(try Self.list(["hours": nil, "aboutHours": 4]).first?.length == .about(hours: 4))
        #expect(try Self.list(["time": nil]).first?.start == .toBeConfirmed(Day("2030-05-11")!))
        #expect(race.series == nil && !race.isForFollowersOnly)
        let followed = try #require(try Self.list(["series": "wec", "followersOnly": true]).first)
        #expect(followed.series == .wec && followed.isForFollowersOnly)
        #expect(!race.isCancelled)
        #expect(try Self.list(["cancelled": true]).first?.isCancelled == true)
    }

    /// Only the time may be missing: then the race has only a day.
    @Test(arguments: complete.keys.filter { $0 != "time" }.sorted())
    func refusesAnEntryWithSomethingMissing(key: String) {
        #expect(throws: DecodingError.self) { try Self.list([key: nil]) }
    }

    @Test(arguments: complete.keys.filter { $0 != "hours" }.sorted())
    func refusesAnEmptyText(key: String) {
        #expect(throws: DecodingError.self) { try Self.list([key: ""]) }
        #expect(throws: DecodingError.self) { try Self.list([key: " "]) }
    }

    /// Each is one slip in an entry that is right otherwise.
    private static let slips: [(String, [String: (any Sendable)?])] = [
        ("a day that does not exist", ["date": "2030-02-30"]),
        ("a month that does not exist", ["date": "2030-13-11"]),
        ("the wrong day", ["date": "2030-05-12"]),
        ("the wrong year", ["date": "2031-05-11"]),
        ("a time that does not exist", ["time": "24:30"]),
        ("a time in another form", ["time": "4:00 PM"]),
        ("a time that is skipped there", ["date": "2030-03-31", "weekday": "Sunday", "time": "02:30"]),
        ("an unknown time zone", ["timeZoneID": "Europe/Nowhere"]),
        ("no hours", ["hours": 0]),
        ("too many hours", ["hours": 240]),
        ("two lengths", ["aboutHours": 24]),
        ("a last day before the first", ["hours": nil, "time": nil, "lastDay": "2030-05-10"]),
        ("a last day in another month", ["hours": nil, "time": nil, "lastDay": "2030-06-14"]),
        ("several days with one time", ["hours": nil, "lastDay": "2030-05-14"]),
        ("a page that is not secure", ["sources": ["http://example.com/race"]]),
        ("no page", ["sources": [String]()]),
        ("half an address", ["sources": ["https://example.com/race", "example.com"]]),
        ("read after the race", ["read": "2030-05-12"]),
        ("read long before", ["read": "2028-05-12"]),
        ("a series that nobody can follow", ["series": "unknown"]),
        ("for the followers of nothing", ["followersOnly": true]),
    ]

    @Test(arguments: slips.indices)
    func refusesWhatCannotBe(index: Int) {
        let (what, changes) = Self.slips[index]
        #expect(throws: DecodingError.self, "\(what)") { try Self.list(changes) }
    }

    // MARK: The list in the app

    /// `BigRace.bundled` has read it, so each entry is complete and possible.
    @Test func theListIsInOrderAndNamesNothingTwice() {
        let races = BigRace.bundled
        #expect(!races.isEmpty)
        #expect(Set(races.map(\.id)).count == races.count)
        for (race, next) in zip(races, races.dropFirst()) { #expect(race.span.start < next.span.start) }
        for race in races {
            #expect(race.shortName.count <= 11 && race.briefName.count <= 8, "\(race.id)")
            #expect(flagCode(of: race.country) != nil, "\(race.id)")
        }
    }

    /// Against the calendar in the app: an entry in the week of a Grand Prix would never show, and is not worth having.
    /// A follower wants the whole season: `FollowedSeriesTests` has those.
    @Test(arguments: [TimeZone.gmt, zone("Pacific/Auckland"), zone("America/Los_Angeles")])
    func eachRaceOfTheListShowsWhileItIsRun(timeZone: TimeZone) {
        let seasons = KnownSeasons(
            seasons: PublishedCalendar.bundled.map { calendar in
                Season(year: calendar.year, races: calendar.races, source: .bundled(calendar.published))
            })
        for race in BigRace.bundled where !race.isForFollowersOnly && !race.isCancelled {
            let outlook = seasons.upNext(at: race.span.start, bigRaces: [race], in: timeZone)
            #expect(outlook.bigRace?.race == race, "\(race.id)")
            #expect((outlook.bigRace?.progress != nil) == race.hasKnownStart, "\(race.id)")
        }
    }

    // MARK: For the app

    @Test func aLinkOpensItsRace() {
        for race in BigRace.bundled {
            #expect(BigRace.id(in: race.link) == race.id)
            // Neither passes for the other.
            #expect(Race.id(in: race.link) == nil && Championship(link: race.link) == nil)
        }
        #expect(BigRace.id(in: Race.sample("Bahrain Grand Prix", times: [:]).link) == nil)
    }

    @Test func saysTheTimeAtTheTrack() throws {
        let english = Locale(identifier: "en_GB")
        func text(_ race: BigRace, _ zone: String) throws -> String? {
            race.trackTimeText(in: try #require(TimeZone(identifier: zone)), locale: english)
                .map { String(localized: $0) }
        }
        let leMans = try #require(BigRace.bundled.first { $0.shortName == "Le Mans" })
        #expect(try text(leMans, "America/New_York") == "16:00 at the track")
        #expect(try text(leMans, "Europe/Berlin") == nil)
        let bathurst = try #require(BigRace.bundled.first { $0.shortName == "Bathurst" })
        #expect(try text(bathurst, "America/New_York") == nil && bathurst.isMissingTime)
    }

    /// A race's own screen counts with these alone, also where another race or a Grand Prix comes first.
    @Test(arguments: [TimeZone.gmt, zone("Pacific/Auckland"), zone("America/Los_Angeles")])
    func countsEachHourUntilItIsOver(timeZone: TimeZone) throws {
        let race = try #require(BigRace.bundled.first { $0.name == "Le Mans 24 Hours" })
        var outlook = BigRaceOutlook(race: race, now: race.span.start - 60, timeZone: timeZone)
        var hours: [Int] = []
        while let change = outlook.nextChange {
            #expect(!outlook.isOver)
            outlook = BigRaceOutlook(race: race, now: change, timeZone: timeZone)
            if case .hour(let hour, of: 24) = outlook.progress, hours.last != hour { hours.append(hour) }
        }
        #expect(hours == Array(1...24))
        #expect(outlook.isOver)
        #expect(outlook.now == race.span.end)
    }

    @Test func aWidgetOpensWhatItShows() throws {
        let race = try #require(BigRace.bundled.first)
        let grandPrix = Race.sample("Bahrain Grand Prix", times: [:])
        let session = Session(kind: .race, time: .at(race.span.end + 60 * 86_400))
        let next = SessionOutlook(
            now: race.span.start, timeZone: .gmt,
            content: .next(NextSession(race: grandPrix, session: session, until: .distantFuture)))
        let over = SessionOutlook(now: race.span.start, timeZone: .gmt, content: .seasonOver(waitingFor: 2031))
        let outlook = BigRaceOutlook(race: race, now: next.now, timeZone: .gmt)
        #expect(UpNext(session: next, bigRace: outlook, handover: nil).link == race.link)
        #expect(UpNext(session: next, bigRace: nil, handover: nil).link == grandPrix.link)
        #expect(UpNext(session: over, bigRace: nil, handover: nil).link == nil)
    }
}
