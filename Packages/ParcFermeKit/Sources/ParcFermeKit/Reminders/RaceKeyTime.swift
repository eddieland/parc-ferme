import Foundation

/// A moment in a 24-hour race that somebody can ask to hear about.
public enum RaceKeyTime: String, CaseIterable, Codable, Hashable, Sendable {
    case start, beforeSunset, beforeSunrise, last15Minutes

    public var title: LocalizedStringResource {
        switch self {
        case .start: "Race start"
        case .beforeSunset: "15 minutes before sunset"
        case .beforeSunrise: "30 minutes before sunrise"
        case .last15Minutes: "Last 15 minutes"
        }
    }
}

extension BigRace {
    /// The first such moment during the race, calculated on the track's calendar.
    public func keyTimeDate(for keyTime: RaceKeyTime) -> Date? {
        guard length == .hours(24), let coordinates, let start = start.start else { return nil }
        let end = start.addingTimeInterval(24 * 3600)
        switch keyTime {
        case .start: return start
        case .last15Minutes: return end.addingTimeInterval(-15 * 60)
        case .beforeSunset, .beforeSunrise:
            let rising = keyTime == .beforeSunrise
            let lead = rising ? 30.0 : 15.0
            let first = Day(start, in: timeZone)
            let last = Day(end, in: timeZone)
            for offset in 0...last.days(since: first) {
                let day = first.adding(days: offset)
                guard
                    let sun =
                        SunTimes.crossing(
                            rising: rising, on: day, in: timeZone, latitude: coordinates.latitude,
                            longitude: coordinates.longitude)
                else { continue }
                let reminder = sun.addingTimeInterval(-60 * lead)
                if reminder >= start, sun < end { return reminder }
            }
            return nil
        }
    }
}
