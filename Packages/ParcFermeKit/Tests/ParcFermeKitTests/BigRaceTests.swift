import Foundation
import Testing

@testable import ParcFermeKit

/// The yearly list, and what it must not accept.
struct BigRaceTests {
    private static let complete: [String: any Sendable] = [
        "name": "Example 24 Hours", "shortName": "Example", "locality": "Town", "country": "Land",
        "timeZoneID": "Europe/Paris", "weekday": "Saturday", "start": "2030-05-11T14:00:00Z", "hours": 24,
        "source": "https://example.com/race", "read": "2030-01-05",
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
    }

    @Test(arguments: complete.keys.sorted())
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
        ("a day that does not exist", ["start": "2030-02-30"]),
        ("a month that does not exist", ["start": "2030-13-11T14:00:00Z"]),
        ("the wrong day", ["start": "2030-05-12T14:00:00Z"]),
        ("the wrong year", ["start": "2031-05-11T14:00:00Z"]),
        ("a time without its zone", ["start": "2030-05-11T14:00:00"]),
        ("a day that is Saturday in GMT, but not there", ["start": "2030-05-11T23:00:00Z"]),
        ("an unknown time zone", ["timeZoneID": "Europe/Nowhere"]),
        ("no hours", ["hours": 0]),
        ("too many hours", ["hours": 240]),
        ("two lengths", ["aboutHours": 24]),
        ("a last day before the first", ["hours": nil, "start": "2030-05-11", "lastDay": "2030-05-10"]),
        ("a last day in another month", ["hours": nil, "start": "2030-05-11", "lastDay": "2030-06-14"]),
        ("several days with one time", ["hours": nil, "lastDay": "2030-05-14"]),
        ("a page that is not secure", ["source": "http://example.com/race"]),
        ("no page", ["source": "example.com/race"]),
        ("read after the race", ["read": "2030-05-12"]),
        ("read long before", ["read": "2028-05-12"]),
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
            #expect(race.shortName.count <= 8, "\(race.id)")
            #expect(flagCode(of: race.country) != nil, "\(race.id)")
        }
    }

    /// Against the calendar in the app: an entry in the week of a Grand Prix would never show, and is not worth having.
    @Test(arguments: [TimeZone.gmt, zone("Pacific/Auckland"), zone("America/Los_Angeles")])
    func eachRaceOfTheListShowsWhileItIsRun(timeZone: TimeZone) {
        let seasons = KnownSeasons(
            seasons: PublishedCalendar.bundled.map { calendar in
                Season(year: calendar.year, races: calendar.races, source: .bundled(calendar.published))
            })
        for race in BigRace.bundled {
            let outlook = seasons.upNext(at: race.span.start, bigRaces: [race], in: timeZone)
            #expect(outlook.bigRace?.race == race, "\(race.id)")
            #expect((outlook.bigRace?.progress != nil) == race.hasKnownStart, "\(race.id)")
        }
    }
}
