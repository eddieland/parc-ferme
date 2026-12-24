import Foundation
import Testing

@testable import ParcFermeKit

/// A device with a folder, a clock and a server, all invented.
private final class Device: @unchecked Sendable {
    let folder = TemporaryFolder()
    let server = FakeServer { _ in throw URLError(.notConnectedToInternet) }
    let store: SeasonStore
    let updater: SeasonUpdater
    private let clock: Clock

    final class Clock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    var now: Date {
        get { clock.now }
        set { clock.now = newValue }
    }

    init(_ now: String, published: [PublishedCalendar]) {
        let clock = Clock(date(now))
        self.clock = clock
        store = SeasonStore(folder: folder.url, published: published)
        updater = SeasonUpdater(store: store, client: server.client) { clock.now }
    }

    func write(_ text: String, to name: String) throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.url.appending(path: name))
    }

    /// Answers with these races, and with these cancelled ones when asked for them.
    func serve(_ year: Int, _ races: [Race], cancelled: [Race] = []) {
        server.reply { url in
            let isCancelledList = url.path().contains("alpha")
            guard isCancelledList || url.path().contains("/\(year)/") else {
                return (200, [:], Answer.races(Int(url.pathComponents[3])!, []))
            }
            return (200, [:], isCancelledList ? Answer.cancelled(year, cancelled) : Answer.races(year, races))
        }
    }
}

private let hour: TimeInterval = 3600
private let spring = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10T13:00:00Z"])
private let summer = Race.sample("Summer Grand Prix", circuit: "summer", times: [.race: "2030-06-09T13:00:00Z"])
private let autumn = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T13:00:00Z"])
private let published = [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: [spring, summer, autumn])]

struct SeasonStoreTests {
    @Test func worksOfflineFromTheFirstLaunch() async {
        let device = Device("2029-12-23T12:00:00Z", published: published)
        // In the off-season, before the season's own year: the next session is the first of next season.
        #expect(device.store.nextSession(after: device.now)?.race == spring)
        #expect(await device.updater.refresh() == false)
        #expect(device.store.nextSession(after: device.now)?.race == spring)
        #expect(device.store.season(at: device.now)?.source == .bundled(Day("2029-12-01")!))
    }

    /// As before the first unlock after a restart. The calendar in the app must not pass for what the API said.
    @Test func tellsAnUnreadableFileFromNone() throws {
        let device = Device("2030-01-10T12:00:00Z", published: published)
        #expect(try device.store.readableSeason(at: device.now) == device.store.season(at: device.now))
        try device.write("{}", to: "season-2030.json")
        #expect(try device.store.readableSeason(at: device.now) != nil)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: device.folder.url.appending(path: "season-2030.json").path())
        #expect(throws: CocoaError.self) { try device.store.readableSeason(at: device.now) }
    }

    @Test func callersAtTheSameTimeShareOneRequest() async {
        let device = Device("2030-01-10T12:00:00Z", published: published)
        device.server.reply { _ in
            Thread.sleep(forTimeInterval: 0.2)  // So that the second one asks in the meantime.
            return (200, [:], Answer.races(2030, [spring, summer, autumn]))
        }
        async let first = device.updater.refresh()
        async let second = device.updater.refresh()
        #expect(await [first, second] == [true, true])
        #expect(device.server.requests.count == 1)
    }

    @Test func theBundledCalendarAnswersToday() throws {
        let folder = TemporaryFolder()
        let next = try #require(SeasonStore(folder: folder.url).nextSession(after: date("2026-12-23T12:00:00Z")))
        #expect(next.race.name == "Bahrain Grand Prix")
        #expect(next.session.kind == .practice1)
        #expect(next.start == date("2027-03-12T11:30:00Z"))
    }

    @Test(arguments: ["", "{", "[]", "{\"version\":1}", "not json"])
    func ignoresADamagedCache(text: String) async throws {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        try device.write(text, to: "season-2030.json")
        try device.write(text, to: "last-attempt.json")
        #expect(device.store.nextSession(after: device.now)?.race == spring)
        // And the next answer replaces it.
        device.serve(2030, [summer, spring, autumn])
        #expect(await device.updater.refresh())
        #expect(device.store.record(year: 2030)?.races.count == 3)
    }

    @Test func ignoresACacheFromAnotherVersion() throws {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        var record = SeasonRecord.updated(nil, year: 2030, races: [summer], at: device.now)
        record.version += 1
        try device.write(#require(String(bytes: JSONEncoder().encode(record), encoding: .utf8)), to: "season-2030.json")
        #expect(device.store.record(year: 2030) == nil)
        #expect(device.store.season(at: device.now)?.source == .bundled(Day("2029-12-01")!))
    }

    @Test func goesThroughAChangeOfYear() async {
        let nextYear = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2031-03-09T13:00:00Z"])
        let device = Device("2030-09-08T12:00:00Z", published: published)
        #expect(device.store.yearToFetch(at: device.now) == 2030)

        // The last race has started: the season stays on screen, and the app looks for the next one.
        device.now = date("2030-09-08T13:00:00Z")
        device.serve(2030, [spring, summer, autumn])
        #expect(await device.updater.refresh() == false)
        #expect(device.server.requests.last?.url?.path().contains("/2031/") == true)
        #expect(device.store.nextSession(after: device.now) == nil)
        #expect(device.store.season(at: device.now)?.year == 2030)

        // Still so in January, with the API still empty.
        device.now = date("2031-01-02T00:00:00Z")
        #expect(device.store.yearToFetch(at: device.now) == 2031)
        #expect(await device.updater.refresh() == false)
        #expect(device.store.season(at: device.now)?.year == 2030)

        device.now += 25 * hour
        device.serve(2031, [nextYear])
        #expect(await device.updater.refresh())
        #expect(device.store.season(at: device.now)?.year == 2031)
        #expect(device.store.nextSession(after: device.now)?.start == date("2031-03-09T13:00:00Z"))
    }

    @Test func showsAnOldSeasonRatherThanNothing() {
        let device = Device("2034-01-01T00:00:00Z", published: published)
        #expect(device.store.season(at: device.now)?.year == 2030)
        #expect(device.store.nextSession(after: device.now) == nil)
        #expect(device.store.yearToFetch(at: device.now) == 2034)
    }
}

struct SeasonUpdaterTests {
    @Test func asksOnceADay() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        #expect(await device.updater.refresh())
        for _ in 1...23 {
            device.now += hour
            #expect(await device.updater.refresh() == false)
        }
        #expect(device.server.requests.count == 1)
        device.now += hour
        #expect(await device.updater.refresh())
        #expect(device.server.requests.count == 2)
    }

    @Test func remembersAcrossLaunches() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        let now = device.now
        await SeasonUpdater(store: device.store, client: device.server.client) { now }.refresh()
        #expect(device.server.requests.count == 1)
    }

    @Test func manyCallersMakeOneRequest() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await withTaskGroup { group in
            for _ in 0..<20 { group.addTask { _ = await device.updater.refresh() } }
        }
        #expect(device.server.requests.count == 1)
    }

    /// The app and the widget extension are two processes, each with its own store and updater.
    @Test func theAppAndTheWidgetShareOneLimit() async {
        let folder = TemporaryFolder()
        let started = await withTaskGroup { group in
            for _ in 0..<50 {
                group.addTask { [url = folder.url] in
                    SeasonStore(folder: url)
                        .startAttempt(SeasonStore.Attempt(date: date("2030-01-01T00:00:00Z"), wait: 60))
                }
            }
            return await group.reduce(into: 0) { $0 += $1 ? 1 : 0 }
        }
        #expect(started == 1)
    }

    /// iOS can suspend the app during its request. It then gets its answer, or none, long after the widget has asked.
    @Test(arguments: [false, true])
    func anAppThatWakesUpLateChangesNothing(getsAnAnswer: Bool) async {
        let folder = TemporaryFolder()
        let store = SeasonStore(folder: folder.url, published: published)
        let early = date("2030-01-01T00:00:00Z")
        let late = early + 7 * hour
        let later = late + 25 * hour
        let refusal = FakeServer { _ in (429, ["Retry-After": "432000"], Data()) }
        let news = FakeServer { _ in (200, [:], Answer.races(2030, [spring, summer, autumn])) }
        let app = JolpicaClient(userAgent: "Example/1.0") { request in
            // The app sleeps here. Meanwhile the widget gets an answer, and is later told to wait for five days.
            #expect(await SeasonUpdater(store: store, client: news.client) { late }.refresh())
            await SeasonUpdater(store: store, client: refusal.client) { later }.refresh()
            guard getsAnAnswer else { throw URLError(.networkConnectionLost) }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Answer.races(2030, [spring]), response)
        }
        #expect(await SeasonUpdater(store: store, client: app) { early }.refresh() == false)
        #expect(refusal.requests.count == 1)
        #expect(store.lastAttempt == SeasonStore.Attempt(date: later, wait: 120 * hour))
        #expect(store.season(year: 2030)?.races.count == 3)
        #expect(store.season(year: 2030)?.source == .api(late))
    }

    @Test func aWeakSignalHoldsUpNobodyForLong() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.server.reply { _ in throw URLError(.timedOut) }
        await device.updater.refresh()
        device.serve(2030, [spring, summer, autumn])
        device.now += 15 * 60 - 1
        #expect(await device.updater.refresh() == false)
        device.now += 1
        #expect(await device.updater.refresh())
    }

    @Test func aWidgetComesBackWhenAFetchIsDue() {
        let folder = TemporaryFolder()
        let store = SeasonStore(folder: folder.url)
        let now = date("2030-01-01T00:00:00Z")
        #expect(store.nextFetch(after: now) == now + 6 * 3600)
        #expect(store.startAttempt(SeasonStore.Attempt(date: now, wait: 24 * 3600)))
        #expect(store.nextFetch(after: now) == now + 24 * 3600)
        // Offline does not count as an attempt, but does not wake the widget all the time either.
        store.finishAttempt(SeasonStore.Attempt(date: now, wait: 0))
        #expect(store.nextFetch(after: now) == now + 6 * 3600)
    }

    @Test func asksTwiceADayNearARace() async {
        let device = Device("2030-03-08T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now += 12 * hour - 1
        await device.updater.refresh()
        #expect(device.server.requests.count == 1)
        device.now += 1
        await device.updater.refresh()
        #expect(device.server.requests.count == 2)
    }

    @Test(
        arguments: [(nil, 6 * hour), ("60", 6 * hour), ("90000", 25 * hour), ("99999999999", 7 * 24 * hour)]
            as [(String?, TimeInterval)])
    func waitsAfterARefusal(retryAfter: String?, wait: TimeInterval) async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.server.reply { _ in (429, retryAfter.map { ["Retry-After": $0] } ?? [:], Data()) }
        await device.updater.refresh()
        device.now += wait - 1
        await device.updater.refresh()
        #expect(device.server.requests.count == 1)
        device.now += 1
        await device.updater.refresh()
        #expect(device.server.requests.count == 2)
    }

    @Test func aFailureKeepsWhatIsThere() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, autumn], cancelled: [summer])
        await device.updater.refresh()
        let races = device.store.season(at: device.now)?.races
        #expect(races?.map(\.status) == [.scheduled, .cancelled, .scheduled])
        device.now += 25 * hour
        device.server.reply { _ in throw URLError(.timedOut) }
        #expect(await device.updater.refresh() == false)
        // An empty list is not news of 24 cancellations.
        device.now += 25 * hour
        device.serve(2030, [])
        #expect(await device.updater.refresh() == false)
        #expect(device.store.season(at: device.now)?.races == races)
    }

    @Test func asksAboutCancellationsOnlyWhenARaceIsMissing() async {
        let device = Device("2030-04-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        #expect(device.server.requests.count == 1)

        device.now += 25 * hour
        device.serve(2030, [spring, autumn])
        await device.updater.refresh()
        #expect(device.server.requests.count == 3)
        #expect(device.store.season(at: device.now)?.races[1].status == .notConfirmed)

        device.now += 25 * hour
        device.serve(2030, [spring, autumn], cancelled: [summer])
        await device.updater.refresh()
        #expect(device.store.season(at: device.now)?.races[1].status == .cancelled)
        #expect(device.store.nextSession(after: device.now)?.race.name == "Autumn Grand Prix")

        // Once its date has passed there is nothing left to find out.
        let count = device.server.requests.count
        device.now = date("2030-07-01T00:00:00Z")
        await device.updater.refresh()
        #expect(device.server.requests.count == count + 1)
        #expect(device.store.season(at: device.now)?.races[1].status == .cancelled)
    }

    @Test func theAlphaEndpointCanFailWithoutHarm() async {
        let device = Device("2030-04-01T00:00:00Z", published: published)
        device.server.reply { url in
            url.path().contains("alpha")
                ? (429, ["Retry-After": "172800"], Data()) : (200, [:], Answer.races(2030, [spring, autumn]))
        }
        #expect(await device.updater.refresh())
        #expect(device.store.season(at: device.now)?.races.map(\.status) == [.scheduled, .notConfirmed, .scheduled])
        #expect(device.store.lastAttempt?.wait == 48 * hour)
    }

    @Test func offlineDoesNotUseUpTheDay() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        await device.updater.refresh()
        device.serve(2030, [spring, summer, autumn])
        #expect(await device.updater.refresh())
    }

    @Test func aCancelledCallerStillGetsTheAnswer() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        let client = JolpicaClient(userAgent: "Example/1.0") { request in
            // Fails at once if the cancellation reaches it, as a real request does.
            try await Task.sleep(for: .milliseconds(50))
            return (
                Answer.races(2030, [spring, summer, autumn]),
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            )
        }
        let now = device.now
        let updater = SeasonUpdater(store: device.store, client: client) { now }
        let caller = Task { await updater.refresh() }
        caller.cancel()
        #expect(await caller.value)
        #expect(device.store.lastAttempt?.wait == 24 * hour)
    }

    @Test func aClockSetBackALittleIsNotAWayAroundTheWait() async {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now -= 60
        await device.updater.refresh()
        #expect(device.server.requests.count == 1)
    }

    @Test func recoversFromAClockThatWasAhead() async {
        let device = Device("2035-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now = date("2030-01-01T00:00:00Z")
        #expect(await device.updater.refresh())
    }

    @Test func doesNotAskIfItCannotRememberAsking() async throws {
        let device = Device("2030-01-01T00:00:00Z", published: published)
        device.serve(2030, [spring])
        // A file where the folder should be.
        try Data().write(to: device.folder.url)
        #expect(await device.updater.refresh() == false)
        #expect(device.server.requests.isEmpty)
    }
}
