import Foundation

/// How often to ask for the calendar: more often the closer a session is, because that is when a start moves and when
/// it matters.
///
/// iOS gives a widget that is looked at often 40 to 70 reloads a day. This needs about 30 on a day of a race weekend.
struct CheckSchedule {
    /// While no session is near.
    static let usualWait: TimeInterval = 24 * 3600
    /// The longest wait after a failure. Near a session it must not hold up the next try for hours.
    private static let longestFailureWait: TimeInterval = 6 * 3600
    private static let day: TimeInterval = 24 * 3600

    /// When a session starts, as far as it is known.
    struct Start {
        let earliest: Date
        let latest: Date
    }

    /// How often to ask from so long before a start until so long after it.
    private struct Step {
        let before: TimeInterval
        let after: TimeInterval
        let wait: TimeInterval
    }

    private static let steps = [
        Step(before: 7 * day, after: 0, wait: 6 * 3600),
        // Also after it: a race that could not be run is put off to the next morning.
        Step(before: day, after: day, wait: 3600),
    ]
    /// A late start is often published only when the session should have begun.
    private static let lastStep = Step(before: 3 * 3600, after: 3600, wait: 1800)

    /// Of every session of the seasons that are known.
    let starts: [Start]

    /// When to ask again after an answer at this moment.
    func next(after last: Date) -> Date {
        let checks = starts.flatMap { start in
            // Without a time the last hours before the start are not known.
            (Self.steps + (start.earliest == start.latest ? [Self.lastStep] : [])).compactMap { step in
                let check = max(last + step.wait, start.earliest - step.before)
                return check <= start.latest + step.after ? check : nil
            }
        }
        return min(checks.min() ?? .distantFuture, last + Self.usualWait)
    }

    func wait(at now: Date) -> TimeInterval { next(after: now).timeIntervalSince(now) }

    func failureWait(at now: Date) -> TimeInterval { min(wait(at: now), Self.longestFailureWait) }

    /// Whether a session starts within a day, or should have started in the last one.
    func isNear(at now: Date) -> Bool {
        starts.contains { $0.earliest - Self.day <= now && now <= $0.latest + Self.day }
    }
}

extension Race {
    /// When each session starts: at a moment, or at some time of its day at the venue. Both times count if one is the
    /// person's own: the source can still correct the other.
    var starts: [CheckSchedule.Start] { sessions.flatMap(starts(of:)) }

    func starts(of session: Session) -> [CheckSchedule.Start] {
        ([session.time] + [session.own?.official.map(SessionTime.at)].compactMap(\.self)).map { time in
            switch time {
            case .at(let start): .init(earliest: start, latest: start)
            case .toBeConfirmed(let day):
                .init(earliest: day.start(in: timeZone ?? .gmt), latest: day.end(in: timeZone ?? Self.lastTimeZone))
            }
        }
    }
}

extension SeasonStore {
    /// Also by the races that are cancelled: the source can be wrong, or change its mind.
    func checkSchedule(around now: Date) -> CheckSchedule {
        CheckSchedule(starts: seasons(around: now).seasons.flatMap(\.races).flatMap(\.starts))
    }
}
