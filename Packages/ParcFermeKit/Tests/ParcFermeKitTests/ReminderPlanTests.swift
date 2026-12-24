import Foundation
import Testing

@testable import ParcFermeKit

struct ReminderPlanTests {
    private func settings(_ change: ((inout ReminderSettings) -> Void)? = nil) -> ReminderSettings {
        var settings = ReminderSettings()
        settings.notifies = true
        change?(&settings)
        return settings
    }

    private func plan(
        _ season: Season, _ settings: ReminderSettings? = nil, record: ReminderRecord = ReminderRecord(),
        canNotify: Bool = true, at now: String = "2030-01-01T00:00:00Z"
    ) -> ReminderPlan {
        ReminderPlan(
            season: season, bigRaces: [], settings: settings ?? self.settings(), record: record,
            access: ReminderAccess(canNotify: canNotify, canSetAlarms: true), isOpen: false, now: date(now),
            timeZone: .gmt)
    }

    /// The record after this plan was applied.
    private func applied(_ plan: ReminderPlan, to record: ReminderRecord = ReminderRecord()) -> ReminderRecord {
        var record = record
        record.notifications = plan.notifications
        return record
    }

    private func race(_ time: String, status: Race.Status = .scheduled) -> Season {
        var race = Race.sample(times: [.race: time])
        race.status = status
        return .sample(race)
    }

    // MARK: What is followed

    @Test func nothingComesUntilItIsTurnedOnAndAllowed() {
        let season = race("2030-05-05T13:00:00Z")
        #expect(plan(season, ReminderSettings()).notifications.isEmpty)
        #expect(plan(season, canNotify: false).notifications.isEmpty)
        #expect(plan(season).notifications.map(\.fireDate) == [date("2030-05-05T12:45:00Z")])
    }

    @Test func aSprintWeekendHasOneForEachSessionThatIsFollowed() {
        let season = Season.sample(
            .sample(times: [
                .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
                .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
            ]))
        #expect(
            plan(season).notifications.map(\.title) == [
                "Sprint in 15 minutes", "Qualifying in 15 minutes", "Race in 15 minutes",
            ])
        let all = plan(season, settings { $0.followed = Set(SessionGroup.allCases) })
        #expect(all.notifications.count == 5)
        #expect(all.notifications.first?.title == "Practice 1 in 15 minutes")
        #expect(plan(season, settings { $0.followed = [] }).notifications.isEmpty)
    }

    @Test(arguments: [
        (60, "Race in 1 hour", "2030-05-05T12:00:00Z"), (5, "Race in 5 minutes", "2030-05-05T12:55:00Z"),
        (0, "Race starts now", "2030-05-05T13:00:00Z"),
    ])
    func comesAsLongBeforeAsChosen(lead: Int, title: String, time: String) {
        let result = plan(race("2030-05-05T13:00:00Z"), settings { $0.lead = lead }).notifications
        #expect(result.map(\.title) == [title])
        #expect(result.map(\.fireDate) == [date(time)])
    }

    @Test func aSessionWithoutATimeAndACancelledRaceHaveNone() {
        #expect(plan(race("2030-05-05")).notifications.isEmpty)
        #expect(plan(race("2030-05-05T13:00:00Z", status: .cancelled)).notifications.isEmpty)
    }

    @Test func aRaceThatIsNotConfirmedSaysSo() {
        let result = plan(race("2030-05-05T13:00:00Z", status: .notConfirmed)).notifications
        #expect(result.map(\.body).first?.hasPrefix("Example Grand Prix. Not confirmed.\n") == true)
    }

    // MARK: Changes

    @Test func movesWithTheSession() {
        let before = plan(race("2030-05-05T13:00:00Z"))
        let after = plan(race("2030-05-05T15:00:00Z"), record: applied(before), at: "2030-05-05T09:00:00Z")
        #expect(after.notifications.map(\.fireDate) == [date("2030-05-05T14:45:00Z")])
        #expect(after.notifications.map(\.id) == before.notifications.map(\.id))
    }

    @Test func neverComesTwiceForTheSameStart() {
        let season = race("2030-05-05T13:00:00Z")
        let sent = applied(plan(season))
        // The first one came at 12:45. A shorter choice made after that changes nothing.
        let shorter = settings { $0.lead = 5 }
        #expect(plan(season, shorter, record: sent, at: "2030-05-05T12:50:00Z").notifications.isEmpty)
        #expect(plan(season, shorter, record: sent, at: "2030-05-05T12:44:00Z").notifications.count == 1)
        // Nor if the race has another name or circuit by now.
        let renamed = Season.sample(
            .sample("Example Grand Prix in Town", circuit: "other", times: [.race: "2030-05-05T13:00:00Z"]))
        #expect(plan(renamed, shorter, record: sent, at: "2030-05-05T12:50:00Z").notifications.isEmpty)
        // A delay is news.
        let delayed = race("2030-05-05T14:00:00Z")
        #expect(
            plan(delayed, record: sent, at: "2030-05-05T12:50:00Z").notifications.map(\.fireDate)
                == [date("2030-05-05T13:45:00Z")])
    }

    @Test func takesTheNextShorterChoiceIfTheChosenOneHasPassed() {
        let season = race("2030-05-05T13:00:00Z")
        #expect(
            plan(season, settings { $0.lead = 60 }, at: "2030-05-05T12:40:00Z").notifications.map(\.title)
                == ["Race in 15 minutes"])
        #expect(plan(season, at: "2030-05-05T12:58:00Z").notifications.map(\.title) == ["Race starts now"])
        #expect(plan(season, at: "2030-05-05T13:00:00Z").notifications.isEmpty)
    }

    @Test func leavesAloneWhatIsAboutToCome() {
        let season = race("2030-05-05T13:00:00Z")
        let pending = applied(plan(season))
        let due = "2030-05-05T12:44:58Z"
        #expect(plan(season, record: pending, at: due).notifications == pending.notifications)
        // It would be too late to give this one to iOS now.
        #expect(plan(season, at: due).notifications.map(\.title) == ["Race in 10 minutes"])
    }

    // MARK: The limit

    /// A race every day at 13:00.
    private func longSeason(_ count: Int) -> Season {
        Season(
            year: 2_030,
            races: (0..<count).map { index in
                let start = date("2030-01-02T13:00:00Z").addingTimeInterval(Double(index) * 24 * 3600)
                return .sample(
                    "Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: start.formatted(.iso8601)])
            }, source: .bundled(Day("2029-12-01")!))
    }

    @Test func holdsTheNextOnesAndSaysWhenThatIsTheLast() throws {
        let result = plan(longSeason(100))
        #expect(result.notifications.count == 64)
        #expect(result.left == 36)
        #expect(result.notifications.first?.body == "Race 0 Grand Prix")
        let last = try #require(result.notifications.last)
        #expect(last.body.hasPrefix("Race 63 Grand Prix\n"))
        #expect(last.body.contains("Open the app to get more"))
        #expect(!result.notifications.dropLast().contains { $0.body.contains("Open the app") })
    }

    @Test func fillsUpAsTheyCome() {
        let season = longSeason(100)
        let first = plan(season)
        let later = plan(season, record: applied(first), at: "2030-01-12T12:50:00Z")
        #expect(later.notifications.first?.body == "Race 11 Grand Prix")
        #expect(later.notifications.count == 64)
        #expect(later.notifications.filter { $0.body.contains("Open the app") }.count == 1)
        let end = plan(season, record: applied(later), at: "2030-03-01T00:00:00Z")
        #expect(end.left == 0)
        // The next season may not be known yet, so the last one still says so.
        #expect(end.notifications.filter { $0.body.contains("Open the app") } == end.notifications.suffix(1))
    }

    @Test func theUsualChoicesFitAWholeSeason() throws {
        let season = try #require(SeasonStore(folder: URL(filePath: "/does-not-exist")).season(year: 2_027))
        let result = plan(season, at: "2027-01-01T00:00:00Z")
        #expect(result.notifications.count == 58)
        #expect(result.left == 0)
        // Each at its usual time, whatever time that is where the person lives.
        #expect(result.notifications.allSatisfy { $0.fireDate.addingTimeInterval(15 * 60) == $0.marks.first?.start })
    }
}
