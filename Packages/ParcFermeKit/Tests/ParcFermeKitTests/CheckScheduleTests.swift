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
            ("2030-03-10T13:20:00Z", 0.5), ("2030-03-10T13:50:00Z", 24),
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

    @Test func openingTheAppOnAnotherDayDoesNot() async {
        let device = Device("2030-03-04T08:00:00Z", published: published)
        device.serve(2030, [spring, summer, autumn])
        await device.updater.refresh()
        device.now += hour
        #expect(await device.updater.refresh(isOpening: true) == false)
    }
}
