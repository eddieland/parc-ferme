import Foundation

/// Something to show from one moment until the next change: an entry in a widget's timeline.
public protocol Outlook: Equatable, Sendable {
    var now: Date { get }
    /// When to ask again, or nil if nothing more is known.
    var nextChange: Date? { get }
}

extension SessionOutlook: Outlook {}

/// What the season calendar shows at one moment: the next session, and the coming races.
public struct SeasonOutlook: Outlook {
    public let next: SessionOutlook
    /// The races of the season that are not over, in order. A cancelled one stays until its last session would start.
    public let races: [Race]

    public var now: Date { next.now }

    /// The race to show first: the one of the next session. It is never a cancelled one.
    public var race: Race? { next.session?.race }

    public var nextChange: Date? {
        // The end of any other race is also a change of the next session.
        let ends = races.filter { $0.status == .cancelled }.compactMap { $0.end(after: now) }
        return (ends + [next.nextChange].compactMap(\.self)).min()
    }
}

extension SeasonStore {
    /// What to show at this moment. It never uses the network.
    public func seasonOutlook(at now: Date, in timeZone: TimeZone = .current) -> SeasonOutlook {
        seasons(around: now).seasonOutlook(at: now, in: timeZone)
    }

    /// What to show from now on, one for each change: the timeline of the calendar widget.
    public func seasonOutlooks(
        from now: Date, in timeZone: TimeZone = .current, limit: Int = 20
    ) -> [SeasonOutlook] {
        let seasons = seasons(around: now)
        return .timeline(from: now, limit: limit) { seasons.seasonOutlook(at: $0, in: timeZone) }
    }
}

extension Array where Element: Outlook {
    /// One outlook for each change from now on.
    static func timeline(from now: Date, limit: Int, outlook: (Date) -> Element) -> Self {
        var outlooks = [outlook(now)]
        while outlooks.count < limit, let change = outlooks.last?.nextChange { outlooks.append(outlook(change)) }
        return outlooks
    }
}

extension KnownSeasons {
    func seasonOutlook(at now: Date, in timeZone: TimeZone) -> SeasonOutlook {
        SeasonOutlook(
            next: outlook(at: now, in: timeZone),
            races: season(at: now)?.races.filter { !$0.isOver(at: now) } ?? [])
    }
}

extension Race {
    /// When its last session starts, or its day ends if it has no time, or nil if that has passed.
    func end(after now: Date) -> Date? {
        var end: Date?
        while let next = nextSession(after: end ?? now) { end = next.until }
        return end
    }
}

/// One session of a weekend, and where it stands.
public struct ScheduledSession: Equatable, Identifiable, Sendable {
    public enum State: Sendable { case over, underWay, next, later }

    public let session: Session
    public let state: State
    /// The start it had before, while that is news.
    var movedFrom: Date?

    public var id: SessionKind { session.kind }
}

extension SessionOutlook {
    /// The same sessions under the days where the viewer is, each day once and in order.
    ///
    /// A session that is TBC has only the venue's day, so it can stand under a later day than the session after it.
    public func days(of race: Race, in timeZone: TimeZone = .current) -> [[ScheduledSession]] {
        Dictionary(grouping: schedule(of: race)) { $0.session.time.day(in: timeZone) }
            .sorted { $0.key < $1.key }
            .map(\.value)
    }

    /// The start that this session had before, while that is news.
    func movedFrom(_ session: Session) -> Date? {
        session.earlier.flatMap { now < min($0.until, session.time.start ?? $0.until) ? $0.start : nil }
    }

    /// Every session of this race, in order.
    ///
    /// Only the race of the next session has one that is next. In a race that is cancelled or not confirmed, nothing
    /// is said to have run.
    public func schedule(of race: Race) -> [ScheduledSession] {
        guard race.status == .scheduled else {
            return race.sessions.map { session in
                let movedFrom = race.status == .cancelled ? nil : movedFrom(session)
                return ScheduledSession(session: session, state: .later, movedFrom: movedFrom)
            }
        }
        let underWay = race.sessionUnderWay(at: now)?.session
        let next = race.nextSession(after: now)?.session
        let left = race.sessions.firstIndex { $0 == underWay || $0 == next } ?? race.sessions.endIndex
        return race.sessions.enumerated().map { index, session in
            let state: ScheduledSession.State =
                if session == underWay {
                    .underWay
                } else if index < left {
                    .over
                } else if session == next, race.id == self.session?.race.id {
                    .next
                } else {
                    .later
                }
            let isToCome = state == .next || state == .later
            return ScheduledSession(session: session, state: state, movedFrom: isToCome ? movedFrom(session) : nil)
        }
    }
}

extension Season {
    /// What the app shows at this moment, by the widgets' rules.
    public func outlook(at now: Date, in timeZone: TimeZone = .current) -> SessionOutlook {
        SeasonPoster.outlook(of: self, at: now, in: timeZone)
    }

    /// Now and each later moment at which the app shows something else, as for the poster above the season.
    public func changes(from now: Date, in timeZone: TimeZone = .current) -> some Sequence<Date> {
        SeasonPoster.changes(in: self, from: now, in: timeZone)
    }
}
