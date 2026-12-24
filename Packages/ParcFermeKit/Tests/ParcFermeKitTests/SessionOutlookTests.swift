import Foundation
import SwiftUI
import Testing

@testable import ParcFermeKit

/// The timeline of the next-session widgets, with invented races.
struct SessionOutlookTests {
    private let folder = TemporaryFolder()

    private func store(_ seasons: [Race]..., from year: Int = 2030) -> SeasonStore {
        SeasonStore(
            folder: folder.url,
            published: seasons.enumerated().map { index, races in
                PublishedCalendar(year: year + index, published: Day("2029-12-01")!, races: races)
            })
    }

    /// Friday to Sunday, with the race on May 5.
    private let weekend = Race.sample(times: [
        .practice1: "2030-05-03T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
    ])

    /// One line for each entry: when, what, how it counts, and how far the sheet is off.
    private func lines(_ outlooks: [SessionOutlook]) -> [String] {
        outlooks.map { outlook in
            let what =
                switch outlook.content {
                case .next(let next): "\(next.session.kind)"
                case .underWay(let session): "\(session.session.kind) under way"
                case .seasonOver(let year): "waiting for \(year)"
                }
            let count =
                switch outlook.countdown {
                case .days: "days"
                case .hoursAndMinutes: "hours"
                case .clock: "clock"
                case nil: "-"
                }
            let word =
                switch outlook.nearDay {
                case .today: "Today"
                case .tomorrow: "Tomorrow"
                case nil: "-"
                }
            let time = outlook.now.formatted(.iso8601).dropLast(4)
            return "\(time) \(what), \(count), \(word), \(outlook.stage)"
        }
    }

    /// For the Smart Stack: near a session, and at no other time.
    @Test func mattersFromAnHourBeforeASessionUntilItsEnd() {
        var unsure = Race.sample("Unsure Grand Prix", circuit: "unsure", times: [.race: "2030-05-12T13:00:00Z"])
        unsure.status = .notConfirmed
        let store = store([
            weekend, unsure, .sample("Later Grand Prix", circuit: "later", times: [.race: "2030-05-19"]),
        ])
        func windows(at now: String, limit: Int = 20) -> [String] {
            store.sessionWindows(from: date(now), limit: limit).map { window in
                "\(window.start.formatted(.iso8601)) \(Int(window.duration / 60))"
            }
        }
        let race = "2030-05-05T12:00:00Z 180"
        #expect(
            windows(at: "2030-04-01T09:00:00Z") == ["2030-05-03T09:00:00Z 120", "2030-05-04T13:00:00Z 120", race])
        #expect(windows(at: "2030-04-01T09:00:00Z", limit: 1) == ["2030-05-03T09:00:00Z 120"])
        // Under way, and then over.
        #expect(windows(at: "2030-05-05T14:59:00Z") == [race])
        #expect(windows(at: "2030-05-05T15:00:00Z").isEmpty)
    }

    @Test func hasAnEntryOnlyWhereSomethingChanges() {
        let outlooks = store([weekend]).outlooks(from: date("2030-04-01T09:00:00Z"), in: .gmt)
        #expect(
            lines(outlooks) == [
                "2030-04-01T09:00 practice1, days, -, covered",
                "2030-04-14T00:00 practice1, days, -, nose",
                "2030-04-28T00:00 practice1, days, -, halo",
                "2030-05-02T00:00 practice1, hours, Tomorrow, halo",
                "2030-05-03T00:00 practice1, clock, Today, nearlyOff",
                "2030-05-03T10:00 practice1 under way, -, -, nearlyOff",
                "2030-05-03T11:00 qualifying, hours, Tomorrow, nearlyOff",
                "2030-05-04T00:00 qualifying, clock, Today, nearlyOff",
                "2030-05-04T14:00 qualifying under way, -, -, nearlyOff",
                "2030-05-04T15:00 race, hours, Tomorrow, nearlyOff",
                "2030-05-05T00:00 race, clock, Today, uncovered",
                "2030-05-05T13:00 race under way, -, -, uncovered",
                "2030-05-05T15:00 waiting for 2031, -, -, covered",
            ])
        #expect(outlooks.last?.nextChange == nil)
    }

    /// For a complication whose text says "3 days" and cannot count by itself.
    @Test func aDailyTimelineAlsoChangesAtEachMidnight() {
        let store = store([weekend])
        let usual = store.outlooks(from: date("2030-04-29T09:00:00Z"), in: .gmt)
        let daily = store.dailyOutlooks(from: date("2030-04-29T09:00:00Z"), in: .gmt)
        #expect(
            daily.prefix(3).map(\.now) == [
                date("2030-04-29T09:00:00Z"), date("2030-04-30T00:00:00Z"), date("2030-05-01T00:00:00Z"),
            ])
        // Nothing else is different, also where a session ends, and it stops with the season.
        #expect(Set(usual.map(\.now)).isSubset(of: daily.map(\.now)))
        #expect(daily.allSatisfy { $0 == store.outlook(at: $0.now, in: .gmt) })
        #expect(daily.last == usual.last)
    }

    /// The days are plain text in such a timeline, so there must be an entry whenever the number changes.
    @Test(arguments: ["Europe/London", "America/New_York", "Pacific/Auckland", "America/Santiago"])
    func aDailyTimelineCountsEachDayOnceWhereTheClocksChange(zoneID: String) {
        let store = SeasonStore(folder: folder.url)
        let zone = zone(zoneID)
        // Over the days in March and April 2027 when the clocks change.
        let daily = store.dailyOutlooks(from: date("2027-02-20T12:00:00Z"), in: zone, limit: 120)
        for (outlook, next) in zip(daily, daily.dropFirst()) {
            guard case .days = outlook.countdown, let countdown = outlook.countdown else { continue }
            #expect(
                countdown.shortText(at: outlook.now, in: zone) == countdown.shortText(at: next.now - 1, in: zone),
                "\(outlook.now)")
        }
        #expect(daily.last.map { $0.now > date("2027-04-10T00:00:00Z") } == true)
    }

    /// The entries of one timeline must last until iOS makes the next one, also if that is some days late.
    @Test func aDailyTimelineCoversEveryWeekOf2027() throws {
        let store = SeasonStore(folder: folder.url)
        for race in try #require(PublishedCalendar.bundled.first).races {
            let start = try #require(race.sessions.compactMap(\.time.start).min())
            let last = try #require(store.dailyOutlooks(from: start - 7 * 86400, limit: 30).last)
            #expect(last.now >= start + 2 * 86400, "\(race.name)")
        }
    }

    @Test func stopsAtTheLimit() {
        let outlooks = store([weekend]).outlooks(from: date("2030-04-01T09:00:00Z"), in: .gmt, limit: 3)
        #expect(outlooks.count == 3)
        #expect(outlooks.last?.nextChange == date("2030-05-02T00:00:00Z"))
    }

    @Test func oneTimelineCoversEveryRaceOf2027FromAWeekBefore() throws {
        let store = SeasonStore(folder: folder.url)
        for race in try #require(store.season(year: 2027)).races {
            let start = try #require(race.raceTime?.start)
            let outlooks = store.outlooks(from: start - 7 * 86400, in: .gmt)
            #expect(outlooks.contains { $0.now == start && $0.session?.race == race }, "\(race.name)")
        }
    }

    // MARK: Time zones and clock changes

    /// The days until May 5 at noon in London, where the clocks go forward on March 31.
    @Test(arguments: ["Europe/London", "America/New_York", "Asia/Kolkata", "Pacific/Auckland", "America/Santiago"])
    func countsDaysAsACalendarDoes(zoneID: String) {
        let home = zone(zoneID)
        let last = Day(date("2030-05-05T11:00:00Z"), in: home)
        let style = SessionOutlook.Countdown.daysLeft(to: last, in: home).locale(Locale(identifier: "en_US"))
        for hour in 0..<(60 * 24) {
            let now = date("2030-03-04T00:30:00Z") + Double(hour) * 3600
            let days = last.days(since: Day(now, in: home))
            #expect(String(style.format(now).characters) == "\(days) day\(days == 1 ? "" : "s")", "\(now)")
        }
    }

    @Test func midnightsMoveWithTheClockChange() {
        // The clocks go forward in the night before the race, which is at 14:00 in London.
        let race = Race.sample(times: [.qualifying: "2030-03-30T14:00:00Z", .race: "2030-03-31T13:00:00Z"])
        let outlooks = store([race]).outlooks(from: date("2030-03-30T16:00:00Z"), in: zone("Europe/London"))
        #expect(
            lines(outlooks) == [
                "2030-03-30T16:00 race, hours, Tomorrow, nearlyOff",
                "2030-03-31T00:00 race, clock, Today, uncovered",
                "2030-03-31T13:00 race under way, -, -, uncovered",
                "2030-03-31T15:00 waiting for 2031, -, -, covered",
            ])
        // And back, after an hour that comes twice.
        let autumn = Race.sample(times: [.race: "2030-10-28T13:00:00Z"])
        let later = store([autumn]).outlooks(from: date("2030-10-26T12:00:00Z"), in: zone("Europe/London"))
        #expect(later.map(\.now)[1] == date("2030-10-26T23:00:00Z"))
        #expect(later.map(\.now)[2] == date("2030-10-28T00:00:00Z"))
    }

    @Test func goesOnWhereMidnightDoesNotExist() {
        // In Santiago the clocks go from 23:59 on Saturday to 1:00 on Sunday, September 8.
        let race = Race.sample(times: [.race: "2030-09-08T17:00:00Z"])
        let outlooks = store([race]).outlooks(from: date("2030-09-07T15:00:00Z"), in: zone("America/Santiago"))
        #expect(
            lines(outlooks).prefix(2) == [
                "2030-09-07T15:00 race, hours, Tomorrow, halo",
                "2030-09-08T04:00 race, clock, Today, uncovered",
            ])
    }

    @Test func usesTheViewersDate() {
        // Saturday evening at the venue.
        let race = Race.sample(zone: "America/Los_Angeles", times: [.race: "2030-11-24T04:00:00Z"])
        let now = date("2030-11-23T16:00:00Z")
        #expect(store([race]).outlook(at: now, in: zone("America/Los_Angeles")).nearDay == .today)
        #expect(store([race]).outlook(at: now, in: zone("Europe/London")).nearDay == .tomorrow)
        #expect(store([race]).outlook(at: now, in: zone("Pacific/Auckland")).nearDay == .today)
    }

    // MARK: What is not certain

    @Test func aMissingTimeIsNeverGuessed() {
        let race = Race.sample(
            zone: "Asia/Tokyo", times: [.practice1: "2030-05-03", .race: "2030-05-05T03:00:00Z"])
        let outlooks = store([race]).outlooks(from: date("2030-04-29T12:00:00Z"), in: zone("America/New_York"))
        #expect(
            lines(outlooks) == [
                "2030-04-29T12:00 practice1, days, -, halo",
                "2030-05-02T04:00 practice1, -, -, halo",
                "2030-05-03T04:00 practice1, -, -, nearlyOff",
                // The day ends in Tokyo, and the race is on the next evening in New York.
                "2030-05-03T15:00 race, hours, Tomorrow, nearlyOff",
                "2030-05-04T04:00 race, clock, Today, uncovered",
                "2030-05-05T03:00 race under way, -, -, uncovered",
                // Midnight in New York, when the last check is no longer today's.
                "2030-05-05T04:00 race under way, -, -, uncovered",
                "2030-05-05T05:00 waiting for 2031, -, -, covered",
            ])
    }

    @Test func anUnconfirmedRaceHasNoCountdown() {
        var race = weekend
        race.status = .notConfirmed
        let season = Season.sample(race)
        #expect(season.sessionUnderWay(at: date("2030-05-05T13:30:00Z")) == nil)
        for now in [date("2030-04-29T12:00:00Z"), date("2030-05-05T12:00:00Z")] {
            let next = NextSession(race: race, session: race.sessions.last!, until: date("2030-05-05T13:00:00Z"))
            let outlook = SessionOutlook(now: now, timeZone: .gmt, content: .next(next))
            #expect(outlook.countdown == nil)
            #expect(outlook.stage == .covered)
        }
    }

    /// Its car stays covered and it is never counted down to, so only its own day brings a change: the cards then say
    /// when the calendar was last checked.
    @Test func anUnconfirmedRaceHasNoIdleEntries() {
        var race = weekend
        race.status = .notConfirmed
        race.sessions = [Session(kind: .race, time: .toBeConfirmed(Day("2030-05-05")!))]
        let next = NextSession(race: race, session: race.sessions[0], until: date("2030-05-06T00:00:00Z"))
        let outlook = SessionOutlook(now: date("2030-04-01T09:00:00Z"), timeZone: .gmt, content: .next(next))
        #expect(outlook.nextChange == date("2030-05-05T00:00:00Z"))
        let onTheDay = SessionOutlook(now: date("2030-05-05T00:00:00Z"), timeZone: .gmt, content: .next(next))
        #expect(onTheDay.nextChange == next.until)
    }

    // MARK: Sessions under way and the end of the season

    @Test func aSessionEndsWhenTheNextOneStarts() {
        let race = Race.sample(times: [
            .qualifying: "2030-05-04T14:00:00Z", .sprint: "2030-05-04T14:30:00Z", .race: "2030-05-05T13:00:00Z",
        ])
        let store = store([race])
        #expect(store.outlook(at: date("2030-05-04T14:10:00Z"), in: .gmt).nextChange == date("2030-05-04T14:30:00Z"))
        #expect(store.outlook(at: date("2030-05-04T14:30:00Z"), in: .gmt).session?.session.kind == .sprint)
    }

    @Test func theLastRaceStaysUntilItIsOver() {
        let last = Race.sample(times: [.race: "2030-12-08T13:00:00Z"])
        let first = Race.sample("Spring Grand Prix", times: [.race: "2031-03-09T13:00:00Z"])
        let store = store([last], [first])
        let outlooks = store.outlooks(from: date("2030-12-08T12:00:00Z"), in: .gmt, limit: 4)
        #expect(
            lines(outlooks) == [
                "2030-12-08T12:00 race, clock, Today, uncovered",
                "2030-12-08T13:00 race under way, -, -, uncovered",
                "2030-12-08T15:00 race, days, -, covered",
                "2031-02-16T00:00 race, days, -, nose",
            ])
        #expect(outlooks[2].session?.race == first)

        // The app's list agrees.
        #expect(!last.isOver(at: date("2030-12-08T14:59:59Z")))
        #expect(store.season(at: date("2030-12-08T14:59:59Z"))?.year == 2030)
        #expect(last.isOver(at: date("2030-12-08T15:00:00Z")))
        #expect(store.season(at: date("2030-12-08T15:00:00Z"))?.year == 2031)
    }

    @Test(arguments: ["2030-12-08T15:00:00Z", "2030-12-31T23:59:59Z", "2031-01-01T00:00:00Z", "2031-02-01T12:00:00Z"])
    func waitsForACalendarInTheOffSeason(now: String) {
        let outlooks = store([.sample(times: [.race: "2030-12-08T13:00:00Z"])]).outlooks(from: date(now), in: .gmt)
        #expect(outlooks.map(\.content) == [.seasonOver(waitingFor: 2031)])
    }

    @Test func waitsForThisYearsCalendarWithOldData() {
        let store = store([.sample(times: [.race: "2030-12-08T13:00:00Z"])])
        #expect(store.outlook(at: date("2034-01-01T12:00:00Z")).content == .seasonOver(waitingFor: 2034))
    }

    // MARK: Names and links

    @Test func aLinkLeadsBackToItsRace() {
        let race = Race.sample("São Paulo & Co. Grand Prix?", circuit: "a#b", times: [.race: "2030-05-05"])
        #expect(Race.id(in: race.link) == race.id)
        #expect(Race.id(in: URL(string: "https://example.com/?id=x")!) == nil)
        #expect(Race.id(in: URL(string: "race:")!) == nil)
    }

    @Test func leavesOutATownThatTheNameHas() {
        let race = Race.sample("Town Grand Prix", times: [.race: "2030-05-05"])
        #expect(race.shortName == "Town GP")
        #expect(race.place == nil)
        #expect(Race.sample(times: [.race: "2030-05-05"]).place == "Town")
    }
}
