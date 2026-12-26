import Foundation

/// Sunrise or sunset at the standard horizon. Longitude is positive east of Greenwich.
enum SunTimes {
    /// The crossing on the given civil day, rounded to the nearest minute. Nil during polar day or night.
    static func crossing(rising: Bool, on day: Day, in zone: TimeZone, latitude: Double, longitude: Double) -> Date? {
        let localNoon = day.noon(in: zone).timeIntervalSince1970 / 60
        let utcMidnight = day.start(in: .gmt).timeIntervalSince1970 / 60
        let meanNoon = utcMidnight + 720 - 4 * longitude
        let nearestNoon = meanNoon + 1440 * ((localNoon - meanNoon) / 1440).rounded()
        let latitude = radians(latitude)
        // At the date line, the crossing need not be on the UTC date of either local midnight or local noon.
        for offset in [0.0, -1440, 1440] {
            guard let minute = crossing(rising: rising, from: nearestNoon + offset, latitude: latitude) else {
                continue
            }
            let date = Date(timeIntervalSince1970: minute * 60)
            if Day(date, in: zone) == day { return Date(timeIntervalSince1970: minute.rounded() * 60) }
        }
        return nil
    }

    private static func crossing(rising: Bool, from noon: Double, latitude: Double) -> Double? {
        var minute = noon
        for _ in 0..<3 {
            // USNO's Approximate Solar Coordinates, https://aa.usno.navy.mil/faq/sun_approx
            let days = minute / 1440 - 10_957.5  // J2000.0 is 2000-01-01 at 12:00 UTC.
            let anomaly = radians(357.529 + 0.98560028 * days)
            let meanLongitude = 280.459 + 0.98564736 * days
            let longitude = radians(meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly))
            let obliquity = radians(23.439 - 0.00000036 * days)
            let rightAscension = atan2(cos(obliquity) * sin(longitude), cos(longitude)) * 180 / .pi
            let equation = 4 * (meanLongitude - rightAscension).remainder(dividingBy: 360)
            let declination = asin(sin(obliquity) * sin(longitude))
            // 50 arcminutes below the horizon accounts for average refraction and the Sun's radius.
            let hourCosine =
                (sin(radians(-50.0 / 60)) - sin(latitude) * sin(declination))
                / (cos(latitude) * cos(declination))
            guard (-1...1).contains(hourCosine) else { return nil }
            let hoursFromNoon = acos(hourCosine) * 12 / .pi
            minute = noon - equation + (rising ? -60 : 60) * hoursFromNoon
        }
        return minute
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
}
