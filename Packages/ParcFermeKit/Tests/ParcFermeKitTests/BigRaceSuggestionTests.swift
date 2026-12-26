import Foundation
import Testing

@testable import ParcFermeKit

struct BigRaceSuggestionTests: AlarmPlanning {
    private static let early = BigRace.sample("Early", start: "2030-03-09T15:00:00Z", length: .hours(24))
    private static let late = BigRace.sample("Late", start: "2030-03-10T15:00:00Z", length: .hours(24))

    private func card(
        at now: String, races: [BigRace] = [early], season: Season = .sample(),
        choices: ReminderSettings = ReminderSettings()
    ) -> (race: BigRace?, nextChange: Date?) {
        ReminderPlan.bigRaceSuggestion(
            season: season, bigRaces: races, settings: choices, now: date(now), timeZone: london)
    }

    private func suggestions(
        at now: String, races: [BigRace] = [early], season: Season = .sample(),
        record: ReminderRecord = ReminderRecord(), in timeZone: TimeZone? = nil, canNotify: Bool = true
    ) -> ReminderPlan {
        let choices = settings { choices in
            choices.notifiesOfBigRaceSuggestions = true
            choices.suggestsBigRaceReminders = false
        }
        return ReminderPlan(
            season: season, bigRaces: races, settings: choices, record: record,
            access: ReminderAccess(canNotify: canNotify, canSetAlarms: true), isOpen: false,
            now: date(now), timeZone: timeZone ?? london, locale: Locale(identifier: "en_US"))
    }

    @Test func theWeekBeforeTheStart() {
        let before = card(at: "2030-03-02T14:59:59Z")
        #expect(before.race == nil)
        #expect(before.nextChange == date("2030-03-02T15:00:00Z"))
        #expect(card(at: "2030-03-02T15:00:00Z").race == Self.early)
        #expect(card(at: "2030-03-09T14:59:59Z").race == Self.early)
        #expect(card(at: "2030-03-09T15:00:00Z").race == nil)
    }

    @Test func theGrandPrixHasTheDayBeforeItsSessionAndItsUsualLength() {
        let season = Season.sample(.sample(times: [.practice1: "2030-03-04T11:00:00Z"]))
        let before = card(at: "2030-03-03T10:59:59Z", season: season)
        #expect(before.race == Self.early)
        #expect(before.nextChange == date("2030-03-03T11:00:00Z"))
        #expect(card(at: "2030-03-03T11:00:00Z", season: season).race == nil)
        #expect(card(at: "2030-03-04T11:30:00Z", season: season).race == nil)
        #expect(card(at: "2030-03-04T12:00:00Z", season: season).race == Self.early)
        let during = suggestions(at: "2030-03-03T13:00:00Z", season: season)
        #expect(during.notifications.first?.fireDate == date("2030-03-04T12:00:00Z"))
    }

    @Test func aQuestionFollowsTheStartUntilItHasCome() {
        let now = "2030-03-01T10:00:00Z"
        let first = suggestions(at: now)
        let moved = BigRace.sample("Early", start: "2030-03-11T18:00:00Z", length: .hours(24))
        let next = suggestions(at: now, races: [moved], record: applied(first))
        #expect(next.notifications.first?.id == first.notifications.first?.id)
        #expect(next.notifications.first?.fireDate == date("2030-03-04T18:00:00Z"))
        #expect(card(at: "2030-03-03T12:00:00Z", races: [moved]).race == nil)
        let after = suggestions(at: "2030-03-03T12:00:00Z", races: [moved], record: applied(first))
        #expect(after.notifications.isEmpty)
    }

    @Test func anInterruptedSyncDoesNotAskTwice() {
        let first = suggestions(at: "2030-03-01T10:00:00Z")
        var interrupted = ReminderRecord()
        interrupted.expectSuggestions(in: first.notifications)
        let later = suggestions(at: "2030-03-03T12:00:00Z", record: interrupted)
        #expect(later.notifications.isEmpty)
    }

    @Test func aCancelledRaceOrOneWithoutATimeDoesNotHaveAQuestion() {
        let unknown = BigRace.sample("Early", start: "2030-03-09", length: .hours(24))
        let first = suggestions(at: "2030-03-01T10:00:00Z")
        for race in [Self.early.cancelled, unknown] {
            #expect(card(at: "2030-03-05T12:00:00Z", races: [race]).race == nil)
            let later = suggestions(at: "2030-03-01T11:00:00Z", races: [race], record: applied(first))
            #expect(later.notifications.isEmpty)
        }
    }

    @Test(arguments: [BigRaceReminder.alarm, .notification, .off])
    func aChoiceBeforeTheWeekCountsEvenIfTheStartMoves(_ reminder: BigRaceReminder) throws {
        var choices = ReminderSettings()
        choices.setReminder(reminder, for: Self.early)
        let saved = try JSONDecoder().decode(ReminderSettings.self, from: JSONEncoder().encode(choices))
        let moved = BigRace.sample("Early", start: "2030-03-09T18:00:00Z", length: .hours(24))
        #expect(saved.reminderChoice(for: moved) == reminder)
        #expect(card(at: "2030-03-05T10:00:00Z", races: [moved], choices: saved).race == nil)
    }

    @Test func aKeyTimeChoiceCountsToo() {
        var choices = ReminderSettings()
        choices.setReminder(.alarm, for: Self.early, keyTime: .start)
        #expect(card(at: "2030-03-05T10:00:00Z", choices: choices).race == nil)
    }

    @Test func theSwitchesAreIndependent() {
        var choices = ReminderSettings()
        #expect(choices.suggestsBigRaceReminders)
        #expect(!choices.notifiesOfBigRaceSuggestions)
        choices.suggestsBigRaceReminders = false
        #expect(card(at: "2030-03-05T10:00:00Z", choices: choices).race == nil)
        #expect(suggestions(at: "2030-03-01T10:00:00Z", canNotify: false).notifications.isEmpty)
        let first = suggestions(at: "2030-03-01T10:00:00Z")
        #expect(first.notifications.map(\.kind) == [.bigRaceSuggestion])
        let off = ReminderPlan(
            season: .sample(), bigRaces: [Self.early], settings: choices, record: applied(first),
            access: ReminderAccess(canNotify: true, canSetAlarms: true), isOpen: false,
            now: date("2030-03-02T10:00:00Z"), timeZone: london)
        #expect(off.notifications.isEmpty)
    }

    @Test func theNearestComesFirst() {
        let races = [Self.late, Self.early]
        let now = "2030-03-04T10:00:00Z"
        #expect(card(at: now, races: races).race == Self.early)
        var choices = ReminderSettings()
        choices.setReminder(.off, for: Self.early)
        #expect(card(at: now, races: races, choices: choices).race == Self.late)
        #expect(card(at: "2030-03-09T15:00:00Z", races: races).race == Self.late)
    }

    @Test func aQuestionJoinsItsRaceAboveTheNews() {
        let race = Self.early.id
        let other = Self.late.id
        #expect(BigRaceSuggestionPlacement(race: race, poster: race, row: nil) == .poster)
        #expect(BigRaceSuggestionPlacement(race: race, poster: nil, row: race) == .row)
        #expect(BigRaceSuggestionPlacement(race: race, poster: nil, row: nil) == .afterNews)
        #expect(BigRaceSuggestionPlacement(race: race, poster: other, row: race) == .afterNews)
        #expect(BigRaceSuggestionPlacement(race: race, poster: nil, row: other) == .afterNews)
    }

    @Test func followingTheSeriesStillOnlyOffersTheGreatRaces() throws {
        let races = BigRace.Series.wec.races
        let leMans = try #require(races.first { !$0.isForFollowersOnly })
        // Outside the macro, which takes no key path here.
        let firstForFollowers = races.first(where: \.isForFollowersOnly)
        let qatar = try #require(firstForFollowers)
        let near = qatar.day.adding(days: -1).noon(in: .gmt).formatted(.iso8601)
        #expect(card(at: near, races: races).race == nil)
        let week = leMans.day.adding(days: -1).noon(in: .gmt).formatted(.iso8601)
        #expect(card(at: week, races: races).race == leMans)
    }

    @Test func aNotificationWaitsUntilWakingHoursInTheViewersZone() throws {
        let race = BigRace.sample(start: "2030-03-17T08:00:00Z", length: .hours(24))
        let now = "2030-03-09T08:00:00Z"
        let here = try #require(suggestions(at: now, races: [race]).notifications.first)
        let there = try #require(suggestions(at: now, races: [race], in: newYork).notifications.first)
        #expect(here.fireDate == date("2030-03-10T08:00:00Z"))
        // The clocks in New York go forward that morning.
        #expect(there.fireDate == date("2030-03-10T12:00:00Z"))
        #expect(there.localTime?.hour == 8)
        #expect(there.localTime?.timeZone == nil)
    }

    @Test func aQuestionOnlyTakesASparePlace() {
        let races: [Race] = (0..<64).map { index in
            let start = date("2030-06-01T13:00:00Z") + Double(index) * 24 * 3600
            return .sample("Race \(index)", circuit: "c\(index)", times: [.race: start.formatted(.iso8601)])
        }
        let now = "2030-03-01T10:00:00Z"
        let source = Season.Source.bundled(Day("2029-12-01")!)
        let full = suggestions(at: now, season: Season(year: 2_030, races: races, source: source))
        #expect(full.notifications.count == 64)
        #expect(full.notifications.allSatisfy { $0.kind == .session })
        let room = Season(year: 2_030, races: Array(races.dropLast()), source: source)
        let partial = suggestions(at: now, races: [Self.late, Self.early], season: room)
        #expect(partial.notifications.count == 64)
        #expect(partial.notifications.filter { $0.kind == .bigRaceSuggestion }.map(\.title) == [Self.early.name])
    }
}
