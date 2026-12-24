import Foundation
import Testing

@testable import ParcFermeKit

struct WakingHoursTests {
    private let london = zone("Europe/London")
    private let newYork = zone("America/New_York")

    @Test func startCountsAndEndDoesNot() {
        let hours = WakingHours()
        #expect(!hours.contains(date("2030-01-10T07:59:59Z"), in: london))
        #expect(hours.contains(date("2030-01-10T08:00:00Z"), in: london))
        #expect(hours.contains(date("2030-01-10T22:59:59Z"), in: london))
        #expect(!hours.contains(date("2030-01-10T23:00:00Z"), in: london))
    }

    @Test func canCrossMidnight() {
        let hours = WakingHours(start: 10 * 60, end: 2 * 60)
        #expect(hours.contains(date("2030-01-10T23:30:00Z"), in: london))
        #expect(hours.contains(date("2030-01-10T01:59:00Z"), in: london))
        #expect(!hours.contains(date("2030-01-10T02:00:00Z"), in: london))
        #expect(!hours.contains(date("2030-01-10T09:59:00Z"), in: london))
    }

    @Test func areAlwaysOnWhenTheyEndWhereTheyStart() {
        let hours = WakingHours(start: 480, end: 480)
        #expect(hours.contains(date("2030-01-10T03:00:00Z"), in: london))
        #expect(hours.contains(date("2030-01-10T08:00:00Z"), in: london))
    }

    @Test func areOnTheClockWhereSomeoneIs() {
        // 12:30 UTC is 7:30 in New York in winter, and 8:30 from March 14, 2027.
        #expect(!WakingHours().contains(date("2027-03-13T12:30:00Z"), in: newYork))
        #expect(WakingHours().contains(date("2027-03-14T12:30:00Z"), in: newYork))
    }

    @Test func findTheNextTimeSomeoneGetsUp() {
        let hours = WakingHours()
        #expect(hours.nextStart(from: date("2030-01-10T08:00:00Z"), in: london) == date("2030-01-10T08:00:00Z"))
        #expect(hours.nextStart(from: date("2030-01-10T08:00:01Z"), in: london) == date("2030-01-11T08:00:00Z"))
        // The night the clocks go forward is an hour shorter.
        #expect(hours.nextStart(from: date("2027-03-14T04:00:00Z"), in: newYork) == date("2027-03-14T12:00:00Z"))
        // 2:30 does not exist that night, so the day starts at 3:00.
        let early = WakingHours(start: 150, end: 1_380)
        #expect(early.nextStart(from: date("2027-03-14T06:00:00Z"), in: newYork) == date("2027-03-14T07:00:00Z"))
    }
}
