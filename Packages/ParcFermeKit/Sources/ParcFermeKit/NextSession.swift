import Foundation

/// The answer to "what is the next session, and when?"
public struct NextSession: Equatable, Sendable {
    /// Its `status` can be `notConfirmed`, but never `cancelled`.
    public let race: Race
    public let session: Session

    /// Nil when the time is to be confirmed: show `session.time.day(in:)` then.
    public var start: Date? { session.time.start }

    /// When this answer stops being right: ask again then. It is `start`, or for a session without a time the end of
    /// its day at the venue, or the start of a later session of the weekend if that comes first. For a session under
    /// way it is the usual end.
    public let until: Date
}

extension Season {
    /// The first session that starts after `now`, or nil when none is left this season.
    ///
    /// A session stops being the next one at the moment it starts. One without a time stays next until its day ends at
    /// the venue, or until a later session of the same weekend starts.
    public func nextSession(after now: Date) -> NextSession? {
        for race in races where race.status != .cancelled {
            if let next = race.nextSession(after: now) { return next }
        }
        return nil
    }

    /// Whether no session is left or under way.
    public func isOver(at now: Date) -> Bool { nextSession(after: now) == nil && sessionUnderWay(at: now) == nil }
}

extension Race {
    /// Where a day ends last.
    private static let lastTimeZone: TimeZone = {
        guard let zone = TimeZone(secondsFromGMT: -12 * 3600) else { preconditionFailure("UTC-12 is a time zone") }
        return zone
    }()

    /// Whether the race itself has probably ended, or its day has passed if the time is not known.
    public func isOver(at now: Date) -> Bool { nextSession(after: now) == nil && sessionUnderWay(at: now) == nil }

    func nextSession(after now: Date) -> NextSession? {
        let lastStarted = sessions.lastIndex { $0.time.start.map { $0 <= now } ?? false }
        let left = sessions[(lastStarted.map { $0 + 1 } ?? 0)...]
        for session in left {
            // With no time zone, wait until the day has ended everywhere.
            let end =
                switch session.time {
                case .at(let start): start
                case .toBeConfirmed(let day): day.end(in: timeZone ?? Self.lastTimeZone)
                }
            if end > now {
                return NextSession(
                    race: self, session: session, until: min(end, left.compactMap(\.time.start).min() ?? end))
            }
        }
        return nil
    }
}
