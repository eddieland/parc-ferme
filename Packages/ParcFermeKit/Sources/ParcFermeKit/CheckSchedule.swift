import Foundation

/// How often to ask for the calendar: more often the closer a session is, because that is when a start moves and when
/// it matters.
///
/// iOS gives a widget that is looked at often 40 to 70 reloads a day. This needs about 30 on a day of a race weekend.
struct CheckSchedule {
    /// While no session is near.
    static let usualWait: TimeInterval = 24 * 3600
    /// From how long before a session on, and how often then.
    private static let steps: [(window: TimeInterval, wait: TimeInterval)] = [
        (7 * 24 * 3600, 6 * 3600), (24 * 3600, 3600), (3 * 3600, 1800),
    ]
    /// How long after its start a session still counts: a late start is often published only then.
    private static let lateness: TimeInterval = 3600
    /// The longest and the shortest wait after a failure.
    private static let failureWaits: ClosedRange<TimeInterval> = 15 * 60...6 * 3600

    /// Of every session that can still be run. One without a time counts from the beginning of its day.
    let starts: [Date]

    /// When to ask again after an answer at this moment.
    func next(after last: Date) -> Date {
        let checks = starts.flatMap { start in
            Self.steps.compactMap { step in
                let check = max(last + step.wait, start - step.window)
                return check < start + Self.lateness ? check : nil
            }
        }
        return min(checks.min() ?? .distantFuture, last + Self.usualWait)
    }

    func wait(at now: Date) -> TimeInterval { next(after: now).timeIntervalSince(now) }

    /// How long to wait after a failure. Near a session it must not hold up the next try for hours.
    func failureWait(at now: Date) -> TimeInterval {
        min(max(wait(at: now), Self.failureWaits.lowerBound), Self.failureWaits.upperBound)
    }

    /// Whether a session starts within a day.
    func isNear(at now: Date) -> Bool { wait(at: now) <= 3600 }
}

extension SeasonStore {
    /// Also by the races that are cancelled: the source can be wrong, or change its mind.
    func checkSchedule(around now: Date) -> CheckSchedule {
        CheckSchedule(
            starts: seasons(around: now).seasons.flatMap(\.races).flatMap(\.sessions).map { session in
                session.time.start ?? session.time.day(in: .gmt).start(in: .gmt)
            })
    }
}
