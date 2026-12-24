import Foundation
import Testing

@testable import ParcFermeKit

/// What the app says about a start that has moved. The race was on Sunday at 3 PM in London, and it is Friday noon.
struct StartNewsTests: AlarmPlanning {
    private let old = "2030-03-10T15:00:00Z"
    private let friday = "2030-03-08T12:00:00Z"

    /// The race at its last time, after it had these before. Each was noticed a minute after the one before it.
    private func season(
        _ times: String..., status: Race.Status = .scheduled, noticed: String = "2030-03-08T11:50:00Z",
        others: [SessionKind: String] = [:]
    ) -> Season {
        var race = Race.sample(times: [.race: times[times.count - 1]])
        race.sessions += others.map { Session(kind: $0, time: .at(date($1))) }
        race.status = status
        let session = SessionReference(year: 2030, race: race, kind: .race)
        let before = status == .cancelled ? times[...] : times.dropLast()
        return Season(
            year: 2030, races: [race], source: .api(date(noticed)),
            moves: before.enumerated().map { index, time in
                StartMove(session: session, from: .at(date(time)), noticed: date(noticed) + 60 * Double(index))
            })
    }

    private func news(_ plan: ReminderPlan) -> [PlannedNotification] { plan.notifications.filter { $0.kind == .news } }

    @Test(arguments: [
        (
            "2030-03-10T13:30:00Z", "Race starts 1 hour, 30 minutes earlier",
            "Example Grand Prix: it now starts Sunday, March 10, at 1:30 PM, not at 3:00 PM."
        ),
        (
            "2030-03-10T16:00:00Z", "Race starts 1 hour later",
            "Example Grand Prix: it now starts Sunday, March 10, at 4:00 PM, not at 3:00 PM."
        ),
        (
            "2030-03-11T14:00:00Z", "Race starts 23 hours later",
            "Example Grand Prix: it now starts Monday, March 11, at 2:00 PM, not Sunday, March 10, at 3:00 PM."
        ),
        (
            "2030-03-11", "Race has no time yet",
            "Example Grand Prix: it is on Monday, March 11, not Sunday, March 10, at 3:00 PM. "
                + "The time is not known yet."
        ),
    ])
    func saysOnceWhatMovedAndByHowMuch(new: String, title: String, text: String) throws {
        let plan = plan(season(old, new), settings())
        let notification = try #require(news(plan).first)
        #expect(notification.title == title)
        #expect(notification.body.replacing("\u{202F}", with: " ") == text)
        #expect(notification.fireDate == date(friday) + 10)
        #expect(plan.news.map(\.title) == [title])
        // A run before it comes leaves it alone, and one after it has nothing more to say.
        let soon = self.plan(season(old, new), settings(), record: applied(plan), at: "2030-03-08T12:00:08Z")
        #expect(news(soon) == [notification])
        let later = self.plan(season(old, new), settings(), record: applied(soon), at: "2030-03-08T12:01:00Z")
        #expect(later.news.isEmpty && news(later).isEmpty)
    }

    @Test func aFarAwayTimeZoneHasItsOwnDay() throws {
        // In Sydney it is Monday, and the old start was on Monday too.
        let plan = plan(season(old, "2030-03-10T17:00:00Z"), settings(), in: sydney)
        let text = try #require(plan.news.first?.text.replacing("\u{202F}", with: " "))
        #expect(
            text == "Example Grand Prix: it now starts Sunday night, at 4:00 AM on Monday, March 11, not at 2:00 AM.")
    }

    @Test func theClocksDoNotCountForTheSameTimeOnAnotherDay() {
        // London goes to summer time in the night to Sunday, March 31.
        let (first, second) = (date("2030-03-30T15:00:00Z"), date("2030-03-31T14:00:00Z"))
        #expect(second.shift(from: first, in: london, locale: Locale(identifier: "en_US")) == "1 day later")
        #expect(first.shift(from: second, in: .gmt, locale: Locale(identifier: "en_US")) == "23 hours earlier")
        #expect(first.shift(from: first + 20, in: .gmt, locale: Locale(identifier: "en_US")) == nil)
    }

    @Test func twoMovesAreToldAsOne() {
        let twice = season(old, "2030-03-10T16:00:00Z", "2030-03-10T17:00:00Z")
        #expect(plan(twice, settings()).news.map(\.title) == ["Race starts 2 hours later"])
        // Whoever knows the first one hears about the second one only.
        let told = plan(
            season(old, "2030-03-10T16:00:00Z"), settings(),
            record: applied(plan(season(old, "2030-03-10T16:00:00Z"), settings())), at: "2030-03-08T11:51:00Z")
        let record = applied(told).advanced(to: date("2030-03-08T12:01:00Z"), canNotify: true)
        #expect(
            plan(twice, settings(), record: record, at: "2030-03-08T12:02:00Z").news.map(\.title) == [
                "Race starts 1 hour later"
            ])
    }

    @Test func aStartThatIsBackIsToldOnlyToWhoeverKnowsTheOther() {
        let back = season(old, "2030-03-10T16:00:00Z", old)
        #expect(plan(back, settings()).news.isEmpty)
        let first = plan(season(old, "2030-03-10T16:00:00Z"), settings(), at: "2030-03-08T11:50:10Z")
        #expect(
            plan(back, settings(), record: applied(first)).news.map(\.title) == ["Race starts 1 hour earlier"])
    }

    @Test func aCancelledRaceIsToldOnceForAllItsSessions() {
        let times = [SessionKind.practice1: "2030-03-08T15:00:00Z", .qualifying: "2030-03-09T15:00:00Z"]
        let race = season(old, status: .cancelled, others: times)
        let moves = times.map { kind, time in
            StartMove(
                session: reference(race, kind), from: .at(date(time)), noticed: date("2030-03-08T11:50:00Z"))
        }
        let all = Season(year: 2030, races: race.races, source: race.source, moves: race.moves + moves)
        let first = plan(all, settings())
        #expect(news(first).map(\.title) == ["Example Grand Prix is cancelled"])
        #expect(first.news.count == 1)
        let later = plan(all, settings(), record: applied(first), at: "2030-03-08T12:01:00Z")
        #expect(later.news.isEmpty)
        // It is held after all.
        let back = Season(
            year: 2030, races: season(old).races, source: race.source,
            moves: all.moves + [
                StartMove(session: reference(race), from: .cancelled, noticed: date("2030-03-08T13:00:00Z"))
            ])
        #expect(
            plan(back, settings(), record: applied(later), at: "2030-03-08T13:00:00Z").news.map(\.title) == [
                "Race takes place after all"
            ])
    }

    @Test func severalMovesAreOneNotification() throws {
        let race = season(old, "2030-03-10T16:00:00Z", others: [.qualifying: "2030-03-09T15:00:00Z"])
        let move = StartMove(
            session: reference(race, .qualifying), from: .at(date("2030-03-09T14:00:00Z")),
            noticed: date("2030-03-08T11:50:00Z"))
        let plan = plan(
            Season(year: 2030, races: race.races, source: race.source, moves: race.moves + [move]), settings())
        let notification = try #require(news(plan).first)
        #expect(news(plan).count == 1)
        #expect(notification.title == "2 changes to the schedule")
        #expect(notification.body.split(separator: "\n").map { $0.prefix(10) } == ["Qualifying", "Race start"])
    }

    /// Only the next seven days count, and only what the person follows.
    @Test func whatDoesNotMatterIsNotTold() {
        let far = season("2030-03-24T15:00:00Z", "2030-03-24T16:00:00Z")
        #expect(plan(far, settings()).news.isEmpty)
        #expect(plan(season(old, "2030-03-10T16:00:00Z"), settings { $0.followed = [.practice] }).news.isEmpty)
        // Both times are over.
        #expect(plan(season(old, "2030-03-10T16:00:00Z"), settings(), at: "2030-03-10T16:30:00Z").news.isEmpty)
        // A week later nobody wants to know.
        let late = season("2030-03-16T15:00:00Z", "2030-03-16T16:00:00Z")
        #expect(plan(late, settings(), at: "2030-03-15T12:00:00Z").news.isEmpty)
    }

    @Test func aRaceThatHasStartedAlreadyIsToldToWhoeverStillWaits() {
        let plan = plan(season(old, "2030-03-10T13:00:00Z"), settings(), at: "2030-03-10T13:20:00Z")
        #expect(plan.news.map(\.title) == ["Race has started"])
        #expect(news(plan).map(\.fireDate) == [date("2030-03-10T13:20:10Z")])
    }

    /// The notification has come for 3 PM. Then the start is put off.
    @Test func aMoveAfterTheNotificationIsToldAtOnce() {
        let before = plan(season(old), settings(), at: "2030-03-10T14:00:00Z")
        let result = plan(
            season(old, "2030-03-10T16:00:00Z", noticed: "2030-03-10T14:50:00Z"), settings(), record: applied(before),
            at: "2030-03-10T14:50:00Z")
        #expect(result.notifications.map(\.kind) == [.news, .session])
        #expect(result.notifications.map(\.fireDate) == [date("2030-03-10T14:50:10Z"), date("2030-03-10T15:45:00Z")])
    }

    @Test func theAppSaysItItselfWhenItIsOpen() {
        let moved = season(old, "2030-03-10T16:00:00Z")
        let open = plan(moved, settings(), isOpen: true)
        #expect(open.news.count == 1 && news(open).isEmpty)
        // It stays on the screen until the person has read it, and does not come as a notification too.
        let closed = plan(moved, settings(), record: applied(open), at: "2030-03-08T13:00:00Z")
        #expect(closed.news.count == 1 && news(closed).isEmpty)
        // Without notifications the app is the only one to say it.
        let silent = plan(moved, settings { $0.notifies = false })
        #expect(silent.news.count == 1 && silent.notifications.isEmpty)
    }

    /// At night it waits for the morning, unless that is too late.
    @Test(arguments: [
        ("2030-03-10T14:00:00Z", "2030-03-10T08:00:00Z"), ("2030-03-10T08:10:00Z", "2030-03-10T02:00:10Z"),
    ])
    func aMoveDoesNotWakeAnyoneWithoutNeed(new: String, told: String) {
        let plan = plan(
            season(old, new, noticed: "2030-03-10T01:59:00Z"), settings(), at: "2030-03-10T02:00:00Z")
        #expect(news(plan).map(\.fireDate) == [date(told)])
    }

    /// Whoever gets up for the old start has to hear of it before that.
    @Test func theOldStartCountsForTheMomentToo() {
        let plan = plan(
            season("2030-03-10T08:10:00Z", old, noticed: "2030-03-10T01:59:00Z"), settings(), at: "2030-03-10T02:00:00Z"
        )
        #expect(news(plan).map(\.fireDate) == [date("2030-03-10T02:00:10Z")])
    }

    /// Without the permission there is a card only. An alarm is reason enough to hear of a session.
    @Test func whoeverWantsAnAlarmIsToldAlsoWithoutOne() {
        let moved = season("2030-03-10T03:00:00Z", "2030-03-10T04:00:00Z")
        let choices = yes(moved) { $0.followed = [.practice] }
        let plan = plan(moved, choices, access: ReminderAccess(canNotify: false, canSetAlarms: false))
        #expect(plan.news.map(\.title) == ["Race starts 1 hour later"])
        #expect(plan.notifications.isEmpty)
    }

    /// An OK can come late, after the app has shown a newer start.
    @Test func anOldAnswerDoesNotHideWhatCameLater() {
        let first = plan(season(old, "2030-03-10T16:00:00Z"), settings(), isOpen: true)
        let twice = season(old, "2030-03-10T16:00:00Z", "2030-03-10T17:00:00Z")
        let second = plan(twice, settings(), record: applied(first), isOpen: true)
        #expect(second.news.map(\.title) == ["Race starts 1 hour later"])
        var record = applied(second)
        record.read(news: first.news, changes: [])
        #expect(plan(twice, settings(), record: record).news == second.news)
    }

    /// The race is at night and has an alarm.
    @Test func anAlarmSaysItInstead() throws {
        let night = "2030-03-10T03:00:00Z"
        let (before, moved) = (season(night), season(night, "2030-03-10T04:30:00Z"))
        let first = plan(before, yes(before), at: "2030-03-08T11:00:00Z")
        let result = plan(moved, yes(before), record: applied(first))
        #expect(result.news.isEmpty)
        #expect(result.notifications.map(\.kind) == [.change])
        let text = try #require(result.changes.first?.text)
        #expect(text.hasPrefix("Race, Example Grand Prix: it now starts 1 hour, 30 minutes later, Saturday night"))
        // The second move is told from the first one, which the person knows, and by the alarm alone too.
        let twice = season(night, "2030-03-10T04:30:00Z", "2030-03-10T04:40:00Z", noticed: "2030-03-08T12:00:00Z")
        let second = plan(twice, yes(before), record: applied(result), at: "2030-03-08T12:02:00Z")
        #expect(second.news.isEmpty)
        #expect(second.changes.first?.text.contains("10 minutes later") == true)
        // Before that notification has come, it is told from the start that the person knows.
        let quick = plan(twice, yes(before), record: applied(result), at: "2030-03-08T12:00:05Z")
        #expect(quick.changes.first?.text.contains("1 hour, 40 minutes later") == true)
        // And back again before that is not told at all.
        let back = plan(before, yes(before), record: applied(result), at: "2030-03-08T12:00:05Z")
        #expect(back.changes.isEmpty && back.alarms == first.alarms)
    }

    /// The race moves to the day, where a notification is enough, and later once more.
    @Test func aSessionWithoutItsAlarmIsToldAsAnyOther() {
        let night = "2030-03-10T03:00:00Z"
        let before = season(night)
        let first = plan(before, yes(before), at: "2030-03-08T11:00:00Z")
        let byDay = plan(season(night, old), yes(before), record: applied(first))
        #expect(byDay.news.isEmpty)
        #expect(byDay.changes.first?.text.contains("Sunday, March 10, at 3:00\u{202F}PM, while you are awake") == true)
        let again = plan(
            season(night, old, "2030-03-10T16:00:00Z"), yes(before), record: applied(byDay),
            at: "2030-03-08T12:05:00Z")
        #expect(again.news.map(\.title) == ["Race starts 1 hour later"])
    }

    @Test func aNewNameOfTheRaceIsNoNews() throws {
        let first = plan(season(old, "2030-03-10T16:00:00Z"), settings(), isOpen: true)
        var record = applied(first)
        record.read(news: first.news, changes: [])
        var race = Race.sample("Town Grand Prix", times: [.race: "2030-03-10T16:00:00Z"])
        race.status = .scheduled
        let renamed = Season(
            year: 2030, races: [race], source: .api(date(friday)),
            moves: [
                StartMove(
                    session: SessionReference(year: 2030, race: race, kind: .race), from: .at(date(old)),
                    noticed: date("2030-03-08T11:50:00Z"))
            ])
        #expect(plan(renamed, settings()).news.count == 1)
        #expect(plan(renamed, settings(), record: record).news.isEmpty)
        // The record survives being saved.
        let saved = try JSONDecoder().decode(ReminderRecord.self, from: JSONEncoder().encode(record))
        #expect(saved == record)
    }
}
