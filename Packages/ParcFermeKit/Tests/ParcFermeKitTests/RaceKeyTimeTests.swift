import Foundation
import Testing

@testable import ParcFermeKit

struct RaceKeyTimeTests: AlarmPlanning {
    private static let coordinates = BigRace.Coordinates(
        latitude: 29.1853, longitude: -81.0708, source: URL(string: "https://example.com")!)

    private func endurance(_ start: String = "2027-01-30T18:40:00Z") -> BigRace {
        .sample(
            "Example 24 Hours", start: start, length: .hours(24), zone: "America/New_York",
            coordinates: Self.coordinates)
    }

    private func plan(
        _ race: BigRace, choices: ReminderSettings, record: ReminderRecord = ReminderRecord(),
        at now: String = "2027-01-29T12:00:00Z", canSetAlarms: Bool = true, season: Season? = nil
    ) -> ReminderPlan {
        ReminderPlan(
            season: season ?? .sample(), bigRaces: [race], settings: choices, record: record,
            access: ReminderAccess(canNotify: true, canSetAlarms: canSetAlarms), isOpen: false,
            now: date(now), timeZone: newYork, locale: Locale(identifier: "en_US"))
    }

    @Test func chosenTimesAreExactAndIndependent() throws {
        let race = endurance()
        var choices = ReminderSettings()
        #expect(plan(race, choices: choices).notifications.isEmpty)
        for keyTime in RaceKeyTime.allCases { choices.setReminder(.notification, for: race, keyTime: keyTime) }
        #expect(choices.reminder(for: race) == .off)
        let result = plan(race, choices: choices)
        #expect(
            result.notifications.map(\.fireDate) == [
                date("2027-01-30T18:40:00Z"), date("2027-01-30T22:46:00Z"),
                date("2027-01-31T11:44:00Z"), date("2027-01-31T18:25:00Z"),
            ])
        let saved = try JSONEncoder().encode(choices)
        #expect(try JSONDecoder().decode(ReminderSettings.self, from: saved) == choices)
        #expect(choices.notifies(ofAnyOf: [race], at: date("2027-01-31T10:00:00Z")))
    }

    @Test func absentStartAndCancellationHaveNoDeliveries() {
        let race = endurance()
        var choices = ReminderSettings()
        choices.setReminder(.alarm, for: race, keyTime: .last15Minutes)
        choices.setReminder(.notification, for: race, keyTime: .beforeSunrise)
        let dayOnly = endurance("2027-01-30")
        #expect(RaceKeyTime.allCases.allSatisfy { dayOnly.keyTimeDate(for: $0) == nil })
        for changed in [dayOnly, race.cancelled] {
            let result = plan(changed, choices: choices)
            #expect(result.notifications.isEmpty)
            #expect(result.alarms.isEmpty)
        }
    }

    @Test func replanMovesTimesAndKeepsAChosenAlarmByDay() {
        let race = endurance()
        var choices = ReminderSettings()
        choices.notifies = true
        choices.setReminder(.notification, for: race, keyTime: .beforeSunrise)
        choices.setReminder(.alarm, for: race, keyTime: .last15Minutes)
        let first = plan(race, choices: choices)
        let moved = endurance("2027-01-31T18:40:00Z")
        let result = plan(moved, choices: choices, record: applied(first), at: "2027-01-30T10:00:00Z")
        #expect(result.notificationDate(for: moved, keyTime: .beforeSunrise) == moved.keyTimeDate(for: .beforeSunrise))
        #expect(result.alarms.map(\.fireDate) == [date("2027-02-01T18:25:00Z")])
        #expect(result.changes.map(\.event) == [.moved])
        // The change waits for waking hours. The opted-in morning notification still comes before waking hours.
        #expect(result.notifications.first { $0.kind == .change }?.fireDate == date("2027-01-30T13:00:00Z"))
        let during = plan(race, choices: choices, at: "2027-01-31T11:45:00Z")
        #expect(during.notifications.isEmpty)
        #expect(during.alarms.map(\.fireDate) == [date("2027-01-31T18:25:00Z")])
    }

    @Test func movingTheRaceCanPutASolarReminderOutsideIt() {
        let race = endurance()
        var choices = ReminderSettings()
        choices.setReminder(.alarm, for: race, keyTime: .beforeSunset)
        let first = plan(race, choices: choices)
        #expect(first.alarms.count == 1)
        let moved = endurance("2027-01-30T22:50:00Z")
        let result = plan(moved, choices: choices, record: applied(first))
        #expect(result.alarms.isEmpty)
        #expect(result.changes.first?.reason == .dropped)
    }

    @Test(arguments: [BigRaceReminder.notification, .alarm])
    func oneDeliveryAtTheSameMinuteAndRefusedAlarmFallsBack(ordinary: BigRaceReminder) {
        let race = endurance()
        var choices = ReminderSettings()
        choices.lead = 0
        choices.alarmLead = 0
        choices.setReminder(ordinary, for: race)
        choices.setReminder(.alarm, for: race, keyTime: .start)
        let result = plan(race, choices: choices)
        #expect(result.alarms.count == 1 && result.notifications.isEmpty)
        #expect(result.alarmDate(for: race, keyTime: .start) == race.keyTimeDate(for: .start))
        let refused = plan(race, choices: choices, canSetAlarms: false)
        #expect(refused.alarms.isEmpty && refused.notifications.count == 1)
        #expect(refused.isUnset(race, keyTime: .start) && refused.isUnsetNotified)
        #expect(refused.notificationDate(for: race, keyTime: .start) == race.keyTimeDate(for: .start))
    }

    @Test func aFullQueueCountsAKeyTimeOnce() {
        let race = endurance()
        let first = date("2027-01-02T10:00:00Z")
        let races: [Race] = (0..<70).map { index in
            let start = first.addingTimeInterval(Double(index) * 3600)
            return .sample("Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: start.formatted(.iso8601)])
        }
        let season = Season(year: 2_027, races: races, source: .bundled(Day("2026-12-01")!))
        var choices = ReminderSettings()
        choices.notifies = true
        choices.lead = 0
        choices.setReminder(.notification, for: race)
        choices.setReminder(.notification, for: race, keyTime: .start)
        let result = plan(race, choices: choices, at: "2027-01-01T00:00:00Z", season: season)
        #expect(result.notifications.count == ReminderPlan.limit && result.left == 7)
        #expect(result.isWaiting(race, keyTime: .start))
    }
}
