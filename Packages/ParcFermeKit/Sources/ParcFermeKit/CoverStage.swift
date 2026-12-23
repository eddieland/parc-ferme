import Foundation

/// How far the sheet has come off the car: further as race day gets closer.
///
/// When a race starts, the next session belongs to the next race, so the sheet goes back on. That is intended.
public enum CoverStage: String, CaseIterable, Sendable {
    /// More than 21 days to go, or no race to wait for.
    case covered
    /// From 21 days before race day.
    case nose
    /// From 7 days before race day.
    case halo
    /// From the first day of the race weekend.
    case nearlyOff
    /// Race day.
    case uncovered

    /// The stage on the date that it is in this time zone.
    public init(for next: NextSession?, at now: Date, in timeZone: TimeZone = .current) {
        let today = Day(now, in: timeZone)
        self = Self.firstDays(for: next, in: timeZone).last { $0.day <= today }?.stage ?? .covered
    }

    /// The next midnight at which the stage changes, for a widget's timeline, or nil if this race brings no more.
    ///
    /// It looks only at the race, so `next` may have started by then: ask for the next session again at that date.
    public static func nextChange(
        for next: NextSession?, after now: Date, in timeZone: TimeZone = .current
    ) -> Date? {
        let stage = CoverStage(for: next, at: now, in: timeZone)
        return firstDays(for: next, in: timeZone).map { $0.day.start(in: timeZone) }
            .filter { $0 > now && CoverStage(for: next, at: $0, in: timeZone) != stage }
            .min()
    }

    /// The day each stage starts. Where two have started, the later one in the list counts.
    private static func firstDays(for next: NextSession?, in timeZone: TimeZone) -> [(stage: CoverStage, day: Day)] {
        guard let race = next?.race, let raceDay = race.raceTime?.day(in: timeZone),
            let weekend = race.days(in: timeZone)
        else { return [] }
        return [
            (.nose, raceDay.adding(days: -21)), (.halo, raceDay.adding(days: -7)),
            (.nearlyOff, weekend.lowerBound), (.uncovered, raceDay),
        ]
    }
}

extension Day {
    fileprivate func adding(days: Int) -> Day {
        // Every day in GMT has 24 hours.
        Day(noon(in: .gmt) + Double(days) * 86400, in: .gmt)
    }
}
