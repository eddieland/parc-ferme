import Foundation

/// A session that gives points: the standings change after it, and at no other time.
struct ScoringSession: Equatable {
    let year: Int
    /// The race's place in the season, as the API counts: without cancelled races.
    let round: Int
    /// Its usual end. For one without a time, the end of its day.
    let end: Date
    /// Whether the weekend's Sprint came before it.
    let isAfterSprint: Bool

    /// When to ask for the first time. The API's results are entered by people, some time after the session.
    var resultsDue: Date { end + 3600 }
    /// When to look again, for a result that was corrected. After a Sprint weekend's race also sooner: if the first
    /// answer of the weekend comes after the race, it can still be the Sprint's result alone.
    var laterLooks: [Date] { (isAfterSprint ? [end + 43200] : []) + [end + 2 * 86400] }
    /// When to ask for the last time for a result that does not come. The next session brings it, if there is one.
    var deadline: Date { end + 4 * 86400 }
}

extension StandingsRecord {
    /// Whether this has the points of that session.
    ///
    /// The round alone does not say so on a Sprint weekend, and the time alone not after a first request that came too
    /// early.
    func includes(_ session: ScoringSession) -> Bool {
        let standings = standings
        guard standings.year == session.year else { return standings.year > session.year }
        if standings.round != session.round { return standings.round > session.round }
        return changedAt >= session.end
    }
}

/// When to ask for the standings, worked out from the calendar.
struct StandingsSchedule: Equatable {
    /// The last session whose result can be there.
    let last: ScoringSession?
    /// The first one after that.
    let next: ScoringSession?
    /// The season to ask for: the one of the last result, or before the first calendar here the season before it.
    let year: Int

    /// `record` is what is known about `year`.
    func isDue(_ record: StandingsRecord?, at now: Date) -> Bool {
        guard let record else { return true }
        guard let last else { return false }
        if record.includes(last) { return last.laterLooks.contains { record.fetchedAt < $0 && now >= $0 } }
        return record.fetchedAt < last.deadline
    }

    /// When it is due next without a new calendar, or nil if that is not known.
    func nextDue(_ record: StandingsRecord?, after now: Date) -> Date? {
        if isDue(record, at: now) { return now }
        var dates = [next?.resultsDue]
        if let last, let record { dates += last.laterLooks.filter { record.fetchedAt < $0 } }
        return dates.compactMap(\.self).filter { $0 > now }.min()
    }
}

extension KnownSeasons {
    func standingsSchedule(at now: Date) -> StandingsSchedule {
        let sessions = seasons.flatMap(\.scoringSessions)
        let last = sessions.last { $0.resultsDue <= now }
        return StandingsSchedule(
            last: last, next: sessions.first { $0.resultsDue > now },
            year: last?.year ?? (seasons.first?.year ?? Day(now, in: .gmt).year) - 1)
    }

    /// Whether these are a season's last standings. A season with no calendar here is over: this app has asked for
    /// every calendar since 2027.
    func isFinal(_ record: StandingsRecord, at now: Date) -> Bool {
        guard let season = season(year: record.standings.year) else { return true }
        guard let last = season.scoringSessions.last, season.isOver(at: now) else { return false }
        return record.includes(last) || record.fetchedAt >= last.deadline
    }
}

extension Season {
    var scoringSessions: [ScoringSession] {
        races.filter { $0.status == .scheduled }.enumerated().flatMap { index, race in
            race.sessions.compactMap { session in
                guard session.kind == .race || session.kind == .sprint else { return nil }
                return ScoringSession(
                    year: year, round: index + 1, end: race.usualEnd(of: session),
                    isAfterSprint: session.kind == .race && race.isSprintWeekend)
            }
        }
    }
}

extension Race {
    fileprivate func usualEnd(of session: Session) -> Date {
        switch session.time {
        case .at(let start): start + session.kind.usualLength
        case .toBeConfirmed(let day): day.end(in: timeZone ?? Self.lastTimeZone)
        }
    }
}

extension SeasonStore {
    func standingsAreDue(at now: Date) -> Bool {
        let schedule = seasons(around: now).standingsSchedule(at: now)
        return schedule.isDue(standings(year: schedule.year), at: now)
    }

    /// The newest standings on this device: the last season's until this one has a result.
    func latestStandings(at now: Date) -> StandingsRecord? { knownStandings(at: now).first }

    /// Of the last few seasons, the newest first.
    func knownStandings(at now: Date) -> [StandingsRecord] {
        let year = Day(now, in: .gmt).year
        return (year - 3...year).reversed().compactMap(standings(year:))
    }

    /// When a widget should next make a timeline. The API is asked only after a race or a Sprint. The week is for a
    /// calendar that has changed.
    public func nextStandingsFetch(after now: Date) -> Date {
        let schedule = seasons(around: now).standingsSchedule(at: now)
        let week = now + 7 * 86400
        guard let due = schedule.nextDue(standings(year: schedule.year), after: now) else { return week }
        let allowed = [lastAttempt(for: .standings), lastRefusal].compactMap { $0.map { $0.date + $0.wait } }
        let soonest = due > now ? due : ([now + SeasonUpdater.resultsWait] + allowed).max() ?? due
        return min(soonest, week)
    }
}
