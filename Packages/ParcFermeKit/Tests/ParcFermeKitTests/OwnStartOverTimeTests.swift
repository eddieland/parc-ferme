import Foundation
import Testing

@testable import ParcFermeKit

private let own = "2030-03-10T16:30:00Z"
private let official = "2030-03-10T15:00:00Z"

/// What someone in London hears who has set a start themselves.
struct OwnStartOverTimeTests {
    private let folder = TemporaryFolder()
    private let system = FakeSystem()

    private func race(_ time: String) -> Race { .sample(times: [.race: time]) }

    private func phone(alarm: Bool = false) throws -> Phone {
        var settings = ReminderSettings()
        settings.notifies = true
        settings.lead = 15
        if alarm { settings.answer(true, for: SessionReference(year: 2030, race: race(official), kind: .race)) }
        return try Phone(ReminderStore(folder: folder.url), system, settings)
    }

    private func set(_ start: String?, on phone: Phone, at now: String) async throws {
        let season = try #require(phone.season)
        phone.choices.setStart(start.map(date), of: .race, in: season.races[0], of: season)
        try await phone.run(now, isOpen: true)
    }

    private func reminder(_ phone: Phone) -> PlannedNotification? {
        phone.plan?.notifications.first { $0.kind == .session }
    }

    /// Without the line that the last notification has.
    private func text(_ phone: Phone) -> Substring? { reminder(phone)?.body.prefix { $0 != "\n" } }

    @Test func theNotificationFollows() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official)])
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        #expect(reminder(phone)?.fireDate == date("2030-03-10T16:15:00Z"))
        #expect(text(phone) == "Example Grand Prix. Your own time.")
        // Nobody needs to hear what they have just done.
        #expect(phone.cards.isEmpty)
        try await set(nil, on: phone, at: "2030-03-08T14:00:00Z")
        #expect(reminder(phone)?.fireDate == date("2030-03-10T14:45:00Z"))
        #expect(text(phone) == "Example Grand Prix")
        #expect(phone.cards.isEmpty && phone.news().isEmpty)
    }

    /// The first notification has come, and then the person hears that the start is later.
    @Test func thereIsAnotherNotificationForTheOwnStart() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official)])
        try await phone.run("2030-03-10T14:50:00Z")
        #expect(reminder(phone) == nil)
        try await set(own, on: phone, at: "2030-03-10T14:55:00Z")
        #expect(reminder(phone)?.fireDate == date("2030-03-10T16:15:00Z"))
    }

    /// The new start is compared with the person's own, which is the one they count on.
    @Test(arguments: [
        ("2030-03-10T14:00:00Z", "Race starts 2 hours, 30 minutes earlier"),
        ("2030-03-10T17:00:00Z", "Race starts 30 minutes later"),
        ("2030-03-11T16:30:00Z", "Race starts 1 day later"),
        ("2030-03-10", "Race has no time yet"),
    ])
    func anotherOfficialStartIsSaidOnce(new: String, title: String) async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official)])
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        try await phone.fetch("2030-03-08T14:00:00Z", [race(new)])
        try await phone.run("2030-03-08T14:01:00Z")
        let text = try #require(phone.heard.first?.body)
        #expect(phone.news() == [title])
        #expect(text.hasSuffix("Your own time has ended."), "\(text)")
        try await phone.run("2030-03-08T14:02:00Z", isOpen: true, readsAll: true)
        try await phone.run("2030-03-08T15:00:00Z", isOpen: true)
        #expect(phone.cards.isEmpty && phone.news().isEmpty)
    }

    /// They were right: the source says the same now.
    @Test func nothingIsSaidWhenTheSourceAgrees() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official)])
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        try await phone.fetch("2030-03-08T14:00:00Z", [race(own)], isOpen: true)
        #expect(phone.cards.isEmpty)
        #expect(reminder(phone)?.fireDate == date("2030-03-10T16:15:00Z"))
        #expect(text(phone) == "Example Grand Prix")
    }

    /// The calendar had no time, so the first one is no move. For this person it is.
    @Test func theFirstOfficialTimeIsSaidToo() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10")])
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        try await phone.fetch("2030-03-08T14:00:00Z", [race(official)])
        try await phone.run("2030-03-08T14:01:00Z")
        #expect(phone.news() == ["Race starts 1 hour, 30 minutes earlier"])
        try await phone.fetch("2030-03-08T20:00:00Z", [race(official)])
        try await phone.run("2030-03-08T20:01:00Z", isOpen: true, readsAll: true)
        #expect(phone.cards.isEmpty && phone.news().isEmpty)
    }

    @Test func aCancelledRaceIsSaid() async throws {
        let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official), other])
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        try await phone.fetch("2030-03-08T14:00:00Z", [other], cancelled: [race(official)])
        try await phone.run("2030-03-08T14:01:00Z")
        #expect(phone.news() == ["Example Grand Prix is cancelled"])
        #expect(reminder(phone)?.fireDate == date("2030-06-16T14:45:00Z"))
    }

    /// The move was known before the person set their own start, and is not said again after it.
    @Test func anOlderMoveIsNoNewsAnyMore() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T14:00:00Z")])
        try await phone.fetch("2030-03-08T13:00:00Z", [race(official)], isOpen: true)
        #expect(phone.cards == ["Race starts 1 hour later"])
        try await set(own, on: phone, at: "2030-03-08T14:00:00Z")
        #expect(phone.cards.isEmpty)
    }

    /// A new calendar comes while the person is setting their own start, for which they go by the old one.
    @Test func aStartThatIsPublishedMeanwhileIsSaid() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(official)])
        let shown = try #require(phone.season)
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T14:00:00Z")])
        phone.choices.setStart(date(own), of: .race, in: shown.races[0], of: shown)
        try await phone.run("2030-03-08T13:00:05Z")
        #expect(phone.season?.races.first?.sessions.first?.time == .at(date("2030-03-10T14:00:00Z")))
        #expect(reminder(phone)?.fireDate == date("2030-03-10T13:45:00Z"))
        #expect(phone.cards == ["Race starts 2 hours, 30 minutes earlier"])
    }

    // MARK: With an alarm

    private let night = "2030-03-10T03:00:00Z"

    private func phoneWithAlarm() async throws -> Phone {
        let phone = try phone(alarm: true)
        try await phone.fetch("2030-03-08T12:00:00Z", [race(night)])
        #expect(await system.alarms.count == 1)
        return phone
    }

    @Test func theAlarmFollows() async throws {
        let phone = try await phoneWithAlarm()
        try await set("2030-03-10T04:00:00Z", on: phone, at: "2030-03-08T13:00:00Z")
        #expect(await system.alarms.values.map(\.start) == [date("2030-03-10T04:00:00Z")])
        #expect(await system.alarms.values.first?.title.hasSuffix("(your own time)") == true)
        #expect(phone.cards.isEmpty)
        // Whatever is said about the alarm says whose time it is. Here it is gone for a while because of a flight.
        phone.timeZone = zone("Asia/Tokyo")
        try await phone.run("2030-03-08T13:10:00Z")
        #expect(phone.plan?.changes.first?.text.contains("Your own time.") == true)
        phone.timeZone = zone("Europe/London")
        try await phone.run("2030-03-08T13:20:00Z")
        try await set(nil, on: phone, at: "2030-03-08T14:00:00Z")
        #expect(await system.alarms.values.map(\.start) == [date(night)])
        #expect(phone.cards.isEmpty)
    }

    @Test func theAlarmFollowsTheSourceAgain() async throws {
        let phone = try await phoneWithAlarm()
        try await set("2030-03-10T04:00:00Z", on: phone, at: "2030-03-08T13:00:00Z")
        try await phone.fetch("2030-03-08T14:00:00Z", [race("2030-03-10T04:30:00Z")])
        #expect(await system.alarms.values.map(\.start) == [date("2030-03-10T04:30:00Z")])
        #expect(phone.cards == ["Alarm moved"])
        let text = try #require(phone.plan?.changes.first?.text)
        #expect(text.contains("30 minutes later") && text.hasSuffix("Your own time has ended."), "\(text)")
        // Said once, and not again when the person changes the start later.
        try await phone.run("2030-03-08T14:01:00Z")
        #expect(phone.news() == ["Alarm moved"])
        try await set("2030-03-10T05:00:00Z", on: phone, at: "2030-03-08T15:00:00Z")
        #expect(phone.cards.isEmpty)
        #expect(await system.alarms.values.map(\.start) == [date("2030-03-10T05:00:00Z")])
    }

    /// The yes is to the alarm. Going back to the official start is no news to whoever does it.
    @Test func aYesWithAnOwnStart() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race(night)])
        try await set("2030-03-10T04:00:00Z", on: phone, at: "2030-03-08T13:00:00Z")
        let session = SessionReference(year: 2030, race: race(night), kind: .race)
        let plan = try #require(phone.plan)
        #expect(plan.nights.count == 1 && plan.startsSeen(of: [session]).isEmpty)
        try await phone.setAlarm("2030-03-08T13:05:00Z", for: session)
        #expect(await system.alarms.values.map(\.start) == [date("2030-03-10T04:00:00Z")])
        try await set(nil, on: phone, at: "2030-03-08T14:00:00Z")
        #expect(await system.alarms.values.map(\.start) == [date(night)])
        #expect(phone.cards.isEmpty && phone.news().isEmpty)
    }

    /// Their own start is by day, when no alarm rings. The notification comes instead.
    @Test func anOwnStartByDayHasANotification() async throws {
        let phone = try await phoneWithAlarm()
        try await set(own, on: phone, at: "2030-03-08T13:00:00Z")
        #expect(await system.alarms.isEmpty)
        #expect(reminder(phone)?.fireDate == date("2030-03-10T16:15:00Z"))
        try await set(nil, on: phone, at: "2030-03-08T14:00:00Z")
        #expect(await system.alarms.count == 1)
    }

    /// A record from before there were starts of one's own.
    @Test func readsOlderAlarms() throws {
        let alarm = SessionAlarm(
            session: SessionReference(year: 2030, race: race(night), kind: .race), raceName: "Example Grand Prix",
            kind: .race, isConfirmed: true, start: date(night), fireDate: date("2030-03-10T02:45:00Z"))
        var file = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(alarm)) as? [String: Any])
        file["isOwn"] = nil
        let data = try JSONSerialization.data(withJSONObject: file)
        #expect(try JSONDecoder().decode(SessionAlarm.self, from: data) == alarm)
    }
}
