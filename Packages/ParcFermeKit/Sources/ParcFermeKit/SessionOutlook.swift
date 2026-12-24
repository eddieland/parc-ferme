import Foundation

/// What the next-session widgets show at one moment, for a viewer in one time zone.
///
/// It is right until `nextChange`. Until then only the countdown moves, and the system moves that by itself.
public struct SessionOutlook: Equatable, Sendable {
    /// The next-session widget's, on the iPhone and on the watch. Never change it: widgets already in place are matched
    /// by it.
    public static let widgetKind = "NextSession"

    public enum Content: Equatable, Sendable {
        case next(NextSession)
        /// Between a session's start and its usual end. The data does not say when a session really ends.
        case underWay(NextSession)
        /// No session is left, and the calendar of this year is not known yet.
        case seasonOver(waitingFor: Int)
    }

    /// How to count down. Each case gets text that the system updates.
    public enum Countdown: Equatable, Sendable {
        /// Whole days on the calendar: "1 day" is tomorrow, also when that is 30 hours away.
        case days(to: Day)
        /// The day before.
        case hoursAndMinutes(to: Date)
        /// The day itself, with seconds.
        case clock(to: Date)
    }

    public let now: Date
    public let timeZone: TimeZone
    public let content: Content

    /// The session to show, whether it is still to come or under way.
    public var session: NextSession? {
        switch content {
        case .next(let next), .underWay(let next): next
        case .seasonOver: nil
        }
    }

    /// Nil when there is nothing certain to count down to.
    public var countdown: Countdown? {
        guard case .next(let next) = content, next.race.status == .scheduled else { return nil }
        switch (next.start, daysLeft(to: next)) {
        case (_, 2...): return .days(to: next.session.time.day(in: timeZone))
        case (let start?, 1): return .hoursAndMinutes(to: start)
        case (let start?, _): return .clock(to: start)
        // The date is the venue's, so this close to it even the day could be wrong for the viewer.
        case (nil, _): return nil
        }
    }

    /// A day with a word of its own, for the viewer.
    enum NearDay { case today, tomorrow }

    /// Nil on other days, and without a time.
    var nearDay: NearDay? {
        guard case .next(let next) = content, next.start != nil else { return nil }
        return switch daysLeft(to: next) {
        case 0: .today
        case 1: .tomorrow
        default: nil
        }
    }

    /// The race stays uncovered until it is over.
    public var stage: CoverStage {
        if let session, session.race.status == .notConfirmed { return .covered }
        return CoverStage(for: session, at: now, in: timeZone)
    }

    /// When to ask again, or nil if nothing more is known: a session's start or usual end, or a midnight at which
    /// a word, the way of counting or the car's sheet changes.
    public var nextChange: Date? {
        guard let session else { return nil }
        let day = session.session.time.day(in: timeZone)
        let isConfirmed = session.race.status == .scheduled
        var changes = [session.until]
        if isConfirmed, let stage = CoverStage.nextChange(for: session, after: now, in: timeZone) {
            changes.append(stage)
        }
        // The day before: "Tomorrow", and another way of counting, or none without a time.
        if isConfirmed || session.start != nil { changes.append(day.adding(days: -1).start(in: timeZone)) }
        // The day itself: "Today", and seconds.
        if session.start != nil { changes.append(day.start(in: timeZone)) }
        return changes.filter { $0 > now }.min()
    }

    private func daysLeft(to next: NextSession) -> Int {
        next.session.time.day(in: timeZone).days(since: Day(now, in: timeZone))
    }
}

extension SeasonStore {
    /// What to show at this moment. It never uses the network.
    public func outlook(at now: Date, in timeZone: TimeZone = .current) -> SessionOutlook {
        seasons(around: now).outlook(at: now, in: timeZone)
    }

    /// What to show from now on, one for each change: a widget's timeline.
    ///
    /// The default covers a race weekend from the week before it.
    public func outlooks(from now: Date, in timeZone: TimeZone = .current, limit: Int = 20) -> [SessionOutlook] {
        let seasons = seasons(around: now)
        return .timeline(from: now, limit: limit) { seasons.outlook(at: $0, in: timeZone) }
    }

    /// The same with one more at each midnight, for text that says how many days are left and cannot count by itself.
    public func dailyOutlooks(from now: Date, in timeZone: TimeZone = .current, limit: Int = 20) -> [SessionOutlook] {
        let seasons = seasons(around: now)
        var outlooks = [seasons.outlook(at: now, in: timeZone)]
        while outlooks.count < limit, let last = outlooks.last, let change = last.nextChange {
            let midnight = Day(last.now, in: timeZone).adding(days: 1).start(in: timeZone)
            outlooks.append(seasons.outlook(at: min(change, midnight), in: timeZone))
        }
        return outlooks
    }
}

extension SeasonStore {
    /// When the next-session widget matters: from an hour before each coming session until its usual end, the soonest
    /// first. For the watch's Smart Stack.
    ///
    /// Only sessions with a published time in a race that is certain. The default covers about four weekends.
    public func sessionWindows(from now: Date, limit: Int = 20) -> [DateInterval] {
        Array(seasons(around: now).sessionWindows.filter { $0.end > now }.prefix(limit))
    }
}

extension KnownSeasons {
    var sessionWindows: [DateInterval] {
        seasons.flatMap(\.races).flatMap { race in
            race.sessions.compactMap { session in
                guard let start = session.time.start, let end = race.sessionUnderWay(at: start)?.until else {
                    return nil
                }
                return DateInterval(start: start - 3600, end: end)
            }
        }
        .sorted()
    }

    func outlook(at now: Date, in timeZone: TimeZone) -> SessionOutlook {
        let year = Day(now, in: .gmt).year
        let content: SessionOutlook.Content =
            if let session = season(year: year)?.sessionUnderWay(at: now) {
                .underWay(session)
            } else if let next = nextSession(after: now) {
                .next(next)
            } else {
                .seasonOver(waitingFor: season(at: now).map { max(year, $0.year + 1) } ?? year)
            }
        return SessionOutlook(now: now, timeZone: timeZone, content: content)
    }
}

extension Season {
    /// The session that has started and has probably not ended, by its published start time.
    func sessionUnderWay(at now: Date) -> NextSession? {
        races.lazy.compactMap { $0.sessionUnderWay(at: now) }.first
    }
}

extension Race {
    func sessionUnderWay(at now: Date) -> NextSession? {
        guard status == .scheduled else { return nil }
        for session in sessions {
            guard let start = session.time.start, start <= now else { continue }
            let following = sessions.compactMap(\.time.start).filter { $0 > start }.min()
            let end = min(start + session.kind.usualLength, following ?? .distantFuture)
            if now < end { return NextSession(race: self, session: session, until: end) }
        }
        return nil
    }
}

extension SessionKind {
    /// About how long it takes. No source publishes an end.
    var usualLength: TimeInterval {
        switch self {
        case .practice1, .practice2, .practice3, .qualifying: 60 * 60
        case .sprintQualifying, .sprint: 45 * 60
        case .race: 2 * 60 * 60
        }
    }
}
