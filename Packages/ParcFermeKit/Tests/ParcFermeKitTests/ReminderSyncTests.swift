import Foundation
import Testing

@testable import ParcFermeKit

/// Stands in for what iOS holds.
private actor FakeSystem: ReminderSystem {
    private(set) var notifications: [String: PlannedNotification] = [:]
    private(set) var added = 0
    private(set) var alarms: [UUID: SessionAlarm] = [:]
    private var refuses = false
    private var alarmLimit = Int.max
    private var allowsAlarms = true

    func refuse(_ refuses: Bool) { self.refuses = refuses }
    func forget(_ id: String) { notifications[id] = nil }
    func limitAlarms(to limit: Int) { alarmLimit = limit }
    func allowAlarms(_ allows: Bool) { allowsAlarms = allows }
    func loseAlarms() { alarms = [:] }

    func canNotify() -> Bool { true }
    func pendingNotifications() -> [String: Date] { notifications.mapValues(\.fireDate) }

    func add(_ notification: PlannedNotification) throws {
        if refuses { throw CocoaError(.featureUnsupported) }
        notifications[notification.id] = notification
        added += 1
        // What iOS would do without a word.
        #expect(notifications.count <= 64)
    }

    func removeNotifications(_ ids: Set<String>) { notifications = notifications.filter { !ids.contains($0.key) } }

    func canSetAlarms() -> Bool { allowsAlarms }
    func pendingAlarms() -> Set<UUID> { Set(alarms.keys) }

    func setAlarm(_ alarm: SessionAlarm) throws {
        // As iOS does with an ID that it has already.
        guard allowsAlarms, alarms[alarm.id] == nil, alarms.count < alarmLimit else {
            throw CocoaError(.featureUnsupported)
        }
        alarms[alarm.id] = alarm
        added += 1
    }

    func cancelAlarm(_ id: UUID) { alarms[id] = nil }
}

struct ReminderSyncTests {
    private let folder = TemporaryFolder()
    private let system = FakeSystem()
    private let store: ReminderStore
    private let now = date("2030-05-01T12:00:00Z")

    init() throws {
        store = ReminderStore(folder: folder.url)
        var settings = ReminderSettings()
        settings.notifies = true
        try store.save(settings)
    }

    private func run(_ season: Season, at now: Date? = nil) async throws {
        try await ReminderSync(store: store, system: system)
            .run(season: season, now: now ?? self.now, timeZone: zone("Europe/London"), isOpen: false)
    }

    private func season(_ times: String...) -> Season {
        Season(
            year: 2_030,
            races: times.enumerated().map { index, time in
                .sample("Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: time])
            }, source: .bundled(Day("2029-12-01")!))
    }

    @Test func changesOnlyWhatDiffers() async throws {
        try await run(season("2030-05-05T13:00:00Z", "2030-05-12T13:00:00Z"))
        #expect(await system.added == 2)
        try await run(season("2030-05-05T13:00:00Z", "2030-05-12T13:00:00Z"))
        #expect(await system.added == 2)
        try await run(season("2030-05-05T13:00:00Z", "2030-05-12T15:00:00Z"))
        #expect(await system.added == 3)
        #expect(
            await system.notifications.values.map(\.fireDate).sorted() == [
                date("2030-05-05T12:45:00Z"), date("2030-05-12T14:45:00Z"),
            ])
        try await run(season("2030-05-05T13:00:00Z", "2030-05-12"))
        #expect(await system.notifications.count == 1)
    }

    /// The app is open. The person reads that a start has moved, and closes the app.
    @Test func newsThatWasReadDoesNotComeBack() async throws {
        let race = Race.sample(times: [.race: "2030-05-05T15:00:00Z"])
        let move = StartMove(
            session: SessionReference(year: 2030, race: race, kind: .race), from: .at(date("2030-05-05T13:00:00Z")),
            noticed: now - 60)
        let season = Season(year: 2030, races: [race], source: .api(now - 60), moves: [move])
        let sync = ReminderSync(store: store, system: system)
        func run(isOpen: Bool, read: [StartNews] = []) async throws -> ReminderPlan {
            try await sync.run(season: season, now: now, timeZone: .gmt, isOpen: isOpen, read: read)
        }
        #expect(try await run(isOpen: false).notifications.map(\.kind) == [.news, .session])
        let open = try await run(isOpen: true)
        #expect(open.news.count == 1)
        #expect(await system.notifications.values.map(\.kind) == [.session])
        #expect(try await run(isOpen: true, read: open.news).news.isEmpty)
        #expect(try await run(isOpen: false).news.isEmpty)
        #expect(await system.notifications.values.map(\.kind) == [.session])
    }

    @Test func turningItOffTakesEverythingAway() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        try store.save(ReminderSettings())
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(await system.notifications.isEmpty)
    }

    @Test func putsBackWhatIOSLost() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        await system.forget(try #require(await system.notifications.keys.first))
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(await system.notifications.count == 1)
    }

    @Test func triesAgainAfterARefusal() async throws {
        await system.refuse(true)
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(try store.record().notifications.isEmpty)
        await system.refuse(false)
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(await system.notifications.count == 1)
    }

    @Test func aRefusedChangeDoesNotComeTwice() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        try change { $0.lead = 5 }
        await system.refuse(true)
        try await run(season("2030-05-05T13:00:00Z"))
        await system.refuse(false)
        #expect(await system.notifications.values.map(\.fireDate) == [date("2030-05-05T12:45:00Z")])
        await system.forget(try #require(await system.notifications.keys.first))  // It came, at 12:45.
        try await run(season("2030-05-05T13:00:00Z"), at: date("2030-05-05T12:46:00Z"))
        #expect(await system.notifications.isEmpty)
    }

    @Test func goesByWhatIOSHoldsIfTheRecordWasNotSaved() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        let old = try store.record()
        try change { $0.lead = 5 }
        try await run(season("2030-05-05T13:00:00Z"))
        try store.save(old)
        try await run(season("2030-05-05T13:00:00Z"), at: date("2030-05-05T12:46:00Z"))
        #expect(await system.notifications.values.map(\.fireDate) == [date("2030-05-05T12:55:00Z")])
    }

    private func change(_ edit: (inout ReminderSettings) -> Void) throws {
        var settings = try store.settings()
        edit(&settings)
        try store.save(settings)
    }

    @Test func remembersWhatHasComeAcrossRuns() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        await system.forget(try #require(await system.notifications.keys.first))  // It came, at 12:45.
        var settings = try store.settings()
        settings.lead = 5
        try store.save(settings)
        for time in ["2030-05-05T12:46:00Z", "2030-05-05T12:47:00Z"] {
            try await run(season("2030-05-05T13:00:00Z"), at: date(time))
            #expect(await system.notifications.isEmpty)
        }
    }

    @Test func neverHoldsMoreThanIOSKeeps() async throws {
        let times = (0..<90).map { now.addingTimeInterval(Double($0) * 24 * 3600 + 7200) }
        func season(from first: Int) -> Season {
            Season(
                year: 2_030,
                races: times.indices.dropFirst(first).map { index in
                    let time = times[index].formatted(.iso8601)
                    return .sample("Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: time])
                }, source: .bundled(Day("2029-12-01")!))
        }
        try await run(season(from: 0))
        #expect(await system.notifications.count == 64)
        // Others take their place. The fake checks that there is never one too many on the way.
        try await run(season(from: 20))
        #expect(await system.notifications.count == 64)
    }

    @Test func changesNothingIfTheSettingsCannotBeRead() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        try Data("not settings".utf8).write(to: folder.url.appending(path: "settings.json"))
        await #expect(throws: DecodingError.self) { try await run(season("2030-05-05T13:00:00Z")) }
        #expect(await system.notifications.count == 1)
    }

    @Test func aDamagedRecordIsWrittenAgain() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        try Data("{}".utf8).write(to: folder.url.appending(path: "record.json"))
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(await system.notifications.count == 1)
        #expect(try store.record().notifications.count == 1)
    }

    // MARK: Alarms

    /// A season with a race at 1:00 AM on each of these days, and a yes to all of them.
    private func nights(_ days: String...) throws -> Season {
        let season = Season(
            year: 2_030,
            races: days.enumerated().map { index, day in
                .sample("Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: "\(day)T00:00:00Z"])
            }, source: .bundled(Day("2029-12-01")!))
        var settings = try store.settings()
        settings.acceptAll(like: season.reference(to: .race, of: season.races[0]))
        try store.save(settings)
        return season
    }

    @Test func setsEachAlarmOnce() async throws {
        let season = try nights("2030-05-05", "2030-05-12")
        try await run(season)
        try await run(season)
        #expect(await system.alarms.count == 2)
        #expect(await system.added == 2)
    }

    @Test func anAlarmForAMovedRaceIsNotLeftBehind() async throws {
        try await run(try nights("2030-05-05"))
        try await run(try nights("2030-05-06"))
        #expect(await system.alarms.values.map(\.fireDate) == [date("2030-05-05T23:45:00Z")])
        #expect(try store.record().changes.count == 1)
    }

    @Test func removesAlarmsThatItDoesNotKnow() async throws {
        try await run(try nights("2030-05-05"))
        // The record is lost, and the race has moved.
        try FileManager.default.removeItem(at: folder.url.appending(path: "record.json"))
        try await run(try nights("2030-05-06"))
        #expect(await system.alarms.values.map(\.fireDate) == [date("2030-05-05T23:45:00Z")])
    }

    @Test func putsBackLostAlarms() async throws {
        let season = try nights("2030-05-05")
        try await run(season)
        await system.loseAlarms()
        try await run(season)
        #expect(await system.alarms.count == 1)
    }

    @Test func aRefusedAlarmBecomesANotificationUntilItCanBeSet() async throws {
        let season = try nights("2030-05-05", "2030-05-12", "2030-05-19")
        await system.limitAlarms(to: 1)
        try await run(season)
        // The next one has the alarm.
        #expect(await system.alarms.values.map(\.raceName) == ["Race 0 Grand Prix"])
        #expect(await system.notifications.count == 2)
        await system.limitAlarms(to: 10)
        try await run(season)
        #expect(await system.alarms.count == 3)
        #expect(await system.notifications.isEmpty)
    }

    @Test func alarmsThatAreNotAllowedAreNotTried() async throws {
        let season = try nights("2030-05-05")
        await system.allowAlarms(false)
        try await run(season)
        #expect(await system.alarms.isEmpty)
        #expect(await system.notifications.count == 1)
    }

    /// Such as from the first version, which knew no alarms.
    @Test func readsTheRecordOfAnOlderVersion() async throws {
        try await run(season("2030-05-05T13:00:00Z"))
        let url = folder.url.appending(path: "record.json")
        let record = try #require(String(data: Data(contentsOf: url), encoding: .utf8))
        let fields = ["alarms", "rang", "offered", "changes", "suspended"].map { "\"\($0)\":[]" }
        var older = record.replacingOccurrences(of: "\"kind\":\"session\",", with: "")
        for field in fields { older = older.replacingOccurrences(of: "\(field),", with: "") }
        for field in fields { older = older.replacingOccurrences(of: ",\(field)", with: "") }
        #expect(older.count < record.count)
        try Data(older.utf8).write(to: url)
        #expect(try store.record().notifications.count == 1)
        try await run(season("2030-05-05T13:00:00Z"))
        #expect(await system.added == 1)
    }

    @Test func aChangeStaysUntilItIsRead() async throws {
        try await run(try nights("2030-05-05"))
        let season = try nights("2030-05-06")
        try await run(season)
        try await run(season)
        let change = try #require(try store.record().changes.first)
        try await ReminderSync(store: store, system: system).run(
            season: season, now: now, timeZone: zone("Europe/London"), isOpen: true, dismissed: [change.id])
        #expect(try store.record().changes.isEmpty)
    }

    @Test func settingsFromAnOlderVersionKeepWhatTheyHave() throws {
        try Data(#"{"notifies": true, "lead": 30}"#.utf8).write(to: folder.url.appending(path: "settings.json"))
        var expected = ReminderSettings()
        expected.notifies = true
        expected.lead = 30
        #expect(try store.settings() == expected)
    }
}
