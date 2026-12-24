import Foundation
import Testing

@testable import ParcFermeKit

/// What someone in London hears while time passes: the calendar changes, the app runs in the background or is opened,
/// and iOS delivers what is due. Every run saves and reads the record, as on a phone.
struct NewsOverTimeTests {
    private let folder = TemporaryFolder()
    private let system = FakeSystem()
    private let store: ReminderStore
    private let night = Race.sample(times: [.race: "2030-03-10T03:00:00Z"])

    init() { store = ReminderStore(folder: folder.url) }

    /// One phone, from one moment to the next.
    private final class Phone {
        let store: ReminderStore
        let system: FakeSystem
        var timeZone = zone("Europe/London")
        private(set) var plan: ReminderPlan?
        private(set) var heard: [PlannedNotification] = []
        private var record: SeasonRecord?

        init(_ store: ReminderStore, _ system: FakeSystem, _ settings: ReminderSettings) throws {
            (self.store, self.system) = (store, system)
            try store.save(settings)
        }

        /// The titles of the notifications about changes since the last time.
        func news() -> [String] {
            defer { heard = [] }
            return heard.filter { [.news, .change].contains($0.kind) }.map(\.title)
        }

        var cards: [String] { (plan?.news.map(\.title) ?? []) + (plan?.changes.map(\.title) ?? []) }

        func fetch(_ now: String, _ races: [Race], cancelled: [Race] = [], isOpen: Bool = false) async throws {
            let before = record?.season(published: [])
            var new = SeasonRecord.updated(record, year: 2030, races: races, at: date(now))
            new.cancelled = cancelled.map { CancelledRace(name: $0.name, circuitName: $0.circuitName) }
            new.noteMoves(since: before, record, published: [])
            record = new
            try await run(now, isOpen: isOpen)
        }

        func run(_ now: String, isOpen: Bool = false, readsAll: Bool = false) async throws {
            heard += await system.pass(until: date(now))
            let season = try #require(record?.season(published: []))
            plan = try await ReminderSync(store: store, system: system).run(
                season: season, now: date(now), timeZone: timeZone, isOpen: isOpen,
                dismissed: readsAll ? Set(plan?.changes.map(\.id) ?? []) : [], read: readsAll ? plan?.news ?? [] : [])
        }
    }

    private func phone(_ change: (inout ReminderSettings) -> Void = { $0.lead = 15 }) throws -> Phone {
        var settings = ReminderSettings()
        settings.notifies = true
        change(&settings)
        return try Phone(store, system, settings)
    }

    /// The race at night has an alarm.
    private func phoneWithAlarm() async throws -> Phone {
        let phone = try phone { $0.answer(true, for: SessionReference(year: 2030, race: night, kind: .race)) }
        try await phone.fetch("2030-03-08T12:00:00Z", [night])
        #expect(await system.alarms.count == 1)
        return phone
    }

    private func race(_ time: String, qualifying: String? = nil) -> Race {
        if let qualifying {
            .sample(times: [.qualifying: qualifying, .race: time])
        } else {
            .sample(times: [.race: time])
        }
    }

    // MARK: Without an alarm

    /// The person has seen the new start in the app, and closed it without OK. Then the old one is back.
    @Test(arguments: [true, false])
    func whatWasOnlyShownIsKnownToo(notifies: Bool) async throws {
        let phone = try phone { $0.notifies = notifies }
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T17:00:00Z")], isOpen: true)
        #expect(phone.cards == ["Race starts 2 hours later"])
        try await phone.run("2030-03-08T14:00:00Z")
        #expect(phone.cards == ["Race starts 2 hours later"])
        try await phone.fetch("2030-03-08T18:00:00Z", [race("2030-03-10T15:00:00Z")])
        #expect(phone.cards == ["Race starts 2 hours earlier"])
        try await phone.run("2030-03-08T18:01:00Z")
        #expect(phone.news() == (notifies ? ["Race starts 2 hours earlier"] : []))
        // Without a notification, the card stays until it is read.
        for time in ["2030-03-08T19:00:00Z", "2030-03-08T20:00:00Z"] {
            try await phone.run(time, isOpen: true)
            #expect(phone.cards == (notifies ? [] : ["Race starts 2 hours earlier"]))
        }
        try await phone.run("2030-03-08T20:01:00Z", isOpen: true, readsAll: true)
        #expect(phone.cards.isEmpty)
        #expect(phone.news().isEmpty)
    }

    /// The race is cancelled nine days ahead. Each of its sessions comes within seven days on another day.
    @Test func aCancelledRaceIsSaidOnce() async throws {
        let race = Race.sample(times: [
            .practice1: "2030-03-15T12:00:00Z", .qualifying: "2030-03-16T15:00:00Z", .race: "2030-03-17T15:00:00Z",
        ])
        let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])
        let phone = try phone()
        try await phone.fetch("2030-03-08T09:00:00Z", [race, other])
        try await phone.fetch("2030-03-08T12:00:00Z", [other], cancelled: [race])
        for day in 9...12 { try await phone.run("2030-03-\(day < 10 ? "0" : "")\(day)T16:00:00Z") }
        #expect(phone.news() == ["Example Grand Prix is cancelled"])
        // Whoever follows practice from now on knows it too.
        var settings = try store.settings()
        settings.followed.insert(.practice)
        try store.save(settings)
        try await phone.run("2030-03-12T17:00:00Z", isOpen: true)
        #expect(phone.cards.isEmpty)
    }

    /// Two changes in one night. iOS does not take the notification for both of them.
    @Test func whatARefusedNotificationWouldSayIsStillNews() async throws {
        let phone = try phone()
        try await phone.fetch(
            "2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z", qualifying: "2030-03-09T15:00:00Z")])
        try await phone.fetch(
            "2030-03-09T01:00:00Z", [race("2030-03-10T16:00:00Z", qualifying: "2030-03-09T15:00:00Z")])
        await system.refuse(true)
        try await phone.fetch(
            "2030-03-09T02:00:00Z", [race("2030-03-10T16:00:00Z", qualifying: "2030-03-09T14:00:00Z")])
        await system.refuse(false)
        try await phone.run("2030-03-09T09:00:00Z")
        #expect(phone.news() == ["Race starts 1 hour later"])
        try await phone.run("2030-03-09T09:01:00Z")
        #expect(phone.news() == ["Qualifying starts 1 hour earlier"])
    }

    /// Notifications are turned off in iOS Settings while one is pending.
    @Test func whatIOSDoesNotDeliverStaysInTheApp() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T16:00:00Z")])
        await system.allowNotifications(false)
        try await phone.run("2030-03-09T09:00:00Z", isOpen: true)
        #expect(phone.cards == ["Race starts 1 hour later"])
    }

    /// News for the morning in London would wake someone who has flown to New York.
    @Test func newsWaitsForTheMorningWhereThePersonIs() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-09T05:00:00Z", [race("2030-03-10T17:00:00Z")])
        #expect(phone.plan?.notifications.first?.fireDate == date("2030-03-09T08:00:00Z"))
        phone.timeZone = zone("America/New_York")
        try await phone.run("2030-03-09T05:30:00Z")
        #expect(phone.plan?.notifications.first?.fireDate == date("2030-03-09T13:00:00Z"))
        // In Tokyo it is already afternoon.
        phone.timeZone = zone("Asia/Tokyo")
        try await phone.run("2030-03-09T05:40:00Z")
        #expect(phone.plan?.notifications.first?.fireDate == date("2030-03-09T05:40:10Z"))
    }

    // MARK: With an alarm

    @Test func aRaceThatHasStartedIsNotLeftForTheMorning() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-10T02:20:00Z", [race("2030-03-10T02:00:00Z")])
        try await phone.run("2030-03-10T02:21:00Z")
        #expect(phone.news() == ["Alarm removed"])
        #expect(phone.cards == ["Alarm removed"])
    }

    /// The race moves in the night, and is back before the person gets up.
    @Test func whatNobodyHeardOfIsNotTakenBack() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z")])
        #expect(phone.cards == ["Alarm moved"])
        try await phone.fetch("2030-03-09T02:00:00Z", [night])
        // The same with an alarm that was gone for an hour.
        try await phone.fetch("2030-03-09T03:00:00Z", [race("2030-03-10T15:00:00Z")])
        #expect(phone.cards == ["Alarm removed"])
        try await phone.fetch("2030-03-09T04:00:00Z", [night])
        #expect(phone.cards.isEmpty)
        try await phone.run("2030-03-09T09:00:00Z")
        #expect(phone.news().isEmpty && phone.cards.isEmpty)
        #expect(await system.alarms.count == 1)
    }

    @Test func aRaceThatMovesToTheDayAndAgainIsSaidOnce() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T16:00:00Z")])
        try await phone.run("2030-03-09T09:00:00Z")
        #expect(phone.news() == ["Alarm removed"])
        #expect(phone.plan?.changes.first?.text.contains("it now starts 13 hours later, Sunday") == true)
        #expect(phone.cards == ["Alarm removed"])
        // Back at night, it is told from the time that the person has heard.
        try await phone.fetch("2030-03-09T10:00:00Z", [race("2030-03-10T04:00:00Z")])
        try await phone.run("2030-03-09T10:01:00Z")
        #expect(phone.news() == ["Alarm set again"])
        #expect(phone.plan?.changes.first?.text.contains("it now starts 12 hours earlier, Saturday night") == true)
    }

    /// Alarms are allowed and notifications are not. The race moves twice before the app is opened.
    @Test(arguments: [("2030-03-10T04:40:00Z", "1 hour, 40 minutes later"), ("2030-03-10T03:00:00Z", nil)])
    func withoutNotificationsTheAppSaysTheWholeMove(last: String, amount: String?) async throws {
        await system.allowNotifications(false)
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T04:30:00Z")])
        try await phone.fetch("2030-03-08T18:00:00Z", [race(last)])
        try await phone.run("2030-03-08T19:00:00Z", isOpen: true)
        #expect(phone.cards == (amount == nil ? [] : ["Alarm moved"]))
        if let amount { #expect(phone.plan?.changes.first?.text.contains(amount) == true) }
        // It stays until it is read.
        try await phone.run("2030-03-08T20:00:00Z")
        #expect(phone.cards == (amount == nil ? [] : ["Alarm moved"]))
    }

    /// Only the race has an alarm, and the person follows qualifying too.
    @Test func aCancelledRaceWithAnAlarmIsSaidOnceToo() async throws {
        let race = Race.sample(times: [.qualifying: "2030-03-09T12:00:00Z", .race: "2030-03-10T03:00:00Z"])
        let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])
        let phone = try phone { $0.answer(true, for: SessionReference(year: 2030, race: race, kind: .race)) }
        try await phone.fetch("2030-03-08T12:00:00Z", [race, other])
        try await phone.fetch("2030-03-08T13:00:00Z", [other], cancelled: [race])
        #expect(phone.cards == ["Alarm removed"])
        for time in ["2030-03-08T13:01:00Z", "2030-03-08T14:00:00Z"] { try await phone.run(time) }
        #expect(phone.news() == ["Alarm removed"])
        #expect(phone.cards == ["Alarm removed"])
    }

    /// That iOS refused the alarm says nothing about the start.
    @Test func aRefusedAlarmDoesNotHideAMove() async throws {
        let phone = try await phoneWithAlarm()
        await system.allowAlarms(false)
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T04:30:00Z")], isOpen: true)
        #expect(phone.cards == ["Race starts 1 hour, 30 minutes later", "Alarm removed"])
    }

    /// A run a few seconds later leaves the urgent word alone. One that iOS refused is tried again.
    @Test(arguments: [false, true])
    func anUrgentWordIsNotLost(isRefused: Bool) async throws {
        let phone = try await phoneWithAlarm()
        await system.refuse(isRefused)
        try await phone.fetch("2030-03-10T02:20:00Z", [race("2030-03-10T02:00:00Z")])
        await system.refuse(false)
        try await phone.run(isRefused ? "2030-03-10T02:25:00Z" : "2030-03-10T02:20:04Z")
        try await phone.run("2030-03-10T02:26:00Z")
        #expect(phone.heard.last?.fireDate == date(isRefused ? "2030-03-10T02:25:10Z" : "2030-03-10T02:20:10Z"))
        #expect(phone.news() == ["Alarm removed"])
    }

    /// The alarm is gone, which the person hears. In the next night it is back, and moves once more.
    @Test func anAlarmThatIsBackAndMovesIsSetAgain() async throws {
        let phone = try await phoneWithAlarm()
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10")])
        try await phone.run("2030-03-08T13:01:00Z")
        #expect(phone.news() == ["Alarm removed"])
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:00:00Z")])
        try await phone.fetch("2030-03-09T02:00:00Z", [race("2030-03-10T04:30:00Z")])
        #expect(phone.cards == ["Alarm set again"])
        let text = try #require(phone.plan?.changes.first?.text)
        #expect(text.contains("it starts Saturday night"), "\(text)")
    }

    /// The race has moved, and then it is missing from the calendar. The word about the alarm is only about that.
    @Test func aRaceThatIsNotConfirmedDoesNotHideItsMove() async throws {
        let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])
        let phone = try phone { $0.answer(true, for: SessionReference(year: 2030, race: night, kind: .race)) }
        try await phone.fetch("2030-03-08T12:00:00Z", [night, other])
        try await phone.fetch("2030-03-09T01:00:00Z", [race("2030-03-10T04:30:00Z"), other])
        try await phone.fetch("2030-03-09T02:00:00Z", [other])
        #expect(phone.cards == ["Race starts 1 hour, 30 minutes later", "Not confirmed"])
    }

    @Test func whatIsOldIsForgotten() async throws {
        let phone = try phone()
        try await phone.fetch("2030-03-08T12:00:00Z", [race("2030-03-10T15:00:00Z")])
        try await phone.fetch("2030-03-08T13:00:00Z", [race("2030-03-10T17:00:00Z")], isOpen: true)
        #expect(try store.record().told.count == 1)
        try await phone.run("2030-03-15T14:00:00Z")
        #expect(try store.record().told.isEmpty)
    }
}
