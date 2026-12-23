import Foundation
import Testing

@testable import ParcFermeKit

/// Stands in for what iOS holds.
private actor FakeSystem: ReminderSystem {
    private(set) var notifications: [String: PlannedNotification] = [:]
    private(set) var added = 0
    private var refuses = false

    func refuse(_ refuses: Bool) { self.refuses = refuses }
    func forget(_ id: String) { notifications[id] = nil }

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
            .run(season: season, now: now ?? self.now, timeZone: zone("Europe/London"))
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

    @Test func settingsFromAnOlderVersionKeepWhatTheyHave() throws {
        try Data(#"{"notifies": true, "lead": 30}"#.utf8).write(to: folder.url.appending(path: "settings.json"))
        var expected = ReminderSettings()
        expected.notifies = true
        expected.lead = 30
        #expect(try store.settings() == expected)
    }
}
