import Foundation
import Testing

@testable import ParcFermeKit

struct DayTests {
    @Test(arguments: ["2027-02-29", "2027-13-01", "2027-3-14", "2027-03-14T15:00:00Z", ""])
    func rejectsWhatIsNotADate(text: String) {
        #expect(Day(text) == nil)
    }

    @Test func coversTheWholeDayWhenTheClocksChange() {
        let newYork = zone("America/New_York")
        #expect(Day("2027-03-14")!.start(in: newYork) == date("2027-03-14T05:00:00Z"))
        #expect(Day("2027-03-14")!.end(in: newYork) == date("2027-03-15T04:00:00Z"))
        // In Beirut the clocks go forward at midnight, so this day starts at 01:00.
        let beirut = zone("Asia/Beirut")
        #expect(Day(Day("2027-03-28")!.start(in: beirut), in: beirut) == Day("2027-03-28"))
    }
}

struct SeasonTests {
    @Test func timesAreSavedAsText() throws {
        for text in ["2027-03-14T15:00:00Z", "2027-03-14"] {
            let data = Data("[\"\(text)\"]".utf8)
            let time = try JSONDecoder().decode([SessionTime].self, from: data)
            #expect((time[0].start == nil) == (text.count == 10))
            #expect(try JSONEncoder().encode(time) == data)
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([SessionTime].self, from: Data("[\"soon\"]".utf8))
        }
    }

    @Test func racesAreInDateOrder() {
        let late = Race.sample("Late Grand Prix", times: [.race: "2030-05-05"])
        let early = Race.sample("Early Grand Prix", times: [.race: "2030-05-04T23:00:00Z"])
        #expect(Season.sample(late, early).races.map(\.name) == ["Early Grand Prix", "Late Grand Prix"])
    }

    // MARK: Next session

    @Test func walksThroughASprintWeekend() {
        let race = Race.sample(times: [
            .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
            .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
        ])
        #expect(race.isSprintWeekend)
        let season = Season.sample(race)
        var now = date("2030-01-01T00:00:00Z")
        var kinds: [SessionKind] = []
        while let next = season.nextSession(after: now) {
            kinds.append(next.session.kind)
            #expect(next.until == next.start)
            now = next.until
        }
        #expect(kinds == [.practice1, .sprintQualifying, .sprint, .qualifying, .race])
        #expect(season.nextSession(after: now) == nil)
    }

    @Test func followsTheClockWhenTheOrderIsUnusual() {
        // Qualifying before the Sprint sessions, as in 2023.
        let season = Season.sample(
            .sample(times: [
                .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-04T09:00:00Z",
                .sprint: "2030-05-04T13:00:00Z", .qualifying: "2030-05-03T14:00:00Z", .race: "2030-05-05T13:00:00Z",
            ]))
        #expect(
            season.races[0].sessions.map(\.kind) == [.practice1, .qualifying, .sprintQualifying, .sprint, .race])
        #expect(season.nextSession(after: date("2030-05-03T10:00:00Z"))?.session.kind == .qualifying)
        #expect(season.nextSession(after: date("2030-05-03T14:00:00Z"))?.session.kind == .sprintQualifying)
    }

    @Test func aMissingTimeDoesNotHideAnUnusualOrder() {
        let season = Season.sample(
            .sample(times: [
                .sprintQualifying: "2030-05-04T14:00:00Z", .sprint: "2030-05-04", .qualifying: "2030-05-04T10:00:00Z",
                .race: "2030-05-05T13:00:00Z",
            ]))
        #expect(season.races[0].sessions.map(\.kind) == [.qualifying, .sprintQualifying, .sprint, .race])
        #expect(season.nextSession(after: date("2030-05-04T10:00:00Z"))?.session.kind == .sprintQualifying)
    }

    @Test func movesOnAtTheMomentASessionStarts() {
        let season = Season.sample(
            .sample(times: [.qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z"]))
        #expect(season.nextSession(after: date("2030-05-04T13:59:59Z"))?.session.kind == .qualifying)
        #expect(season.nextSession(after: date("2030-05-04T14:00:00Z"))?.session.kind == .race)
    }

    @Test func answersWithTheDateWhenTheTimeIsMissing() throws {
        // Tokyo is nine hours ahead, so its May 5 ends at 15:00 UTC.
        let season = Season.sample(
            .sample(zone: "Asia/Tokyo", times: [.qualifying: "2030-05-04", .race: "2030-05-05"]))
        let next = try #require(season.nextSession(after: date("2030-01-01T00:00:00Z")))
        #expect(next.session.kind == .qualifying)
        #expect(next.start == nil)
        #expect(next.until == date("2030-05-04T15:00:00Z"))
        #expect(next.session.time.day(in: zone("America/Los_Angeles")) == Day("2030-05-04"))
        #expect(season.nextSession(after: date("2030-05-05T14:59:59Z"))?.session.kind == .race)
        #expect(season.nextSession(after: date("2030-05-05T15:00:00Z")) == nil)
    }

    @Test func waitsForTheDayToEndEverywhereWithoutATimeZone() {
        let season = Season.sample(.sample(times: [.race: "2030-05-05"]))
        #expect(season.nextSession(after: date("2030-05-06T11:59:59Z")) != nil)
        #expect(season.nextSession(after: date("2030-05-06T12:00:00Z")) == nil)
    }

    @Test func aStartedSessionEndsTheOnesBeforeIt() {
        let season = Season.sample(
            .sample(
                zone: "Europe/Rome",
                times: [
                    .practice3: "2030-05-04", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
                ]))
        #expect(season.nextSession(after: date("2030-05-04T13:00:00Z"))?.session.kind == .practice3)
        #expect(season.nextSession(after: date("2030-05-04T13:00:00Z"))?.until == date("2030-05-04T14:00:00Z"))
        #expect(season.nextSession(after: date("2030-05-04T14:00:00Z"))?.session.kind == .race)
    }

    @Test func skipsACancelledRaceButNotAnUnconfirmedOne() {
        var first = Race.sample("First Grand Prix", times: [.race: "2030-05-05T13:00:00Z"])
        let second = Race.sample("Second Grand Prix", times: [.race: "2030-05-12T13:00:00Z"])
        first.status = .cancelled
        #expect(Season.sample(first, second).nextSession(after: date("2030-01-01T00:00:00Z"))?.race == second)
        first.status = .notConfirmed
        #expect(Season.sample(first, second).nextSession(after: date("2030-01-01T00:00:00Z"))?.race == first)
    }

    // MARK: Text

    private let us = Locale(identifier: "en_US")

    /// The formatters put narrow and thin spaces around times and dashes.
    private func plain(_ text: String) -> String {
        String(text.map { $0.isWhitespace ? " " : $0 })
    }

    @Test func showsAWeekendInTheViewersDates() {
        // Saturday evening in Las Vegas is Sunday morning in London.
        let race = Race.sample(
            zone: "America/Los_Angeles", times: [.practice1: "2027-11-19T00:30:00Z", .race: "2027-11-21T04:00:00Z"])
        let there = zone("America/Los_Angeles")
        let london = zone("Europe/London")
        #expect(plain(race.dateText(in: there, locale: us)) == "Nov 18 – 20")
        #expect(plain(race.raceTimeText(in: there, locale: us)) == "Sat 8:00 PM")
        #expect(plain(race.dateText(in: london, locale: us)) == "Nov 19 – 21")
        #expect(plain(race.raceTimeText(in: london, locale: us)) == "Sun 4:00 AM")
    }

    @Test func showsAMissingTimeAsTBC() {
        let race = Race.sample(times: [.race: "2030-05-05"])
        for id in ["Pacific/Kiritimati", "Pacific/Pago_Pago"] {
            #expect(plain(race.dateText(in: zone(id), locale: us)) == "May 5")
            #expect(plain(race.raceTimeText(in: zone(id), locale: us)) == "Sun TBC")
        }
    }

    @Test func showsTheRightHourAfterTheViewersClocksChange() {
        // New York goes to summer time on March 14, 2027, between qualifying and the race.
        let newYork = zone("America/New_York")
        let saturday = Race.sample(times: [.race: "2027-03-13T16:00:00Z"])
        let sunday = Race.sample(times: [.race: "2027-03-14T15:00:00Z"])
        #expect(plain(saturday.raceTimeText(in: newYork, locale: us)) == "Sat 11:00 AM")
        #expect(plain(sunday.raceTimeText(in: newYork, locale: us)) == "Sun 11:00 AM")
        // And back on November 7, 2027.
        let autumn = Race.sample(times: [.race: "2027-11-07T17:00:00Z"])
        #expect(plain(autumn.raceTimeText(in: newYork, locale: us)) == "Sun 12:00 PM")
    }
}

/// Checks the calendar in the app against what the FIA and Formula 1 published.
struct BundledCalendarTests {
    let season = SeasonStore(folder: URL(filePath: "/does-not-exist")).season(year: 2027)!

    private func race(_ name: String) throws -> Race { try #require(season.races.first { $0.name == name }) }

    private func localTimes(_ race: Race) throws -> [String] {
        let timeZone = try #require(race.timeZone)
        let style = Date.VerbatimFormatStyle(
            format:
                """
                \(month: .twoDigits)-\(day: .twoDigits) \
                \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)
                """,
            timeZone: timeZone, calendar: Calendar(identifier: .gregorian))
        return race.sessions.compactMap { $0.time.start?.formatted(style) }
    }

    @Test func hasEveryRoundAndSprint() {
        #expect(season.races.count == 24)
        #expect(
            season.races.filter(\.isSprintWeekend).map(\.circuitID) == [
                "bahrain", "albert_park", "suzuka", "villeneuve", "monaco", "silverstone", "monza", "interlagos",
                "losail",
                "yas_marina",
            ])
        #expect(Set(season.races.map(\.id)).count == 24)
        #expect(season.races.filter { $0.note != nil }.map(\.circuitID) == ["istanbul"])
    }

    @Test func hasFiveSessionsInOrderOnThreeDays() throws {
        let standard: [SessionKind] = [.practice1, .practice2, .practice3, .qualifying, .race]
        let sprint: [SessionKind] = [.practice1, .sprintQualifying, .sprint, .qualifying, .race]
        for race in season.races {
            #expect(race.sessions.map(\.kind) == (race.isSprintWeekend ? sprint : standard))
            let starts = race.sessions.compactMap(\.time.start)
            #expect(starts.count == 5 && starts == starts.sorted())
            let timeZone = try #require(race.timeZone)
            let days = try #require(race.days(in: timeZone))
            #expect(days.upperBound.start(in: .gmt).timeIntervalSince(days.lowerBound.start(in: .gmt)) == 2 * 86400)
        }
    }

    @Test func matchesThePublishedLocalTimes() throws {
        #expect(
            try localTimes(race("Bahrain Grand Prix")) == [
                "03-12 14:30", "03-12 18:30", "03-13 15:00", "03-13 19:00", "03-14 18:00",
            ])
        // The clocks go back in Melbourne between qualifying and the race.
        let australia = try race("Australian Grand Prix")
        #expect(
            try localTimes(australia) == ["04-02 12:30", "04-02 16:30", "04-03 12:00", "04-03 16:00", "04-04 15:00"])
        #expect(australia.sessions[4].time.start! == australia.sessions[3].time.start! + 24 * 3600)
        // The race is on a Saturday there, which is already Sunday in UTC.
        #expect(
            try localTimes(race("Las Vegas Grand Prix")) == [
                "11-18 16:30", "11-18 20:00", "11-19 16:30", "11-19 20:00", "11-20 20:00",
            ])
        #expect(try race("Las Vegas Grand Prix").raceTime == .at(date("2027-11-21T04:00:00Z")))
    }
}
