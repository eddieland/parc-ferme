import Foundation

/// A big race at one moment, for a viewer in one time zone.
public struct BigRaceOutlook: Outlook {
    /// How far it is, while it is under way.
    public enum Progress: Equatable, Sendable {
        /// Such as hour 9 of 24.
        case hour(Int, of: Int)
        /// Such as day 2 of 4.
        case day(Int, of: Int)
        /// A race over a distance: nobody knows when it ends.
        case unknown
    }

    public let race: BigRace
    public let now: Date
    public let timeZone: TimeZone

    public init(race: BigRace, now: Date, timeZone: TimeZone) {
        self.race = race
        self.now = now
        self.timeZone = timeZone
    }

    public var isOver: Bool { race.isOver(at: now) }

    /// Nil before it starts, and on the day of a race whose start time is not known.
    public var progress: Progress? {
        let span = race.span
        guard race.hasKnownStart, span.start <= now, now < span.end else { return nil }
        return switch race.length {
        case .hours(let hours): .hour(Int(now.timeIntervalSince(span.start) / 3600) + 1, of: hours)
        case .about: .unknown
        case .until(let last):
            .day(Day(now, in: race.timeZone).days(since: race.day) + 1, of: last.days(since: race.day) + 1)
        }
    }

    /// Nil when it is under way, or so close that without a time even the day could be wrong for the viewer.
    public var countdown: SessionOutlook.Countdown? {
        guard progress == nil else { return nil }
        let day = race.start.day(in: timeZone)
        return switch (race.start.start, day.days(since: Day(now, in: timeZone))) {
        case (_, 2...): .days(to: day)
        case (let start?, 1): .hoursAndMinutes(to: start)
        case (let start?, _): .clock(to: start)
        case (nil, _): nil
        }
    }

    /// The next hour or day of a race under way, its start or end, or a midnight at which the way of counting changes.
    public var nextChange: Date? {
        let span = race.span
        let day = race.start.day(in: timeZone)
        var changes = [span.end, day.adding(days: -1).start(in: timeZone)]
        if race.hasKnownStart { changes.append(span.start) }
        if race.start.start != nil { changes.append(day.start(in: timeZone)) }
        switch progress {
        case .hour(let hour, _): changes.append(span.start + Double(hour) * 3600)
        case .day: changes.append(Day(now, in: race.timeZone).end(in: race.timeZone))
        case .unknown, nil: break
        }
        return changes.filter { $0 > now }.min()
    }
}

/// What the app, the widgets and the watch count down to at one moment: the next session, or in a week without a Grand
/// Prix a big race that comes before it.
public struct UpNext: Outlook {
    /// The Grand Prix, or that the season is over. Beside a big race it takes a small second line.
    public let session: SessionOutlook
    /// Nil when the Grand Prix comes first.
    public let bigRace: BigRaceOutlook?
    /// When the Grand Prix takes over from the big race, or the other way round, or one big race follows another.
    let handover: Date?

    public var now: Date { session.now }

    public var nextChange: Date? {
        // The second line says how many days are left to the Grand Prix, and is plain text.
        let midnight = bigRace.map { Day(now, in: $0.timeZone).end(in: $0.timeZone) }
        return [session.nextChange, bigRace?.nextChange, handover, midnight].compactMap(\.self).min()
    }
}

extension SeasonStore {
    /// What to show at this moment. It never uses the network. Without big races, it is only the next session.
    public func upNext(at now: Date, bigRaces: [BigRace] = BigRaceStore.shared.races, in timeZone: TimeZone = .current)
        -> UpNext
    {
        seasons(around: now).upNext(at: now, bigRaces: bigRaces, in: timeZone)
    }

    /// What to show from now on, one for each change: a widget's timeline.
    ///
    /// The default covers a race weekend from the week before it, and a race of 24 hours from the day before.
    public func upNexts(
        from now: Date, bigRaces: [BigRace] = BigRaceStore.shared.races, in timeZone: TimeZone = .current,
        limit: Int = 30
    ) -> [UpNext] {
        let seasons = seasons(around: now)
        return .timeline(from: now, limit: limit) { seasons.upNext(at: $0, bigRaces: bigRaces, in: timeZone) }
    }

    /// The same with one more at each midnight, for text that says how many days are left and cannot count by itself.
    public func dailyUpNexts(
        from now: Date, bigRaces: [BigRace] = BigRaceStore.shared.races, in timeZone: TimeZone = .current,
        limit: Int = 30
    ) -> [UpNext] {
        let seasons = seasons(around: now)
        var upNexts = [seasons.upNext(at: now, bigRaces: bigRaces, in: timeZone)]
        while upNexts.count < limit, let last = upNexts.last, let change = last.nextChange {
            let midnight = Day(last.now, in: timeZone).end(in: timeZone)
            upNexts.append(seasons.upNext(at: min(change, midnight), bigRaces: bigRaces, in: timeZone))
        }
        return upNexts
    }
}

extension KnownSeasons {
    func upNext(at now: Date, bigRaces: [BigRace], in timeZone: TimeZone) -> UpNext {
        let weeks = grandPrixWeeks(in: timeZone)
        let bigRaces = bigRaces.filter { !$0.isCancelled }

        // The one that leads at a moment. In the week of a Grand Prix there is none, also when a race is still running
        // as that week begins. One that only starts in such a week never leads: the countdown to it would stop short.
        func leader(at moment: Date) -> BigRace? {
            guard !weeks.contains(where: { $0.start <= moment && moment < $0.end }) else { return nil }
            let next = weeks.map(\.start).filter { $0 > moment }.min() ?? .distantFuture
            let left = bigRaces.filter { moment < $0.span.end && $0.span.start < next }
                .sorted { $0.span.start < $1.span.start }
            return left.first { $0.hasKnownStart && $0.span.start <= moment } ?? left.first
        }

        let race = leader(at: now)
        let handover = (weeks.flatMap { [$0.start, $0.end] } + bigRaces.flatMap { [$0.span.start, $0.span.end] })
            .filter { $0 > now }
            .sorted()
            .first { leader(at: $0) != race }
        return UpNext(
            session: outlook(at: now, in: timeZone),
            bigRace: race.map { BigRaceOutlook(race: $0, now: now, timeZone: timeZone) },
            handover: handover)
    }

    /// The weeks of the Grands Prix that are not cancelled: from Monday until the end of the last day, for the viewer.
    private func grandPrixWeeks(in timeZone: TimeZone) -> [DateInterval] {
        seasons.flatMap(\.races).filter { $0.status != .cancelled }.compactMap { race in
            guard let days = race.days(in: timeZone), let venueDays = race.days(in: race.timeZone ?? .gmt) else {
                return nil
            }
            // A race can go on after midnight, and without a time its day can end later at the venue.
            let ends = race.sessions.map { session in
                session.time.start.map { $0 + session.kind.usualLength }
                    ?? session.time.day(in: timeZone).end(in: race.timeZone ?? Race.lastTimeZone)
            }
            let end = days.upperBound.end(in: timeZone)
            // Of the venue's week, if its Sunday is already Monday for the viewer.
            let monday = min(days.lowerBound, venueDays.lowerBound).monday
            return DateInterval(start: monday.start(in: timeZone), end: ends.reduce(end, max))
        }
    }
}

extension Season {
    /// The Grand Prix of the same week, from Monday to Sunday. Nil in a free one.
    ///
    /// Each day is that of its own venue, so it is the same Grand Prix for everybody: a race on a Sunday afternoon in
    /// Texas starts on Monday in New Zealand.
    public func grandPrix(inTheWeekOf bigRace: BigRace) -> Race? {
        races.first { $0.status != .cancelled && $0.day?.monday == bigRace.day.monday }
    }

    /// The one of these races that is run in the week of a Grand Prix, from that Monday until it is over. The Grand
    /// Prix leads then, so nothing counts down to the race.
    public func sharedRace(at now: Date, of bigRaces: [BigRace], in timeZone: TimeZone) -> BigRaceOutlook? {
        let race = bigRaces.first { race in
            !race.isCancelled && !race.isOver(at: now) && race.day.monday.start(in: timeZone) <= now
                && grandPrix(inTheWeekOf: race) != nil
        }
        return race.map { BigRaceOutlook(race: $0, now: now, timeZone: timeZone) }
    }
}
