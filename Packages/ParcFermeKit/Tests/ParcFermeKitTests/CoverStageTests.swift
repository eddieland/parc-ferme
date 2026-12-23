import Foundation
import Testing

@testable import ParcFermeKit

struct CoverStageTests {
    /// Friday to Sunday, with the race on May 5.
    private let race = Race.sample(times: [
        .practice1: "2030-05-03T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
    ])

    /// The stages do not depend on `until`.
    private func next(_ race: Race) -> NextSession {
        NextSession(race: race, session: race.sessions[0], until: .distantFuture)
    }

    @Test(arguments: [
        ("2030-01-01", CoverStage.covered), ("2030-04-13", .covered), ("2030-04-14", .nose), ("2030-04-27", .nose),
        ("2030-04-28", .halo), ("2030-05-02", .halo), ("2030-05-03", .nearlyOff), ("2030-05-04", .nearlyOff),
        ("2030-05-05", .uncovered), ("2030-05-06", .uncovered),
    ])
    func followsTheCalendar(day: String, stage: CoverStage) {
        for time in ["00:00:00", "23:59:59"] {
            #expect(CoverStage(for: next(race), at: date("\(day)T\(time)Z"), in: .gmt) == stage)
        }
    }

    @Test func staysCoveredWithoutARace() {
        let now = date("2030-05-05T10:00:00Z")
        let noRace = next(.sample(times: [.practice1: "2030-05-05T13:00:00Z"]))
        for next in [nil, noRace] {
            #expect(CoverStage(for: next, at: now, in: .gmt) == .covered)
            #expect(CoverStage.nextChange(for: next, after: now, in: .gmt) == nil)
        }
    }

    @Test func usesThePublishedDateWhenTheTimeIsMissing() {
        let next = next(.sample(times: [.practice1: "2030-05-03", .race: "2030-05-05"]))
        let tokyo = zone("Asia/Tokyo")
        #expect(CoverStage(for: next, at: date("2030-05-04T14:59:59Z"), in: tokyo) == .nearlyOff)
        #expect(CoverStage(for: next, at: date("2030-05-04T15:00:00Z"), in: tokyo) == .uncovered)
    }

    @Test func raceDayIsTheViewersOwn() {
        // Saturday evening in Las Vegas is Sunday in London.
        let next = next(.sample(times: [.practice1: "2027-11-19T00:30:00Z", .race: "2027-11-21T04:00:00Z"]))
        let now = date("2027-11-20T12:00:00Z")
        #expect(CoverStage(for: next, at: now, in: zone("America/Los_Angeles")) == .uncovered)
        #expect(CoverStage(for: next, at: now, in: zone("Europe/London")) == .nearlyOff)
    }

    @Test func putsTheSheetBackOnWhenTheRaceStarts() {
        let later = Race.sample("Later Grand Prix", times: [.race: "2030-06-09T13:00:00Z"])
        let season = Season.sample(race, later)
        let start = date("2030-05-05T13:00:00Z")
        #expect(CoverStage(for: season.nextSession(after: start - 1), at: start - 1, in: .gmt) == .uncovered)
        #expect(CoverStage(for: season.nextSession(after: start), at: start, in: .gmt) == .covered)
    }

    @Test func stepsThroughEveryStageAtLocalMidnight() {
        // New York goes to summer time on March 14, 2027, the day the halo shows.
        let next = next(.sample(times: [.practice1: "2027-03-19T15:00:00Z", .race: "2027-03-21T15:00:00Z"]))
        let newYork = zone("America/New_York")
        var now = date("2027-01-01T12:00:00Z")
        var stages = [CoverStage(for: next, at: now, in: newYork)]
        var changes: [Date] = []
        while let change = CoverStage.nextChange(for: next, after: now, in: newYork) {
            #expect(CoverStage(for: next, at: change - 1, in: newYork) == stages.last)
            now = change
            changes.append(now)
            stages.append(CoverStage(for: next, at: now, in: newYork))
        }
        #expect(stages == CoverStage.allCases)
        #expect(
            changes == [
                date("2027-02-28T05:00:00Z"), date("2027-03-14T05:00:00Z"), date("2027-03-19T04:00:00Z"),
                date("2027-03-21T04:00:00Z"),
            ])
    }

    @Test func skipsAStageThatNeverShows() {
        // With one day of sessions, the weekend starts on race day.
        let next = next(.sample(times: [.race: "2030-05-05T13:00:00Z"]))
        let change = CoverStage.nextChange(for: next, after: date("2030-04-30T12:00:00Z"), in: .gmt)
        #expect(change == date("2030-05-05T00:00:00Z"))
    }
}
