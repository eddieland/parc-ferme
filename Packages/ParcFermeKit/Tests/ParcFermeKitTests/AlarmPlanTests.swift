import Foundation
import Testing

@testable import ParcFermeKit

/// When a session has an alarm.
struct AlarmPlanTests: AlarmPlanning {
    /// The notification comes at its usual time, also at night. The iPhone's Focus keeps it quiet.
    @Test func aSessionAtNightIsOfferedAndNothingIsSetWithoutAYes() {
        let result = plan(race(atNight), settings { $0.lead = 30 })
        #expect(result.alarms.isEmpty)
        #expect(result.notifications.map(\.fireDate) == [date("2030-03-10T00:30:00Z")])
        #expect(result.comingNights.map(\.answer) == [.open])
        #expect(result.comingNights.map(\.ringsAt) == [date("2030-03-10T00:45:00Z")])
    }

    @Test func aYesSetsAnAlarmAndNoNotification() throws {
        let season = race(atNight)
        let result = plan(season, yes(season))
        let alarm = try #require(result.alarms.first)
        #expect(result.alarms.count == 1)
        #expect(alarm.fireDate == date("2030-03-10T00:45:00Z"))
        #expect(alarm.title == "Race in 15 minutes: Example Grand Prix")
        #expect(result.notifications.isEmpty)
        #expect(result.comingNights.map(\.answer) == [.yes])
    }

    @Test func aNoSetsNothingAndIsRemembered() {
        let season = race(atNight)
        let result = plan(season, settings { $0.answer(false, for: reference(season)) })
        #expect(result.alarms.isEmpty)
        #expect(result.notifications.count == 1)
        #expect(result.comingNights.map(\.answer) == [.declined])
    }

    @Test func aRuleCoversOneKindInOneSeason() {
        let season = Season.sample(
            .sample(
                "First Grand Prix", circuit: "a",
                times: [
                    .qualifying: "2030-03-09T02:00:00Z", .race: "2030-03-10T01:00:00Z",
                ]),
            .sample("Second Grand Prix", circuit: "b", times: [.race: "2030-04-14T02:00:00Z"]),
            .sample("Third Grand Prix", circuit: "c", times: [.race: "2030-05-05T13:00:00Z"]))
        var all = settings { $0.acceptAll(like: reference(season)) }
        var result = plan(season, all)
        #expect(result.alarms.map(\.raceName) == ["First Grand Prix", "Second Grand Prix"])
        // The others have a notification.
        #expect(
            result.notifications.map(\.fireDate) == [date("2030-03-09T01:45:00Z"), date("2030-05-05T12:45:00Z")])
        // A no to one of them counts more than the rule.
        all.answer(false, for: reference(season, race: 1))
        result = plan(season, all)
        #expect(result.alarms.map(\.raceName) == ["First Grand Prix"])
        // The next season starts without a yes.
        let next = Season(year: 2_031, races: season.races, source: season.source)
        #expect(plan(next, all).alarms.isEmpty)
    }

    @Test func aRuleNeedsTheKindToBeFollowed() {
        let season = race(atNight)
        let all = settings { settings in
            settings.acceptAll(like: reference(season))
            settings.followed = []
        }
        #expect(plan(season, all).alarms.isEmpty)
    }

    @Test(arguments: [(60, "2030-03-10T00:00:00Z"), (0, "2030-03-10T01:00:00Z")])
    func ringsAsLongBeforeAsChosen(lead: Int, time: String) {
        let season = race(atNight)
        #expect(plan(season, yes(season) { $0.alarmLead = lead }).alarms.map(\.fireDate) == [date(time)])
        // Also for this one alone.
        let one = settings { $0.answer(true, for: reference(season), lead: lead) }
        #expect(plan(season, one).alarms.map(\.fireDate) == [date(time)])
    }

    @Test func aSessionByDayIsNotOffered() {
        let result = plan(race("2030-03-10T13:00:00Z"), settings())
        #expect(result.nights.isEmpty)
        #expect(result.notifications.count == 1)
    }

    @Test func practiceIsOnlyOfferedIfItIsFollowed() {
        let season = Season.sample(.sample(times: [.practice1: "2030-03-09T02:00:00Z", .race: atNight]))
        #expect(plan(season, settings()).nights.map(\.kind) == [.race])
        #expect(plan(season, settings { $0.followed.insert(.practice) }).nights.map(\.kind) == [.practice1, .race])
    }

    @Test func onlyTheComingWeekendIsAQuestion() {
        let season = Season.sample(
            .sample("First Grand Prix", circuit: "a", times: [.race: "2030-03-10T01:00:00Z"]),
            .sample("Second Grand Prix", circuit: "b", times: [.race: "2030-03-17T01:00:00Z"]))
        #expect(plan(season, settings()).comingNights.map(\.raceName) == ["First Grand Prix"])
        #expect(plan(season, settings()).nights.count == 2)
        #expect(plan(season, settings(), at: "2030-03-01T12:00:00Z").comingNights.isEmpty)
        #expect(plan(season, settings { $0.offersAlarms = false }).comingNights.isEmpty)
    }

    @Test func hoursThatCrossMidnightDecideWhatNightIs() {
        let late = settings { $0.wakingHours = WakingHours(start: 12 * 60, end: 3 * 60) }
        #expect(plan(race(atNight), late).nights.isEmpty)
        #expect(plan(race("2030-03-10T09:00:00Z"), late).nights.count == 1)
    }

    // MARK: Clock changes, with the published 2027 calendar

    private func published(_ circuit: String) throws -> Season {
        let season = try #require(SeasonStore(folder: URL(filePath: "/does-not-exist")).season(year: 2_027))
        return Season(year: 2_027, races: season.races.filter { $0.circuitID == circuit }, source: season.source)
    }

    /// The clocks go forward in New York on the morning of the race, and in the night between the sessions.
    @Test func bahrain2027IsRightForTheUnitedStates() throws {
        let season = try published("bahrain")
        let result = plan(season, settings(), at: "2027-03-08T12:00:00Z", in: newYork)
        // The Sprint is at 7:00 AM in winter time. The race is at 11:00 AM in summer time.
        #expect(result.nights.map(\.kind) == [.sprint])
        #expect(result.nights.map(\.start) == [date("2027-03-13T12:00:00Z")])
        let west = plan(season, settings(), at: "2027-03-08T12:00:00Z", in: zone("America/Los_Angeles"))
        // The race is at 8:00 AM there, which would be 7:00 AM and at night without the change.
        #expect(west.nights.map(\.kind) == [.sprint])
        #expect(
            west.notifications.map(\.fireDate) == [
                date("2027-03-13T11:45:00Z"), date("2027-03-13T15:45:00Z"), date("2027-03-14T14:45:00Z"),
            ])
    }

    /// The clocks go back in Melbourne in the night before the race. Seen from the US it is a night race.
    @Test func melbourne2027IsSaturdayNightInTheUnitedStates() throws {
        let season = try published("albert_park")
        let all = settings { $0.acceptAll(like: reference(season)) }
        let result = plan(season, all, at: "2027-03-30T12:00:00Z", in: newYork)
        let alarm = try #require(result.alarms.first)
        #expect(result.alarms.count == 1)
        #expect(alarm.start == date("2027-04-04T05:00:00Z"))
        #expect(
            alarm.start.nightText(in: newYork, locale: Locale(identifier: "en_US"))
                == "Saturday night, at 1:00\u{202F}AM on Sunday, April 4")
    }

    // MARK: When there can be no alarm

    @Test(arguments: [false, true])
    func aNotificationComesInItsPlace(isAllowed: Bool) throws {
        let season = race(atNight)
        var access = ReminderAccess(canNotify: true, canSetAlarms: isAllowed)
        if isAllowed { access.refused = Set(plan(season, yes(season)).alarms.map(\.id)) }
        let result = plan(season, yes(season), access: access)
        #expect(result.alarms.isEmpty)
        #expect(result.unset.map(\.fireDate) == [date("2030-03-10T00:45:00Z")])
        let notification = try #require(result.notifications.first)
        #expect(result.notifications.count == 1)
        #expect(notification.fireDate == date("2030-03-10T00:45:00Z"))
        #expect(notification.body.hasPrefix("Example Grand Prix. The alarm could not be set.\n"))
        #expect(result.isUnsetNotified)
        // It has come already, before the yes. Then there is none left to promise.
        var record = ReminderRecord()
        record.announced = [mark(of: reference(season), atNight)]
        #expect(!plan(season, yes(season), record: record, access: access).isUnsetNotified)
    }

    @Test func aPermissionTakenAwayIsSaid() {
        let season = race(atNight)
        let old = applied(plan(season, yes(season)))
        let result = plan(
            season, yes(season), record: old, access: ReminderAccess(canNotify: true, canSetAlarms: false))
        #expect(result.changes.map(\.title) == ["Alarm removed"])
        #expect(result.changes.first?.text.contains("alarms are off for this app") == true)
    }

    // MARK: The limit

    @Test func alarmsDoNotCountForTheLimitOfNotifications() {
        let races = (0..<100).map { index in
            let start = date("2030-01-02T01:00:00Z").addingTimeInterval(Double(index) * 24 * 3600)
            return Race.sample(
                "Race \(index) Grand Prix", circuit: "c\(index)",
                times: [
                    .qualifying: start.addingTimeInterval(12 * 3600).formatted(.iso8601),
                    .race: start.formatted(.iso8601),
                ])
        }
        let season = Season(year: 2_030, races: races, source: .bundled(Day("2029-12-01")!))
        let all = settings { $0.acceptAll(like: reference(season)) }
        let result = plan(season, all, at: "2030-01-01T12:00:00Z")
        #expect(result.alarms.count == 100)
        #expect(Set(result.alarms.map(\.id)).count == 100)
        #expect(result.notifications.count == 64)
        #expect(result.left == 36)
    }
}
