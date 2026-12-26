import Foundation
import Testing

@testable import ParcFermeKit

struct SunTimesTests {
    @Test func atlantaInNorthernSummer() throws {
        // US Naval Observatory's 2007 Atlanta table, June 21. Its times are EST even in June.
        // https://github.com/brandon-rhodes/pyephem/blob/master/ephem/tests/usno/riset_sun.txt
        let day = try #require(Day("2007-06-21"))
        let zone = zone("Etc/GMT+5")
        let latitude = 33 + 46.0 / 60
        let longitude = -84 - 25.0 / 60
        let rise = SunTimes.crossing(rising: true, on: day, in: zone, latitude: latitude, longitude: longitude)
        let set = SunTimes.crossing(rising: false, on: day, in: zone, latitude: latitude, longitude: longitude)
        #expect(rise == date("2007-06-21T10:27:00Z"))
        #expect(set == date("2007-06-22T00:51:00Z"))
    }

    @Test func wellingtonOnItsLocalDay() throws {
        // Astral 3.2's test_Wellington, using the observer from its conftest fixture.
        // https://pypi.org/project/astral/3.2/#files
        let day = try #require(Day("2020-02-11"))
        let zone = zone("Pacific/Auckland")
        let rise = try #require(
            SunTimes.crossing(rising: true, on: day, in: zone, latitude: -41.33, longitude: 174.766666))
        let set = SunTimes.crossing(rising: false, on: day, in: zone, latitude: -41.33, longitude: 174.766666)
        #expect(abs(rise.timeIntervalSince(date("2020-02-10T17:38:42Z"))) <= 60)
        #expect(set == date("2020-02-11T07:31:00Z"))
    }

    // PyEphem 4.2.1 at sea level, with pressure 0 and the solar centre on a -50 arcminute horizon.
    @Test(arguments: [
        (179.9, "2027-06-20T18:30:00Z", "2027-06-21T05:34:00Z"),
        (-179.9, "2027-06-20T18:29:00Z", "2027-06-21T05:33:00Z"),
    ])
    func onBothSidesOfThe180thMeridian(longitude: Double, sunrise: String, sunset: String) throws {
        let day = try #require(Day("2027-06-21"))
        let zone = zone("Pacific/Fiji")
        let rise = SunTimes.crossing(rising: true, on: day, in: zone, latitude: -17.7, longitude: longitude)
        let set = SunTimes.crossing(rising: false, on: day, in: zone, latitude: -17.7, longitude: longitude)
        #expect(rise == date(sunrise))
        #expect(set == date(sunset))
    }

    @Test func theMidnightSunAtTromso() throws {
        // Astral 3.2's test_NorwaySunUp observes neither sunrise nor sunset on this day.
        let day = try #require(Day("2019-06-05"))
        let zone = zone("Europe/Oslo")
        #expect(SunTimes.crossing(rising: true, on: day, in: zone, latitude: 69.6, longitude: 18.95) == nil)
        #expect(SunTimes.crossing(rising: false, on: day, in: zone, latitude: 69.6, longitude: 18.95) == nil)
    }

    @Test func daytonaSunrise() throws {
        let day = try #require(Day("2027-01-31"))
        let zone = zone("America/New_York")
        let rise = SunTimes.crossing(rising: true, on: day, in: zone, latitude: 29.1853, longitude: -81.0708)
        // PyEphem gives 07:13:50 EST at the speedway.
        #expect(rise == date("2027-01-31T12:14:00Z"))
    }
}
