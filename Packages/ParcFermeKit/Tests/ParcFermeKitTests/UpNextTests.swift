import Foundation
import Testing

@testable import ParcFermeKit

/// Who comes first, the Grand Prix or a big race, with invented races.
struct UpNextTests {
    /// Friday to Sunday, with the race on May 5.
    private static let spring = Race.sample(
        "Spring Grand Prix", circuit: "spring",
        times: [.practice1: "2030-05-03T10:00:00Z", .race: "2030-05-05T13:00:00Z"])
    /// Three weeks later, on May 26.
    private static let summer = Race.sample(
        "Summer Grand Prix", circuit: "summer",
        times: [.practice1: "2030-05-24T10:00:00Z", .race: "2030-05-26T13:00:00Z"])

    /// On Saturday, May 11, in the week without a Grand Prix.
    private static let long = BigRace.sample("Long", start: "2030-05-11T14:00:00Z", length: .hours(3))

    private func seasons(_ races: Race...) -> KnownSeasons {
        KnownSeasons(seasons: [Season(year: 2030, races: races, source: .bundled(Day("2029-12-01")!))])
    }

    /// One line for each change: when, what leads, and how it counts.
    private func lines(
        _ seasons: KnownSeasons, _ bigRaces: [BigRace], from now: String, in timeZone: TimeZone = .gmt,
        limit: Int = 100
    ) -> [String] {
        let outlooks: [UpNext] = .timeline(from: date(now), limit: limit) { now in
            seasons.upNext(at: now, bigRaces: bigRaces, in: timeZone)
        }
        let lines = outlooks.map { outlook in
            let time = outlook.now.formatted(.iso8601).dropLast(4)
            guard let big = outlook.bigRace else { return "\(time) Grand Prix" }
            let state =
                switch (big.progress, big.countdown) {
                case (.hour(let hour, let count), _): "hour \(hour) of \(count)"
                case (.day(let day, let count), _): "day \(day) of \(count)"
                case (.unknown, _): "under way"
                case (nil, .days): "days"
                case (nil, .hoursAndMinutes): "hours"
                case (nil, .clock): "clock"
                case (nil, nil): "-"
                }
            return "\(time) \(big.race.name), \(state)"
        }
        // At midnight only the days that are left to the Grand Prix change.
        return zip(lines, [""] + lines).filter { $0.dropFirst(16) != $1.dropFirst(16) }.map(\.0)
    }

    @Test func leadsFromTheEndOfOneGrandPrixUntilTheWeekOfTheNext() {
        #expect(
            lines(seasons(Self.spring, Self.summer), [Self.long], from: "2030-05-05T14:00:00Z", limit: 13) == [
                "2030-05-05T14:00 Grand Prix",
                "2030-05-06T00:00 Long, days",
                "2030-05-10T00:00 Long, hours",
                "2030-05-11T00:00 Long, clock",
                "2030-05-11T14:00 Long, hour 1 of 3",
                "2030-05-11T15:00 Long, hour 2 of 3",
                "2030-05-11T16:00 Long, hour 3 of 3",
                "2030-05-11T17:00 Grand Prix",
            ])
    }

    /// The line of the Grand Prix is plain text that says how many days are left.
    @Test func changesAtEachMidnightWhileABigRaceLeads() throws {
        let known = seasons(Self.spring, Self.summer)
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        for zone in [TimeZone.gmt, newYork] {
            var now = date("2030-05-06T12:00:00Z")
            while now < Self.long.span.end {
                let outlook = known.upNext(at: now, bigRaces: [Self.long], in: zone)
                #expect(outlook.bigRace != nil)
                let change = try #require(outlook.nextChange)
                #expect(change > now && change <= Day(now, in: zone).end(in: zone))
                now = change
            }
        }
    }

    /// Even on the Monday, when its first session is days away.
    @Test(arguments: [("2030-05-19T23:59:59Z", true), ("2030-05-20T00:00:00Z", false), ("2030-05-26T23:59:59Z", false)])
    func aGrandPrixHasItsWholeWeek(now: String, leads: Bool) {
        let late = BigRace.sample("Late", start: "2030-05-19T22:00:00Z", length: .hours(24))
        let outlook = seasons(Self.spring, Self.summer).upNext(at: date(now), bigRaces: [late], in: .gmt)
        #expect((outlook.bigRace != nil) == leads)
        #expect(outlook.session.session?.race == (now.hasPrefix("2030-05-26") ? nil : Self.summer))
    }

    /// There is no countdown that would stop short.
    @Test func aRaceInTheWeekOfAGrandPrixNeverLeads() {
        let hidden = BigRace.sample("Hidden", start: "2030-05-25", length: .about(hours: 4))
        let seasons = seasons(Self.spring, Self.summer)
        #expect(
            lines(seasons, [hidden], from: "2030-05-06T00:00:00Z").allSatisfy { $0.hasSuffix("Grand Prix") })
        // One that follows it does not lead before it.
        let after = BigRace.sample("After", start: "2030-06-01", length: .about(hours: 4))
        #expect(seasons.upNext(at: date("2030-05-10T00:00:00Z"), bigRaces: [after], in: .gmt).bigRace == nil)
        #expect(seasons.upNext(at: date("2030-05-27T00:00:00Z"), bigRaces: [after], in: .gmt).bigRace?.race == after)
    }

    @Test func aCancelledGrandPrixHasNoWeek() {
        var cancelled = Self.summer
        cancelled.status = .cancelled
        let race = BigRace.sample("Instead", start: "2030-05-25", length: .about(hours: 4))
        let outlook = seasons(Self.spring, cancelled)
            .upNext(at: date("2030-05-21T00:00:00Z"), bigRaces: [race], in: .gmt)
        #expect(outlook.bigRace?.race == race)
    }

    /// Without a time nothing is counted closer than days, and it is never said to be under way.
    @Test func aRaceWithoutATimeShowsOnlyItsDay() {
        let race = BigRace.sample("Quiet", start: "2030-05-11", length: .about(hours: 4), zone: "America/New_York")
        #expect(
            lines(seasons(Self.spring, Self.summer), [race], from: "2030-05-06T00:00:00Z", limit: 9) == [
                "2030-05-06T00:00 Quiet, days",
                "2030-05-10T00:00 Quiet, -",
                // The day ends at the venue.
                "2030-05-12T04:00 Grand Prix",
            ])
    }

    @Test func testingCountsItsDaysAtTheVenue() {
        let testing = BigRace.sample(
            "Testing", start: "2030-02-20", length: .until(Day("2030-02-22")!), zone: "Asia/Bahrain")
        #expect(
            lines(seasons(Self.spring), [testing], from: "2030-02-01T00:00:00Z", limit: 40) == [
                "2030-02-01T00:00 Testing, days",
                "2030-02-19T00:00 Testing, -",
                "2030-02-19T21:00 Testing, day 1 of 3",
                "2030-02-20T21:00 Testing, day 2 of 3",
                "2030-02-21T21:00 Testing, day 3 of 3",
                "2030-02-22T21:00 Grand Prix",
            ])
    }

    @Test func oneUnderWayComesBeforeOneThatIsStillToStart() {
        let other = BigRace.sample("Other", start: "2030-05-11T15:30:00Z", length: .about(hours: 2))
        #expect(
            lines(seasons(Self.spring), [other, Self.long], from: "2030-05-11T16:00:00Z") == [
                "2030-05-11T16:00 Long, hour 3 of 3",
                "2030-05-11T17:00 Other, under way",
                "2030-05-11T17:30 Grand Prix",
            ])
    }

    /// Also when the other one has only a day, which began before.
    @Test func oneThatIsSurelyRunningComesFirst() {
        let quiet = BigRace.sample("Quiet", start: "2030-05-11", length: .about(hours: 4))
        #expect(
            lines(seasons(Self.spring), [quiet, Self.long], from: "2030-05-11T13:00:00Z") == [
                "2030-05-11T13:00 Quiet, -",
                "2030-05-11T14:00 Long, hour 1 of 3",
                "2030-05-11T15:00 Long, hour 2 of 3",
                "2030-05-11T16:00 Long, hour 3 of 3",
                "2030-05-11T17:00 Quiet, -",
                "2030-05-12T00:00 Grand Prix",
            ])
    }

    /// Sunday evening at the venue is Monday morning in Auckland, and the week before it is still that of the race.
    @Test func aRaceOnMondayMorningKeepsTheWeekBefore() {
        let night = Race.sample(
            "Night Grand Prix", circuit: "night", zone: "America/New_York", times: [.race: "2030-05-26T20:00:00Z"])
        let race = BigRace.sample("Hidden", start: "2030-05-25", length: .about(hours: 4))
        let outlook = seasons(Self.spring, night)
            .upNext(at: date("2030-05-25T00:00:00Z"), bigRaces: [race], in: zone("Pacific/Auckland"))
        #expect(outlook.bigRace == nil)
    }

    /// And without big races, it is the next session and nothing else.
    @Test func isSilentWhenTheListHasRunOut() {
        let seasons = seasons(Self.spring, Self.summer)
        let now = date("2030-05-11T17:00:00Z")
        for bigRaces in [[Self.long], []] {
            let outlooks: [UpNext] = .timeline(from: now, limit: 100) { now in
                seasons.upNext(at: now, bigRaces: bigRaces, in: .gmt)
            }
            #expect(outlooks.allSatisfy { $0.bigRace == nil })
            let sessions: [SessionOutlook] = .timeline(from: now, limit: 100) { seasons.outlook(at: $0, in: .gmt) }
            #expect(outlooks.map(\.session) == sessions)
        }
    }

    /// The viewer's week, not the venue's.
    @Test func theWeekBeginsWhereTheViewerIs() {
        let seasons = seasons(Self.spring, Self.summer)
        let race = BigRace.sample("Late", start: "2030-05-19T10:00:00Z", length: .hours(4))
        let now = date("2030-05-19T12:30:00Z")
        #expect(seasons.upNext(at: now, bigRaces: [race], in: .gmt).bigRace != nil)
        #expect(seasons.upNext(at: now, bigRaces: [race], in: zone("Pacific/Auckland")).bigRace == nil)
    }
}

extension BigRace {
    /// An invented race. Its start is a full time or only a date.
    static func sample(
        _ name: String = "Example", start: String, length: Length, zone id: String = "GMT",
        coordinates: Coordinates? = nil
    ) -> BigRace {
        BigRace(
            name: name, shortName: name, series: nil, isForFollowersOnly: false, isCancelled: false,
            locality: "Town", country: "Land", timeZone: zone(id), coordinates: coordinates,
            start: Day(start).map(SessionTime.toBeConfirmed) ?? .at(date(start)), length: length,
            sources: [URL(string: "https://example.com")!], read: Day("2030-01-01")!)
    }
}
