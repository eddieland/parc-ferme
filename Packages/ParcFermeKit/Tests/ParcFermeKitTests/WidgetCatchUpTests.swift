import Foundation
import Synchronization
import Testing

@testable import ParcFermeKit

/// A widget that has fetched a new calendar brings alarms and notifications in line with it, in turns with the app.
/// The person is in London, and the race is at night.
struct WidgetCatchUpTests: AlarmPlanning {
    private let folder = TemporaryFolder()
    private let system = FakeSystem()
    private let store: ReminderStore
    private let now = date("2030-03-08T12:00:00Z")

    init() throws {
        store = ReminderStore(folder: folder.url)
        try store.save(yes(season(nil)))
    }

    /// The race at 1 AM, or at another time that was noticed when this calendar was fetched, so many minutes ago.
    private func season(_ moved: String?, minutesAgo: Double = 60) -> Season {
        let race = Race.sample(times: [.race: moved ?? atNight])
        let fetched = now - 60 * minutesAgo
        let move = StartMove(
            session: SessionReference(year: 2030, race: race, kind: .race), from: .at(date(atNight)),
            noticed: fetched)
        return Season(year: 2030, races: [race], source: .api(fetched), moves: moved == nil ? [] : [move])
    }

    private var sync: ReminderSync { ReminderSync(store: store, system: system) }

    @discardableResult
    private func app(_ season: Season, isOpen: Bool = false) async throws -> ReminderPlan? {
        let now = now
        return try await sync.run(timeZone: london) {
            ReminderMoment(season: season, bigRaces: [], now: now, isOpen: isOpen)
        }
    }

    @discardableResult
    private func widget(_ season: Season) async throws -> ReminderPlan? {
        let now = now
        return try await sync.catchUp(timeZone: london) { ReminderMoment(season: season, bigRaces: [], now: now) }
    }

    private var starts: [Date] { get async { await system.alarms.values.map(\.start) } }

    @Test(arguments: ["2030-03-10T02:30:00Z", "2030-03-09T23:30:00Z", "2030-03-11T01:00:00Z"])
    func theAlarmFollows(moved: String) async throws {
        try await app(season(nil))
        #expect(await starts == [date(atNight)])
        let plan = try await widget(season(moved, minutesAgo: 1))
        #expect(await starts == [date(moved)])
        #expect(plan?.changes.count == 1)
        // The app finds everything done, and says the same.
        let changes = await system.added
        #expect(try await app(season(moved, minutesAgo: 1))?.changes == plan?.changes)
        #expect(await system.added == changes)
    }

    @Test func theAlarmOfACancelledRaceGoes() async throws {
        try await app(season(nil))
        var race = Race.sample(times: [.race: atNight])
        race.status = .cancelled
        try await widget(Season(year: 2030, races: [race], source: .api(now - 60)))
        #expect(await system.alarms.isEmpty)
    }

    @Test func theNotificationsFollowToo() async throws {
        try store.save(settings())
        try await app(season(nil))
        try await widget(season("2030-03-10T14:00:00Z", minutesAgo: 1))
        let notifications = await system.notifications.values
        #expect(Set(notifications.map(\.kind)) == [.news, .session])
        #expect(notifications.first { $0.kind == .session }?.fireDate == date("2030-03-10T13:45:00Z"))
    }

    @Test func plansOnlyForANewerCalendar() async throws {
        try await app(season(nil))
        #expect(try await widget(season(nil)) == nil)
        #expect(try await widget(season("2030-03-10T02:30:00Z", minutesAgo: 90)) == nil)
        #expect(try await widget(season("2030-03-10T02:30:00Z", minutesAgo: 5)) != nil)
        #expect(try await widget(season("2030-03-10T02:30:00Z", minutesAgo: 5)) == nil)
    }

    /// iOS may keep what the app has set from a widget. Whatever the widget added would then come twice.
    @Test func changesNothingUnlessItSeesEverything() async throws {
        let moved = season("2030-03-10T02:30:00Z", minutesAgo: 1)
        await #expect(throws: ReminderSync.LeftToTheApp.nothingPlanned) { try await widget(moved) }
        try await app(season(nil))
        let (record, alarms) = (try store.record(), await system.alarms)
        await system.loseAlarms()
        await #expect(throws: ReminderSync.LeftToTheApp.notAllSeen) { try await widget(moved) }
        #expect(await system.alarms.isEmpty)
        #expect(try store.record() == record)
        // The app does it all.
        try await app(moved)
        #expect(await starts == [date("2030-03-10T02:30:00Z")])
        #expect(!alarms.isEmpty)
    }

    /// An alarm at the old time is better than none, and a notification at night wakes nobody.
    @Test func aRefusedAlarmLeavesTheOldOne() async throws {
        try await app(season(nil))
        let record = try store.record()
        await system.limitAlarms(to: 1)
        await #expect(throws: ReminderSync.LeftToTheApp.alarmRefused) {
            try await widget(season("2030-03-10T02:30:00Z", minutesAgo: 1))
        }
        #expect(await starts == [date(atNight)])
        #expect(try store.record() == record)
    }

    /// The only alarm goes, because the race has no time any more, and then the race is back.
    @Test func theOnlyAlarmComesBack() async throws {
        await system.allowNotifications(false)
        try await app(season(nil))
        try await widget(season("2030-03-10", minutesAgo: 5))
        #expect(await system.alarms.isEmpty)
        #expect(await system.notifications.isEmpty)
        try await widget(season(nil, minutesAgo: 1))
        #expect(await starts == [date(atNight)])
    }

    /// The race moves to the day, where a notification takes the place of the alarm. iOS ends the widget before that.
    @Test func aWidgetThatIsEndedLeavesTheAlarm() async throws {
        try store.save(yes(season(nil)))
        try await app(season(nil))
        let moved = season("2030-03-10T14:00:00Z", minutesAgo: 1)
        let store = store
        await system.interrupt { _ = try? store.takeTurn(UUID(), at: .now + 60) }
        await #expect(throws: ReminderTurn.Lost.self) { try await widget(moved) }
        #expect(await starts == [date(atNight)])
        // The next one finishes it.
        let now = now
        let later = ReminderSync(store: store, system: system) { .now + 120 }
        #expect(
            try await later.catchUp(timeZone: london) { ReminderMoment(season: moved, bigRaces: [], now: now) } != nil)
        #expect(await system.alarms.isEmpty)
        let notifications = await system.notifications.values
        #expect(notifications.contains { $0.kind == .session })
    }

    /// The widget plans for the big races too, or their alarms would go.
    @Test func theAlarmOfABigRaceStays() async throws {
        let race = BigRace.sample("Long", start: "2030-03-09T15:00:00Z", length: .hours(24))
        var settings = yes(season(nil))
        settings.setReminder(.alarm, for: race)
        try store.save(settings)
        let (old, new, now) = (season(nil), season("2030-03-10T02:30:00Z", minutesAgo: 1), now)
        _ = try await sync.run(timeZone: london) { ReminderMoment(season: old, bigRaces: [race], now: now) }
        _ = try await sync.catchUp(timeZone: london) { ReminderMoment(season: new, bigRaces: [race], now: now) }
        #expect(await Set(starts) == [date("2030-03-09T15:00:00Z"), date("2030-03-10T02:30:00Z")])
    }

    // MARK: Turns

    // A turn ends by itself after a while. On a busy machine a test can take longer, so these have their own clock.

    /// The season is read in the turn, so the later run has the later one, whoever began first.
    @Test func oneRunWaitsForTheOther() async throws {
        try await app(season(nil))
        let other = UUID()
        #expect(try store.takeTurn(other, at: now))
        let (now, london) = (now, london)
        let sync = ReminderSync(store: store, system: system) { now }
        let moved = season("2030-03-10T02:30:00Z", minutesAgo: 1)
        async let app = sync.run(timeZone: london) {
            ReminderMoment(season: moved, bigRaces: [], now: now, isOpen: false)
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(await starts == [date(atNight)])
        store.endTurn(other)
        #expect(try await app != nil)
        #expect(await starts == [date("2030-03-10T02:30:00Z")])
    }

    @Test func aWidgetDoesNotWaitLong() async throws {
        try await app(season(nil))
        #expect(try store.takeTurn(UUID(), at: now))
        // Half a second later at each look, so that the widget gives up long before the turn is over.
        let now = now
        let looks = Mutex(0.0)
        let sync = ReminderSync(store: store, system: system) {
            looks.withLock { looks in
                looks += 1
                return now + looks / 2
            }
        }
        let moved = season("2030-03-10T02:30:00Z", minutesAgo: 1)
        await #expect(throws: ReminderTurn.Unavailable.self) {
            try await sync.catchUp(timeZone: london) { ReminderMoment(season: moved, bigRaces: [], now: now) }
        }
    }

    /// iOS suspends the app in the middle of its run, and the widget plans meanwhile. The app must not go on with what
    /// it knew before.
    @Test func whoeverHasLostTheTurnStops() async throws {
        try await app(season(nil))
        let (store, system, now, london) = (store, system, now, london)
        let early = season("2030-03-10T02:00:00Z", minutesAgo: 5)
        let late = season("2030-03-10T02:30:00Z", minutesAgo: 1)
        await system.interrupt {
            // Its turn is over by then.
            let later = ReminderSync(store: store, system: system) { .now + 60 }
            _ = try? await later.catchUp(timeZone: london) { ReminderMoment(season: late, bigRaces: [], now: now) }
        }
        await #expect(throws: ReminderTurn.Lost.self) { try await app(early) }
        #expect(try store.record().alarms.map(\.start) == [date("2030-03-10T02:30:00Z")])
        // What the app was just setting is one too many until the next run.
        try await app(late)
        #expect(await starts == [date("2030-03-10T02:30:00Z")])
    }

    @Test func aTurnEndsByItself() throws {
        let (first, second) = (UUID(), UUID())
        #expect(try store.takeTurn(first, at: now))
        #expect(try !store.takeTurn(second, at: now + 9))
        // Whoever goes on gets more time.
        try store.keepTurn(first, at: now + 9)
        #expect(try !store.takeTurn(second, at: now + 18))
        #expect(try store.takeTurn(second, at: now + 19))
        #expect(throws: ReminderTurn.Lost.self) { try store.keepTurn(first, at: now + 19) }
        // Ending a turn that is lost does not end the other one.
        store.endTurn(first)
        #expect(try !store.takeTurn(first, at: now + 20))
        store.endTurn(second)
        #expect(try store.takeTurn(first, at: now + 20))
        // The clock was wrong and is set back by a day.
        #expect(try store.takeTurn(second, at: now - 86400))
    }

    @Test func aRunThatWasCutShortIsMadeUpFor() async throws {
        try await app(season(nil))
        let moved = season("2030-03-10T02:30:00Z", minutesAgo: 1)
        let (store, now) = (store, now)
        await system.interrupt { _ = try? store.takeTurn(UUID(), at: .now + 60) }
        await #expect(throws: ReminderTurn.Lost.self) { try await app(moved) }
        let later = ReminderSync(store: store, system: system) { .now + 120 }
        #expect(
            try await later.catchUp(timeZone: london) { ReminderMoment(season: moved, bigRaces: [], now: now) } != nil)
        #expect(await starts == [date("2030-03-10T02:30:00Z")])
    }
}
