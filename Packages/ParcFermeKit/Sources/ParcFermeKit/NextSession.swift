import Foundation

/// The answer to "what is the next session, and when?"
public struct NextSession: Equatable, Sendable {
    /// Its `status` can be `notConfirmed`, but never `cancelled`.
    public let race: Race
    public let session: Session

    /// Nil when the time is to be confirmed: show `session.time.day(in:)` then.
    public var start: Date? { session.time.start }
}

extension Season {
    /// The first session that starts after `now`, or nil when none is left this season.
    ///
    /// A session stops being the next one at the moment it starts. One without a time stays next until its day ends at
    /// the venue, or until a later session of the same weekend starts.
    public func nextSession(after now: Date) -> NextSession? {
        for race in races where race.status != .cancelled {
            if let session = race.nextSession(after: now) { return NextSession(race: race, session: session) }
        }
        return nil
    }
}

extension Race {
    /// Whether the race itself has started, or its day has passed if the time is not known.
    public func isOver(at now: Date) -> Bool { nextSession(after: now) == nil }

    func nextSession(after now: Date) -> Session? {
        let lastStarted = sessions.lastIndex { $0.time.start.map { $0 <= now } ?? false }
        return sessions[(lastStarted.map { $0 + 1 } ?? 0)...].first { session in
            switch session.time {
            case .at(let start): start > now
            // With no time zone, wait until the day has ended everywhere.
            case .toBeConfirmed(let day): day.end(in: timeZone ?? TimeZone(secondsFromGMT: -12 * 3600)!) > now
            }
        }
    }
}
