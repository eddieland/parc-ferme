import Foundation
import Testing

@testable import ParcFermeKit

/// Whatever says that a start has moved counts from the start that the person knows. In London, awake from 8 to 23.
struct KnownStartTests {
    private let folder = TemporaryFolder()
    private let system = FakeSystem()
    private let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])

    private func race(_ time: String) -> Race { .sample(times: [.race: time]) }

    private func phone(_ change: (inout ReminderSettings) -> Void = { $0.lead = 15 }) throws -> Phone {
        var settings = ReminderSettings()
        settings.notifies = true
        change(&settings)
        return try Phone(ReminderStore(folder: folder.url), system, settings)
    }

    /// The race at 3 in the night has an alarm.
    private func phoneWithAlarm() async throws -> Phone {
        let night = race("2030-03-10T03:00:00Z")
        let phone = try phone { $0.answer(true, for: SessionReference(year: 2030, race: night, kind: .race)) }
        try await phone.fetch("2030-03-08T12:00:00Z", [night, other])
        return phone
    }

    /// The titles and texts of what has come about changes.
    private func heard(_ phone: Phone, at now: String) async throws -> [String] {
        try await phone.run(now)
        let texts = phone.heard.filter { [.news, .change].contains($0.kind) }.map { "\($0.title). \($0.body)" }
        _ = phone.news()
        return texts
    }

    /// Moved, missing from the list, and back at another time, all in one night.
    @Test(arguments: [("2030-03-10T04:40:00Z", "1 hour, 40 minutes later"), ("2030-03-10T03:00:00Z", nil)])
    func aRaceThatWasMissingMeanwhile(last: String, amount: String?) async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        try await phone.fetch("2030-03-09T02:00:00Z", [other])
        try await phone.fetch("2030-03-09T03:00:00Z", [race(last), other])
        let texts = try await heard(phone, at: "2030-03-09T09:00:00Z")
        #expect(texts.count == (amount == nil ? 0 : 1), "\(texts)")
        if let amount { #expect(texts.first?.contains("now starts \(amount)") == true, "\(texts)") }
    }

    /// With an alarm for every race at night, the app sets one before anybody has heard that the race moves there.
    @Test func anAlarmThatNobodyHasHeardOf() async throws {
        let phone = try phone { settings in
            settings.acceptAll(like: SessionReference(year: 2030, race: race("2030-03-10"), kind: .race))
        }
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-11T03:00:00Z")])
        #expect(await system.alarms.count == 1)
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-11T04:00:00Z")])
        #expect(phone.cards == ["Race starts 13 hours later"])
        // Back before the morning, there was nothing at all.
        try await phone.fetch("2030-03-09T03:00:00Z", [race("2030-03-10T15:00:00Z")])
        #expect(phone.cards.isEmpty)
        #expect(try await heard(phone, at: "2030-03-09T09:00:00Z").isEmpty)
        #expect(await system.alarms.isEmpty)
    }

    /// The alarm was gone because of a flight. The race moves while the person comes home.
    @Test func anAlarmThatIsSetAgainSaysTheMove() async throws {
        let phone = try await phoneWithAlarm()
        phone.timeZone = zone("Asia/Tokyo")
        #expect(try await heard(phone, at: "2030-03-08T13:00:00Z").isEmpty)
        #expect(try await heard(phone, at: "2030-03-08T13:01:00Z").count == 1)
        phone.timeZone = zone("Europe/London")
        try await phone.fetch("2030-03-08T18:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        let texts = try await heard(phone, at: "2030-03-08T18:01:00Z")
        #expect(texts.first?.contains("Alarm set again") == true)
        #expect(texts.first?.contains("now starts 1 hour, 30 minutes later") == true, "\(texts)")
    }

    /// iOS refuses the alarm, the race moves twice, and each is heard.
    @Test func aRefusedAlarmCountsFromTheLastStart() async throws {
        let phone = try await phoneWithAlarm()
        await system.allowAlarms(false)
        try await phone.run("2030-03-08T12:30:00Z")
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        try await phone.run("2030-03-08T13:01:00Z")
        #expect(phone.news() == ["Alarm removed", "Race starts 1 hour, 30 minutes later"])
        try await phone.fetch("2030-03-08T14:00:00Z", [race("2030-03-10T15:00:00Z"), other])
        let texts = try await heard(phone, at: "2030-03-08T14:01:00Z")
        #expect(texts.first?.contains("10 hours, 30 minutes later") == true, "\(texts)")
    }

    /// Moved to the day, which the person hears. In the next night it is at night again, and back by the morning.
    @Test func aRemovalIsNotSaidTwice() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T15:00:00Z"), other])
        #expect(try await heard(phone, at: "2030-03-08T13:01:00Z").count == 1)
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T03:00:00Z"), other])
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T15:00:00Z"), other])
        #expect(try await heard(phone, at: "2030-03-09T09:00:00Z").isEmpty)
        // If it is at night once more, the person has to hear that there is an alarm again.
        try await phone.fetch("2030-03-09T10:00:00Z", [race("2030-03-10T03:00:00Z"), other])
        #expect(try await heard(phone, at: "2030-03-09T10:01:00Z").first?.hasPrefix("Alarm set again") == true)
    }

    /// The alarm is gone for another reason than the start, which nobody has heard to be different either.
    @Test func aRemovalAfterAFlightIsSaid() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        phone.timeZone = zone("Asia/Tokyo")
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T03:00:00Z"), other])
        #expect(phone.cards == ["Alarm removed"])
    }

    /// The first run after the app opens already has the OK.
    @Test func anOKCountsForTheStartToo() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        try await phone.run("2030-03-09T01:05:00Z", isOpen: true, readsAll: true)
        #expect(phone.cards.isEmpty)
        #expect(try await heard(phone, at: "2030-03-09T09:00:00Z").isEmpty)
    }

    /// An OK for a card does not count for what a widget has found since.
    @Test func anOKDoesNotHideALaterChange() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        let old = try #require(phone.plan?.changes.first)
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T05:00:00Z"), other])
        let new = try #require(phone.plan?.changes.first)
        #expect(new.isSame(as: new) && !new.isSame(as: old))
    }

    /// Whether or not there is an alarm, nobody is left to sleep through what has begun.
    @Test func whatHasStartedCannotWait() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-09T12:00:00Z", [race("2030-03-10T12:00:00Z")])
        try await phone.fetch("2030-03-10T07:05:00Z", [race("2030-03-10T07:00:00Z")])
        #expect(phone.plan?.notifications.first?.fireDate == date("2030-03-10T07:05:10Z"))
        #expect(phone.plan?.notifications.first?.title == "Race has started")
    }

    /// Seen in the app without an OK. In the night it moves away and back to what the card said.
    @Test func aCardIsNotANotificationToo() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-08T20:00:00Z", [race("2030-03-10T16:00:00Z")], isOpen: true)
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T17:00:00Z")])
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T16:00:00Z")])
        #expect(try await heard(phone, at: "2030-03-09T09:00:00Z").isEmpty)
        #expect(phone.cards == ["Race starts 1 hour later"])
    }

    /// Qualifying has the alarm, and practice comes before the morning too.
    @Test func aCancelledRaceIsSaidBeforeItsFirstSession() async throws {
        let race = Race.sample(times: [
            .practice1: "2030-03-10T02:30:00Z", .qualifying: "2030-03-10T06:00:00Z", .race: "2030-03-11T15:00:00Z",
        ])
        let phone = try phone { settings in
            settings.followed.insert(.practice)
            settings.answer(true, for: SessionReference(year: 2030, race: race, kind: .qualifying))
        }
        try await phone.fetch("2030-03-09T12:00:00Z", [race, other])
        try await phone.fetch("2030-03-10T01:00:00Z", [other], cancelled: [race])
        #expect(phone.plan?.notifications.first?.fireDate == date("2030-03-10T01:00:10Z"))
        #expect(try await heard(phone, at: "2030-03-10T01:01:00Z").count == 1)
    }

    /// The alarm rings at the new time, which is all that the person needs. In the morning it is too late to say.
    @Test func anAlarmThatHasRungNeedsNoWord() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-10T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        #expect(phone.cards == ["Alarm moved"])
        #expect(await system.alarms.values.first?.start == date("2030-03-10T04:30:00Z"))
        #expect(try await heard(phone, at: "2030-03-10T09:00:00Z").isEmpty)
        #expect(phone.cards.isEmpty)
    }

    /// The clock was two days ahead when the person heard of the first move.
    @Test func aWrongClockDoesNotHideWhatFollows() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-12T15:00:00Z")])
        try await phone.fetch("2030-03-10T12:00:00Z", [race("2030-03-12T16:00:00Z")], isOpen: true)
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-12T17:00:00Z")])
        #expect(phone.cards.count == 1)
    }

    /// A file of the last version, which kept the moment of a notification that had come.
    @Test func whatAnOlderVersionHasSaidIsNotSaidAgain() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T15:00:00Z"), other])
        var record = try phone.store.record()
        record.notifications.removeAll { $0.kind == .change }
        var file = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        file["told"] = nil
        var changes = try #require(file["changes"] as? [[String: Any]])
        changes[0]["tells"] = nil
        file["changes"] = changes
        let old = try JSONDecoder().decode(
            ReminderRecord.self, from: JSONSerialization.data(withJSONObject: file))
        #expect(old.changes.count == 1 && old.changes.first?.notifiesAt == nil)
    }

    /// The move into the night was too far away for news, but the person saw that time and said yes to it.
    @Test(
        arguments: [
            ("2030-03-24T15:00:00Z", "12 hours later"), ("2030-03-24T04:00:00Z", "1 hour later"),
            ("2030-03-24T01:00:00Z", "2 hours earlier"),
        ], [false, true])
    func aYesCountsFromTheStartItWasGivenFor(moved: (to: String, amount: String), forAll: Bool) async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T10:00:00Z", [race("2030-03-24T16:00:00Z"), other])
        let night = race("2030-03-24T03:00:00Z")
        try await phone.fetch("2030-03-08T12:00:00Z", [night, other])
        #expect(phone.cards.isEmpty)
        let session = SessionReference(year: 2030, race: night, kind: .race)
        try await phone.setAlarm("2030-03-08T12:05:00Z", for: session, andAllLikeIt: forAll)
        #expect(phone.cards.isEmpty)
        try await phone.fetch("2030-03-09T12:00:00Z", [race(moved.to), other])
        let texts = try await heard(phone, at: "2030-03-09T12:01:00Z")
        #expect(texts.count == 1 && texts.first?.contains("now starts \(moved.amount)") == true, "\(texts)")
    }

    /// The calendar changed between what the person saw and their yes, so they still have to hear of it.
    @Test func aYesDoesNotCoverALaterMove() async throws {
        let phone = try phone()
        let night = race("2030-03-10T03:00:00Z")
        try await phone.fetch("2030-03-08T12:00:00Z", [night, other])
        let shown = phone.plan
        try await phone.fetch("2030-03-08T12:01:00Z", [race("2030-03-10T04:00:00Z"), other])
        // The app has not run yet, so nobody has heard.
        _ = phone.news()
        let session = SessionReference(year: 2030, race: night, kind: .race)
        try await phone.setAlarm("2030-03-08T12:01:02Z", for: session, shownIn: shown)
        #expect(phone.cards == ["Race starts 1 hour later"])
    }

    /// The alarm rings for an earlier start that nobody has heard of. Then the race is put off after all.
    @Test(arguments: ["2030-03-10T10:00:00Z", "2030-03-10T05:30:00Z"], [false, true])
    func aDelayAfterTheAlarmHasRung(start: String, runsInBetween: Bool) async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-10T00:30:00Z", [race("2030-03-10T02:30:00Z"), other])
        #expect(await system.alarms.values.first?.start == date("2030-03-10T02:30:00Z"))
        if runsInBetween {
            #expect(try await heard(phone, at: "2030-03-10T02:16:00Z").isEmpty)
            #expect(phone.plan?.notifications.contains { $0.kind == .change } == false)
        }
        try await phone.fetch("2030-03-10T02:20:00Z", [race(start), other])
        let texts = try await heard(phone, at: "2030-03-10T02:21:00Z")
        #expect(texts.count == 1 && texts.first?.contains("later") == true, "\(texts)")
        #expect(try await heard(phone, at: "2030-03-10T09:00:00Z").isEmpty)
    }

    /// The alarm is gone because the race is by day now, which waits for the morning. But then it starts in the night.
    @Test(arguments: ["2030-03-10T10:00:00Z", "2030-03-10"])
    func aRemovalDoesNotHideThatItHasStarted(planned: String) async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-10T00:30:00Z", [race(planned), other])
        #expect(phone.cards == ["Alarm removed"])
        try await phone.fetch("2030-03-10T02:40:00Z", [race("2030-03-10T02:30:00Z"), other])
        let texts = try await heard(phone, at: "2030-03-10T02:41:00Z")
        #expect(texts.count == 1 && texts.first?.contains("it started") == true, "\(texts)")
        #expect(try await heard(phone, at: "2030-03-10T09:00:00Z").isEmpty)
        #expect(phone.cards.count == 1)
    }

    /// The same, but they have heard that it is by day.
    @Test func whatHasStartedReplacesARemovalThatWasHeard() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T10:00:00Z"), other])
        #expect(try await heard(phone, at: "2030-03-08T13:01:00Z").count == 1)
        try await phone.fetch("2030-03-10T03:30:00Z", [race("2030-03-10T03:20:00Z"), other])
        #expect(phone.cards == ["Race has started"])
        #expect(try await heard(phone, at: "2030-03-10T03:31:00Z").count == 1)
        #expect(try await heard(phone, at: "2030-03-10T09:00:00Z").isEmpty)
    }
}
