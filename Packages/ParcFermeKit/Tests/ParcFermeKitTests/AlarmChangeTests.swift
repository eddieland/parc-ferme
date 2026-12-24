import Foundation
import Testing

@testable import ParcFermeKit

/// What happens to an alarm when the season, the place or the choices change.
struct AlarmChangeTests: AlarmPlanning {
    @Test func aMovedRaceMovesTheAlarmAndSaysSo() throws {
        let before = race(atNight)
        let choices = yes(before)
        let old = plan(before, choices)
        let result = plan(race("2030-03-10T03:00:00Z"), choices, record: applied(old))
        #expect(result.alarms.map(\.fireDate) == [date("2030-03-10T02:45:00Z")])
        // Another ID, so that the old alarm is cancelled.
        #expect(result.alarms.map(\.id) != old.alarms.map(\.id))
        let change = try #require(result.changes.first)
        #expect(result.changes.count == 1)
        #expect(change.title == "Alarm moved")
        #expect(change.text.contains("Saturday night, at 3:00\u{202F}AM on Sunday, March 10"))
        // The app is closed and it is noon: a notification tells it at once, and only once.
        #expect(result.notifications.map(\.kind) == [.change])
        let later = plan(
            race("2030-03-10T03:00:00Z"), choices, record: applied(result), at: "2030-03-08T12:05:00Z")
        #expect(later.notifications.isEmpty)
        #expect(later.changes.count == 1)
    }

    @Test func anOpenAppShowsTheChangeItself() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(race("2030-03-10T03:00:00Z"), yes(before), record: applied(old), isOpen: true)
        #expect(result.changes.count == 1)
        #expect(result.notifications.isEmpty)
    }

    @Test func aChangeDoesNotWakeAnyone() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(
            race("2030-03-11T03:00:00Z"), yes(before), record: applied(old), at: "2030-03-09T02:00:00Z")
        #expect(result.notifications.map(\.fireDate) == [date("2030-03-09T08:00:00Z")])
    }

    @Test func aRaceMovedToTheDayHasANotificationInstead() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(race("2030-03-10T13:00:00Z"), yes(before), record: applied(old))
        #expect(result.alarms.isEmpty)
        #expect(result.notifications.map(\.kind) == [.change, .session])
        #expect(result.changes.map(\.title) == ["Alarm removed"])
        #expect(result.changes.first?.text.hasSuffix("so you get a notification instead.") == true)
        // Without notifications the yes still counts.
        let silent = yes(before) { $0.notifies = false }
        #expect(
            plan(race("2030-03-10T13:00:00Z"), silent, record: applied(old)).alarms.map(\.fireDate)
                == [date("2030-03-10T12:45:00Z")])
    }

    @Test func aCancelledRaceHasNoAlarm() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(race(atNight, status: .cancelled), yes(before), record: applied(old))
        #expect(result.alarms.isEmpty)
        #expect(result.changes.map(\.text) == ["Race, Example Grand Prix: the race is cancelled."])
        // It is back on after all.
        let back = plan(before, yes(before), record: applied(result), at: "2030-03-08T13:00:00Z")
        #expect(back.alarms.count == 1)
        #expect(back.changes.map(\.title) == ["Alarm set again"])
    }

    @Test func aRaceThatIsGoneHasNoAlarm() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let other = Season.sample(.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-02T13:00:00Z"]))
        let result = plan(other, yes(before), record: applied(old))
        #expect(result.alarms.isEmpty)
        #expect(result.changes.map(\.title) == ["Alarm removed"])
    }

    @Test func aRaceThatIsNotConfirmedKeepsItsAlarmAndSaysSo() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(race(atNight, status: .notConfirmed), yes(before), record: applied(old))
        #expect(result.alarms.map(\.title) == ["Race in 15 minutes: Example Grand Prix (not confirmed)"])
        #expect(result.alarms.map(\.fireDate) == old.alarms.map(\.fireDate))
        #expect(result.changes.map(\.title) == ["Not confirmed"])
        // The note goes when the race is confirmed again.
        #expect(plan(before, yes(before), record: applied(result)).changes.isEmpty)
    }

    @Test func aSessionThatLosesItsTimeLosesItsAlarmUntilItHasOne() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let result = plan(race("2030-03-10"), yes(before), record: applied(old))
        #expect(result.alarms.isEmpty)
        #expect(result.changes.first?.text.contains("its time is not known any more") == true)
        let known = plan(race("2030-03-10T02:00:00Z"), yes(before), record: applied(result), at: "2030-03-08T13:00:00Z")
        #expect(known.alarms.map(\.fireDate) == [date("2030-03-10T01:45:00Z")])
        #expect(known.changes.map(\.title) == ["Alarm set again"])
    }

    @Test func aNewNameOrCircuitKeepsTheYes() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        for new in [
            Season.sample(.sample("Example Grand Prix", circuit: "elsewhere", times: [.race: atNight])),
            Season.sample(.sample("Town Grand Prix", circuit: "example", times: [.race: atNight])),
        ] {
            let result = plan(new, yes(before), record: applied(old))
            #expect(result.alarms.map(\.fireDate) == old.alarms.map(\.fireDate))
            #expect(result.changes.isEmpty)
        }
    }

    @Test func travelTurnsNightIntoDayAndBack() {
        // 1:00 AM in London is noon in Sydney.
        let season = race(atNight)
        let old = plan(season, yes(season))
        let away = plan(season, yes(season), record: applied(old), in: sydney)
        #expect(away.alarms.isEmpty)
        #expect(away.notifications.filter { $0.kind == .session }.map(\.fireDate) == [date("2030-03-10T00:45:00Z")])
        #expect(away.changes.map(\.title) == ["Alarm removed"])
        // Back before the person gets up in Sydney and hears of it, nothing has happened.
        let soon = plan(season, yes(season), record: applied(away), at: "2030-03-08T20:00:00Z")
        #expect(soon.alarms == old.alarms && soon.changes.isEmpty)
        let home = plan(season, yes(season), record: applied(away), at: "2030-03-08T21:30:00Z")
        #expect(home.alarms.map(\.fireDate) == [date("2030-03-10T00:45:00Z")])
        #expect(!home.notifications.contains { $0.kind == .session })
        #expect(home.changes.map(\.title) == ["Alarm set again"])
        // The same instant in another zone where it is night too is the same alarm, without a word.
        let night = plan(season, yes(season), record: applied(old), in: zone("Europe/Paris"))
        #expect(night.alarms == old.alarms)
        #expect(night.changes.isEmpty)
    }

    @Test func theOwnChoicesNeedNoNotice() {
        let season = race(atNight)
        let old = applied(plan(season, yes(season)))
        let removed = plan(season, settings { $0.answer(false, for: reference(season)) }, record: old)
        #expect(removed.alarms.isEmpty)
        #expect(removed.changes.isEmpty)
        let shorter = plan(season, yes(season) { $0.alarmLead = 5 }, record: old)
        #expect(shorter.alarms.map(\.fireDate) == [date("2030-03-10T00:55:00Z")])
        #expect(shorter.changes.isEmpty)
        // Removing the alarm also settles what was said about it before.
        let moved = applied(plan(race("2030-03-10T03:00:00Z"), yes(season), record: old))
        let settled = plan(
            race("2030-03-10T03:00:00Z"), settings { $0.answer(false, for: reference(season)) }, record: moved)
        #expect(settled.changes.isEmpty)
    }

    @Test func neverRingsTwiceForTheSameStart() {
        let season = race(atNight)
        let old = applied(plan(season, yes(season)))
        // It rang at 0:45. A shorter choice after that changes nothing.
        let after = plan(season, yes(season) { $0.alarmLead = 5 }, record: old, at: "2030-03-10T00:46:00Z")
        #expect(after.alarms.isEmpty)
        #expect(after.notifications.isEmpty)
        #expect(after.nights.isEmpty)
        // A delay is news.
        let delayed = plan(race("2030-03-10T02:00:00Z"), yes(season), record: old, at: "2030-03-10T00:50:00Z")
        #expect(delayed.alarms.map(\.fireDate) == [date("2030-03-10T01:45:00Z")])
    }

    @Test func aRemovalIsToldForAWeekAfterTheSession() {
        let before = race(atNight)
        let old = plan(before, yes(before))
        let cancelled = race(atNight, status: .cancelled)
        let record = applied(plan(cancelled, yes(before), record: applied(old)))
        #expect(plan(cancelled, yes(before), record: record, at: "2030-03-16T12:00:00Z").changes.count == 1)
        #expect(plan(cancelled, yes(before), record: record, at: "2030-03-18T12:00:00Z").changes.isEmpty)
    }

    /// What the app says about a moved alarm is right after the next choice or flight too.
    @Test func aChangeNamesTheTimeTheAlarmRingsNow() throws {
        let before = race(atNight)
        let moved = race("2030-03-10T03:00:00Z")
        let record = applied(plan(moved, yes(before), record: applied(plan(before, yes(before)))))
        let longer = try #require(plan(moved, yes(before) { $0.alarmLead = 60 }, record: record).changes.first)
        #expect(longer.title == "Alarm moved")
        #expect(longer.text.hasSuffix("The alarm rings at 2:00\u{202F}AM."))
        let paris = try #require(plan(moved, yes(before), record: record, in: zone("Europe/Paris")).changes.first)
        #expect(paris.text.contains("at 4:00\u{202F}AM on Sunday"))
        #expect(paris.text.hasSuffix("The alarm rings at 3:45\u{202F}AM."))
    }

    @Test func aChangeWaitsForTheMorningWhereThePersonIsNow() {
        let before = race("2030-03-12T01:00:00Z")
        let moved = race("2030-03-12T03:00:00Z")
        let old = applied(plan(before, yes(before)))
        let first = plan(moved, yes(before), record: old, at: "2030-03-09T02:00:00Z")
        #expect(first.notifications.map(\.fireDate) == [date("2030-03-09T08:00:00Z")])
        // 8:00 in London is 3:00 in New York, where they get up five hours later.
        let away = plan(moved, yes(before), record: applied(first), at: "2030-03-09T03:00:00Z", in: newYork)
        #expect(away.notifications.filter { $0.kind == .change }.map(\.fireDate) == [date("2030-03-09T13:00:00Z")])
    }

    @Test func aChangeSurvivesANewName() {
        let before = race(atNight)
        let record = applied(
            plan(race("2030-03-10T03:00:00Z"), yes(before), record: applied(plan(before, yes(before)))))
        let renamed = Season.sample(
            .sample("Town Grand Prix", circuit: "example", times: [.race: "2030-03-10T03:00:00Z"]))
        let result = plan(renamed, yes(before), record: record)
        #expect(result.changes.map(\.title) == ["Alarm moved"])
        #expect(result.changes.first?.text.hasPrefix("Race, Town Grand Prix") == true)
    }

    @Test func anOwnLeadSurvivesANewName() {
        let before = race(atNight)
        let own = settings { $0.answer(true, for: reference(before), lead: 60) }
        let renamed = Season.sample(.sample("Town Grand Prix", circuit: "example", times: [.race: atNight]))
        let result = plan(renamed, own)
        #expect(result.alarms.map(\.fireDate) == [date("2030-03-10T00:00:00Z")])
        #expect(result.alarmLeads[reference(renamed)] == 60)
    }

    /// With a yes for this race alone, and with one for all like it.
    @Test(arguments: [false, true])
    func aRaceThatComesBackHasItsAlarmAgain(isRule: Bool) {
        let before = race(atNight)
        let choices = isRule ? settings { $0.acceptAll(like: reference(before)) } : yes(before)
        let other = Season.sample(.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-02T13:00:00Z"]))
        let gone = applied(plan(other, choices, record: applied(plan(before, choices))))
        #expect(plan(before, choices, record: gone).changes.isEmpty)
        let still = applied(plan(other, choices, record: gone, at: "2030-03-08T13:00:00Z"))
        #expect(still.changes.map(\.title) == ["Alarm removed"])
        let back = plan(before, choices, record: still, at: "2030-03-08T14:00:00Z")
        #expect(back.alarms.count == 1)
        #expect(back.changes.map(\.title) == ["Alarm set again"])
    }

    @Test func aRaceMovedAndNotConfirmedSaysBoth() {
        let before = race(atNight)
        let result = plan(
            race("2030-03-10T03:00:00Z", status: .notConfirmed), yes(before), record: applied(plan(before, yes(before)))
        )
        #expect(result.changes.map(\.title) == ["Alarm moved"])
        #expect(result.changes.first?.text.hasSuffix("The race is not confirmed.") == true)
    }

    @Test func aRaceBackAtATimeThatRangSaysSo() {
        let before = race(atNight)
        let rang = plan(
            race("2030-03-10T03:00:00Z"), yes(before), record: applied(plan(before, yes(before))),
            at: "2030-03-10T00:50:00Z")
        var record = applied(rang)
        record.rang = [mark(of: reference(before), atNight)]
        let result = plan(before, yes(before), record: record, at: "2030-03-10T00:52:00Z")
        #expect(result.alarms.isEmpty)
        #expect(
            result.changes.first?.text.hasSuffix("it is back at a time that the alarm has rung for already.") == true)
    }

    /// Without permission for notifications the change waits in the app.
    @Test func aChangeWithoutNotificationsIsStillShown() {
        let before = race(atNight)
        let access = ReminderAccess(canNotify: false, canSetAlarms: true)
        let result = plan(
            race(atNight, status: .cancelled), yes(before), record: applied(plan(before, yes(before))), access: access)
        #expect(result.notifications.isEmpty)
        #expect(result.changes.map(\.title) == ["Alarm removed"])
    }

    /// Told that a notification comes instead, or that the alarm comes back, the person has to hear that it does not.
    @Test(arguments: ["2030-03-10T13:00:00Z", "2030-03-10"])
    func aCancellationAfterARemovalIsNews(time: String) {
        let before = race(atNight)
        let removed = plan(race(time), yes(before), record: applied(plan(before, yes(before))))
        let told = applied(removed)
        let still = plan(race(time), yes(before), record: told, at: "2030-03-08T13:00:00Z")
        #expect(still.changes.map(\.text) == removed.changes.map(\.text))
        #expect(!still.notifications.contains { $0.kind == .change })
        let cancelled = plan(
            race(time, status: .cancelled), yes(before), record: applied(still), at: "2030-03-08T14:00:00Z")
        #expect(cancelled.changes.map(\.text) == ["Race, Example Grand Prix: the race is cancelled."])
        #expect(cancelled.notifications.map(\.kind) == [.change])
        let later = plan(
            race(time, status: .cancelled), yes(before), record: applied(cancelled), at: "2030-03-08T15:00:00Z")
        #expect(later.changes.count == 1)
        #expect(later.notifications.isEmpty)
    }

    /// After the session the reason stays as it was told: that it has started by then is no news.
    @Test func aRemovalKeepsItsReasonAfterTheSession() {
        let before = race(atNight)
        let day = race("2030-03-10T13:00:00Z")
        let removed = applied(plan(day, yes(before), record: applied(plan(before, yes(before)))))
        let after = plan(day, yes(before), record: removed, at: "2030-03-10T14:00:00Z")
        #expect(after.changes.map(\.text) == removed.changes.map(\.text))
        #expect(after.notifications.isEmpty)
    }
}
