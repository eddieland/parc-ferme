import Foundation
import Testing

@testable import ParcFermeKit

/// Reminders for the races of other series: only what somebody asks for, by day and by night.
struct BigRaceReminderTests: AlarmPlanning {
    private static let long = BigRace.sample("Long", start: "2030-03-09T15:00:00Z", length: .hours(24))
    private static let other = BigRace.sample("Other", start: "2030-03-09T02:00:00Z", length: .hours(24))
    private static let dayOnly = BigRace.sample("Quiet", start: "2030-03-09", length: .about(hours: 4))
    private static let all = [other, long, dayOnly]
    /// Its race is at night, months later.
    private var season: Season { race("2030-06-10T01:00:00Z") }

    private func plan(
        _ settings: ReminderSettings, _ bigRaces: [BigRace] = all, record: ReminderRecord = ReminderRecord(),
        access: ReminderAccess = ReminderAccess(canNotify: true, canSetAlarms: true),
        at now: String = "2030-03-08T12:00:00Z"
    ) -> ReminderPlan {
        ReminderPlan(
            season: season, bigRaces: bigRaces, settings: settings, record: record, access: access, isOpen: false,
            now: date(now), timeZone: london, locale: Locale(identifier: "en_US"))
    }

    /// With the notifications for the Grands Prix off, unless a test turns them on.
    private func asking(_ reminder: BigRaceReminder, for race: BigRace = long) -> ReminderSettings {
        settings { settings in
            settings.notifies = false
            settings.setReminder(reminder, for: race)
        }
    }

    @Test func nothingComesUnasked() {
        // Not even with everything on that there is for the Grands Prix.
        let everything = settings { settings in
            settings.followed = Set(SessionGroup.allCases)
            settings.offersInEvening = true
            settings.acceptAll(like: reference(season))
        }
        let result = plan(everything)
        #expect(result.alarms.map(\.raceName) == ["Example Grand Prix"])
        #expect(result.notifications.allSatisfy { !$0.body.contains("Long") && !$0.body.contains("Other") })
        #expect(result.nights.count == 1)
    }

    @Test func aNotificationComesBeforeTheRaceThatWasAskedFor() {
        let result = plan(asking(.notification))
        #expect(result.notifications.map(\.title) == ["Race in 15 minutes"])
        // It is the only one, and nothing has to follow it.
        #expect(result.notifications.map(\.body) == ["Long"])
        #expect(result.notifications.map(\.fireDate) == [date("2030-03-09T14:45:00Z")])
        #expect(result.alarms.isEmpty)
        #expect(result.notificationDate(for: Self.long) == date("2030-03-09T14:45:00Z"))
        #expect(result.notificationDate(for: Self.other) == nil)
        // Once.
        let later = plan(asking(.notification), record: applied(result), at: "2030-03-09T14:46:00Z")
        #expect(later.notifications.isEmpty)
        #expect(
            plan(asking(.notification), access: ReminderAccess(canNotify: false, canSetAlarms: true))
                .notifications.isEmpty)
    }

    /// Unlike one for a session, which has a notification while the person is awake.
    @Test(arguments: [(long, "2030-03-09T14:45:00Z"), (other, "2030-03-09T01:45:00Z")])
    func anAlarmRingsByDayAndByNight(race: BigRace, rings: String) {
        var choices = asking(.alarm, for: race)
        choices.notifies = true
        let result = plan(choices)
        #expect(result.alarms.map(\.fireDate) == [date(rings)])
        #expect(result.alarms.map(\.title) == ["Race in 15 minutes: \(race.name)"])
        #expect(result.notifications.allSatisfy { $0.body != race.name })
        // The next run has nothing to say about it.
        let again = plan(choices, record: applied(result), at: "2030-03-08T13:00:00Z")
        #expect(again.alarms == result.alarms && again.changes.isEmpty)
        // And it does not ring twice.
        #expect(plan(choices, record: applied(result), at: "2030-03-09T14:50:00Z").alarms.isEmpty)
    }

    @Test func aNotificationComesWhereAlarmsAreRefused() {
        let result = plan(asking(.alarm), access: ReminderAccess(canNotify: true, canSetAlarms: false))
        #expect(result.alarms.isEmpty && result.isUnset(Self.long))
        #expect(result.notifications.count == 1)
        #expect(result.notifications.first?.body.hasPrefix("Long. The alarm could not be set.") == true)
    }

    @Test(arguments: [BigRaceReminder.notification, .alarm])
    func aRaceWithoutATimeHasNone(reminder: BigRaceReminder) {
        let result = plan(asking(reminder, for: Self.dayOnly))
        #expect(result.alarms.isEmpty && result.notifications.isEmpty && result.changes.isEmpty)
    }

    @Test func theLastChoiceCounts() {
        var choices = ReminderSettings()
        #expect(choices.reminder(for: Self.long) == .off)
        for reminder in [BigRaceReminder.alarm, .notification, .alarm, .off] {
            choices.setReminder(reminder, for: Self.long)
            #expect(choices.reminder(for: Self.long) == reminder)
            #expect(choices.reminder(for: Self.other) == .off)
        }
        // The alarms' own screen removes one like this.
        choices.setReminder(.alarm, for: Self.long)
        choices.answer(false, for: Self.long.reference)
        #expect(choices.reminder(for: Self.long) == .off)
    }

    @Test func choicesAreSaved() throws {
        for reminder in [BigRaceReminder.alarm, .notification] {
            let data = try JSONEncoder().encode(asking(reminder))
            #expect(try JSONDecoder().decode(ReminderSettings.self, from: data).reminder(for: Self.long) == reminder)
        }
        // From before there were any.
        #expect(try JSONDecoder().decode(ReminderSettings.self, from: Data("{}".utf8)) == ReminderSettings())
    }

    // MARK: What the app says about an alarm that is gone

    @Test func takingItBackIsNoNews() {
        let old = plan(asking(.alarm))
        #expect(old.alarms.count == 1)
        for reminder in [BigRaceReminder.off, .notification] {
            let result = plan(asking(reminder), record: applied(old))
            #expect(result.alarms.isEmpty && result.changes.isEmpty)
            #expect(result.notifications.allSatisfy { $0.kind == .session })
        }
    }

    /// The choice stays, so that the alarm comes back with the switch.
    @Test func turningTheBigRacesOffIsNoNewsEither() {
        let choices = asking(.alarm)
        let old = plan(choices)
        let off = plan(choices, [], record: applied(old))
        #expect(off.alarms.isEmpty && off.changes.isEmpty && off.notifications.isEmpty)
        let on = plan(choices, record: applied(off))
        #expect(on.alarms == old.alarms && on.changes.isEmpty)
    }

    /// The list only changes with the app.
    @Test func aCorrectedListMovesTheAlarmAndSaysSo() {
        let choices = asking(.alarm)
        let record = applied(plan(choices))
        let moved = BigRace.sample("Long", start: "2030-03-09T17:00:00Z", length: .hours(24))
        let result = plan(choices, [Self.other, moved], record: record)
        #expect(result.alarms.map(\.fireDate) == [date("2030-03-09T16:45:00Z")])
        #expect(result.changes.map(\.title) == ["Alarm moved"])

        let unknown = BigRace.sample("Long", start: "2030-03-09", length: .hours(24))
        #expect(plan(choices, [unknown], record: record).changes.first?.text.contains("time is not known") == true)
        #expect(plan(choices, [Self.other], record: record).changes.first?.text.contains("no longer") == true)
    }

    /// The bundled list is what the app plans with.
    @Test func everyKnownStartCanHaveAnAlarm() {
        for race in BigRace.bundled where !race.isCancelled {
            let now = race.day.adding(days: -2).noon(in: .gmt).formatted(.iso8601)
            let result = plan(asking(.alarm, for: race), BigRace.bundled, at: now)
            #expect(result.alarms.map(\.raceName) == (race.start.start == nil ? [] : [race.name]))
        }
    }

    /// The Grand Prix's alarm was refused, so it has a notification, and the big race's comes after that.
    @Test func theLastOneSaysSoWhenTheSeasonHasSomePlanned() {
        var choices = asking(.notification, for: .sample("Late", start: "2030-07-09T15:00:00Z", length: .hours(24)))
        choices.answer(true, for: reference(season))
        let result = plan(
            choices, [.sample("Late", start: "2030-07-09T15:00:00Z", length: .hours(24))],
            access: ReminderAccess(canNotify: true, canSetAlarms: false))
        #expect(result.notifications.count == 2)
        #expect(result.notifications.map { $0.body.contains("last one planned for now") } == [false, true])
    }

    @Test func theSameRaceOfTheNextYearIsAnotherOne() {
        let next = BigRace.sample("Long", start: "2031-03-08T15:00:00Z", length: .hours(24))
        let choices = asking(.alarm)
        #expect(choices.reminder(for: next) == .off)
        #expect(plan(choices, [Self.long, next]).alarms.map(\.start) == [date("2030-03-09T15:00:00Z")])
    }

    @Test func knowsWhetherANotificationIsStillToCome() {
        let choices = asking(.notification)
        #expect(choices.notifies(ofAnyOf: Self.all, at: date("2030-03-09T14:00:00Z")))
        #expect(!choices.notifies(ofAnyOf: Self.all, at: date("2030-03-09T15:00:00Z")))
        #expect(!choices.notifies(ofAnyOf: [], at: date("2030-03-09T14:00:00Z")))
        #expect(!asking(.alarm).notifies(ofAnyOf: Self.all, at: date("2030-03-09T14:00:00Z")))
    }
}
