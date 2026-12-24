import Foundation
import Testing

@testable import ParcFermeKit

private let hour: TimeInterval = 3600
private let spring = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10T13:00:00Z"])
private let summer = Race.sample("Summer Grand Prix", circuit: "summer", times: [.race: "2030-06-09T13:00:00Z"])
private let autumn = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T13:00:00Z"])
private let published = [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: [spring, summer, autumn])]

struct CheckScheduleTests {
    /// At each of these moments before the race at 13:00, the next request is due after so long.
    @Test(
        arguments: [
            ("2030-02-01T00:00:00Z", 24), ("2030-03-03T00:00:00Z", 13), ("2030-03-04T00:00:00Z", 6),
            ("2030-03-09T10:00:00Z", 3), ("2030-03-09T13:00:00Z", 1), ("2030-03-10T09:30:00Z", 0.5),
            ("2030-03-10T13:20:00Z", 0.5), ("2030-03-10T13:50:00Z", 1),
            ("2030-03-11T11:30:00Z", 1), ("2030-03-11T12:30:00Z", 24),
        ])
    func asksMoreOftenTheCloserARaceIs(now: String, hours: Double) async {
        let device = Device(now, published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        #expect(device.store.lastAttempt?.wait == hours * hour)
        #expect(device.store.nextFetch(after: device.now) == device.now + hours * hour)
        device.now += hours * hour - 1
        #expect(await device.updater.refresh() == false)
        device.now += 1
        #expect(await device.updater.refresh())
    }

    @Test func aFailureNearARaceDoesNotHoldItUpForHours() async {
        let device = Device("2030-03-10T11:00:00Z", published: published)
        device.server.reply { _ in (500, [:], Data()) }
        await device.updater.refresh()
        #expect(device.store.lastAttempt?.wait == hour / 2)
        // A server that is asked too often gets more time, also if it does not say how much.
        device.now += hour
        device.server.reply { _ in (429, [:], Data()) }
        await device.updater.refresh()
        #expect(device.store.lastAttempt?.wait == hour)
    }

    @Test func openingTheAppOnTheDayAsksSooner() async {
        let device = Device("2030-03-10T08:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh(isOpening: true)
        device.now += 10 * 60 - 1
        #expect(await device.updater.refresh(isOpening: true) == false)
        device.now += 1
        #expect(await device.updater.refresh() == false)
        #expect(await device.updater.refresh(isOpening: true))
        // But not after a refusal: that wait is the server's.
        device.now += 10 * 60
        device.server.reply { _ in (429, ["Retry-After": "7200"], Data()) }
        #expect(await device.updater.refresh(isOpening: true) == false)
        let count = device.server.requests.count
        device.now += hour
        await device.updater.refresh(isOpening: true)
        #expect(device.server.requests.count == count)
    }

    @Test func openingTheAppDoesNotAskSoonerAfterAFailure() async {
        let device = Device("2030-03-10T08:00:00Z", published: published)
        device.server.reply { _ in (500, [:], Data()) }
        await device.updater.refresh(isOpening: true)
        device.now += 10 * 60
        await device.updater.refresh(isOpening: true)
        #expect(device.server.requests.count == 1)
    }

    /// The race is put off to Monday, first without a time.
    @Test func asksAllDayOnTheDayOfASessionWithoutATime() async {
        let device = Device("2030-03-10T23:30:00Z", published: [])
        let unknown = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-11"])
        device.serve(2030, [unknown, summer])
        #expect(await device.updater.refresh())
        for _ in 0..<36 {
            #expect(device.store.lastAttempt?.wait == hour)
            device.now += hour
            #expect(await device.updater.refresh())
        }
    }

    @Test func seesALateStartOfTheLastRace() async {
        let device = Device("2030-09-08T12:45:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        #expect(await device.updater.refresh())
        let late = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T14:30:00Z"])
        device.now = date("2030-09-08T13:15:00Z")
        device.serve(2030, [spring, summer, late])
        #expect(await device.updater.refresh())
        #expect(device.store.nextSession(after: device.now)?.start == date("2030-09-08T14:30:00Z"))
        #expect(device.store.season(year: 2030)?.moves.map(\.from) == [.at(date("2030-09-08T13:00:00Z"))])
    }

    @Test func aCancelledRaceDoesNotDoubleTheRequests() async {
        let device = Device("2030-03-10T00:00:00Z", published: published)
        device.serve(2030, [spring, summer], cancelled: [autumn])
        for _ in 0..<24 {
            await device.updater.refresh()
            device.now += hour
        }
        #expect(cancellationRequests(device) == 2)
    }

    /// The endpoint for them is an alpha version and can go.
    @Test func aMissingEndpointDoesNotDoubleThemEither() async {
        let device = Device("2030-03-10T00:00:00Z", published: published)
        device.server.reply { url in
            url.path().contains("alpha") ? (404, [:], Data()) : (200, [:], Answer.races(2030, [spring, summer]))
        }
        for _ in 0..<24 {
            await device.updater.refresh()
            device.now += hour
        }
        #expect(cancellationRequests(device) == 2)
    }

    @Test func asksAtOnceWhenAnotherRaceGoesMissing() async {
        let device = Device("2030-03-10T00:00:00Z", published: published)
        device.serve(2030, [spring, summer], cancelled: [autumn])
        await device.updater.refresh()
        device.now += hour
        device.serve(2030, [spring], cancelled: [autumn])
        await device.updater.refresh()
        #expect(cancellationRequests(device) == 2)
    }

    @Test func asksEachTimeWhileANearRaceIsNotConfirmed() async {
        let device = Device("2030-03-10T00:00:00Z", published: published)
        device.serve(2030, [summer, autumn])
        for _ in 0..<3 {
            await device.updater.refresh()
            device.now += hour
        }
        #expect(cancellationRequests(device) == 3)
    }

    @Test func aClockThatWasAheadDoesNotStopTheQuestion() async {
        let device = Device("2030-05-01T00:00:00Z", published: published)
        device.serve(2030, [spring, summer])
        await device.updater.refresh()
        device.now = date("2030-03-20T00:00:00Z")
        device.serve(2030, [spring, summer], cancelled: [autumn])
        await device.updater.refresh()
        #expect(device.store.season(year: 2030)?.races.last?.status == .cancelled)
    }

    private func cancellationRequests(_ device: Device) -> Int {
        device.server.requests.count { $0.url?.path().contains("alpha") == true }
    }

    @Test func openingTheAppTheDayAfterAsksSooner() async {
        let device = Device("2030-03-11T10:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now += 10 * 60
        #expect(await device.updater.refresh(isOpening: true))
    }

    /// Monday in Honolulu goes on until 10:00 UTC on Tuesday, and a day after that still counts.
    @Test(arguments: [("2030-03-13T08:30:00Z", 1.0), ("2030-03-13T10:30:00Z", 24)])
    func theDayOfASessionIsTheVenues(now: String, hours: Double) {
        let race = Race.sample(
            "Spring Grand Prix", circuit: "spring", zone: "Pacific/Honolulu", times: [.race: "2030-03-11"])
        let schedule = CheckSchedule(starts: race.starts)
        #expect(schedule.wait(at: date(now)) == hours * hour)
    }

    @Test func aRefusalOfTheSecondRequestCountsToo() async {
        let device = Device("2030-03-10T11:00:00Z", published: published)
        device.server.reply { url in
            url.path().contains("alpha") ? (429, [:], Data()) : (200, [:], Answer.races(2030, [spring, summer]))
        }
        #expect(await device.updater.refresh(isOpening: true))
        device.now += hour - 1
        #expect(await device.updater.refresh(isOpening: true) == false)
        #expect(device.server.requests.count == 2)
    }

    @Test func aNoteFromTheFutureDoesNotStopTheWidget() {
        let folder = TemporaryFolder()
        let store = SeasonStore(folder: folder.url, published: published)
        let now = date("2030-01-01T00:00:00Z")
        #expect(store.startAttempt(SeasonStore.Attempt(date: now + 365 * 24 * hour, wait: 24 * hour)))
        #expect(store.nextFetch(after: now) == now + 6 * hour)
    }

    @Test func openingTheAppOnAnotherDayDoesNot() async {
        let device = Device("2030-03-04T08:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now += hour
        #expect(await device.updater.refresh(isOpening: true) == false)
    }
}
