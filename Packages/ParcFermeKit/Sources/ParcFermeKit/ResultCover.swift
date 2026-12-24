import Foundation

// Somebody who has not watched a race yet must not learn its result from this app. Whatever shows standings gets them
// from `SeasonStore.standings(_:at:favourite:isPreview:)`, which never hands out a table that is still covered.

/// Which results may show on this device.
struct ShownResults: Codable, Equatable {
    /// The switch in the iPhone's settings. It never leaves the iPhone, so a watch covers what it has not heard of.
    var showsAlways = false
    var lifted = LiftedResults()
    /// Those of them that somebody has lifted on this very device.
    var liftedHere = LiftedResults()
}

/// A race or a Sprint whose cover was lifted, as it was run by then. A race that is put off, or is held after it was
/// cancelled, still has its result to come: then this does not count for it.
struct LiftedResult: Hashable, Codable, Sendable {
    let session: SessionReference
    /// Only a start up to this moment is lifted.
    let until: Date
}

/// The covers that were lifted, also as one device tells the other. There is no message that covers anything.
public struct LiftedResults: Codable, Equatable, Sendable {
    /// One for each session.
    private(set) var sessions: Set<LiftedResult> = []
    /// The highest round of each season that somebody has lifted, as the API counted it then. Such a table stays
    /// lifted if its round no longer fits the calendar.
    private(set) var rounds: [Int: Int] = [:]

    private static let key = "lifted"

    public var isEmpty: Bool { sessions.isEmpty && rounds.isEmpty }

    init(sessions: some Sequence<LiftedResult> = [], rounds: [Int: Int] = [:]) {
        add(sessions, rounds)
    }

    /// Nil if the message does not say, as from an older app.
    public init?(message: [String: Any]) {
        guard let data = message[Self.key] as? Data, let results = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = results
    }

    public var message: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.key: data]
    }

    mutating func add(_ other: Self) { add(other.sessions, other.rounds) }

    private mutating func add(_ more: some Sequence<LiftedResult>, _ moreRounds: [Int: Int]) {
        let all = Array(sessions) + Array(more)
        sessions = Set(
            Dictionary(all.map { ($0.session, $0.until) }, uniquingKeysWith: max)
                .map { LiftedResult(session: $0, until: $1) })
        rounds.merge(moreRounds, uniquingKeysWith: max)
    }

    /// Without what was lifted later than now: the clock was fast then, and some of it has not been run yet.
    func known(at now: Date) -> Self {
        Self(sessions: sessions.filter { $0.until < now + 3600 }, rounds: rounds)
    }
}

/// A race or a Sprint, as far as it matters for what a table can give away.
struct ResultSession: Equatable {
    let reference: SessionReference
    let race: Race
    /// The earliest moment at which it can have begun: by the official start or the person's own.
    let start: Date
    /// Its usual end, by the later one of those.
    let end: Date
    /// Nil if the API does not count the race now.
    let round: Int?
    /// Whether no other result of its round can be there before.
    let isFirstOfRound: Bool
}

extension Season {
    /// Also those of a race that is cancelled or not confirmed: the source can be wrong.
    var resultSessions: [ResultSession] {
        var round = 0
        return races.flatMap { race -> [ResultSession] in
            if race.status == .scheduled { round += 1 }
            let sessions = race.sessions.filter { $0.kind == .race || $0.kind == .sprint }
            return sessions.enumerated().compactMap { index, session -> ResultSession? in
                let starts = race.starts(of: session)
                guard let first = starts.map(\.earliest).min(), let last = starts.map(\.latest).max() else {
                    return nil
                }
                return ResultSession(
                    reference: reference(to: session.kind, of: race), race: race, start: first,
                    end: last + session.kind.usualLength, round: race.status == .scheduled ? round : nil,
                    isFirstOfRound: index == 0)
            }
        }
        .sorted { $0.start < $1.start }
    }
}

/// The tables on this device, and which of them may show.
struct KnownStandings {
    /// The oldest first. Without those that nothing is known about, if a later one can take their place: they could
    /// never be lifted.
    private(set) var records: [StandingsRecord]
    let results: ShownResults
    /// The races and Sprints of each season whose calendar is known.
    private let sessions: [Int: [ResultSession]]
    /// The years whose calendar was here and cannot be read.
    private let lostYears: Set<Int>
    /// Until which start each one is lifted.
    private let lifted: [SessionReference: Date]
    private let now: Date

    /// How long before its start a race can have been run after all, if the table already counts its round: it was
    /// moved forward, or this device's clock is wrong.
    private static let surprise: TimeInterval = 2 * 86400

    init(
        records: [StandingsRecord], results: ShownResults, seasons: KnownSeasons, lostYears: Set<Int>, at now: Date
    ) {
        self.records = records
        self.now = now
        self.results = results
        self.lostYears = lostYears
        sessions = Dictionary(uniqueKeysWithValues: seasons.seasons.map { ($0.year, $0.resultSessions) })
        // Under the names that the races have now. The circuit alone proves nothing: two races can be run at one.
        lifted = Dictionary(
            results.lifted.known(at: now).sessions.map { result in
                let session = result.session
                guard let season = seasons.season(year: session.year), let race = season.race(of: session),
                    race.event == Race.event(session.race)
                else { return (session, result.until) }
                return (season.reference(to: session.kind, of: race), result.until)
            }, uniquingKeysWith: max)
        let lastKnown = self.records.lastIndex { counted(in: $0) != nil } ?? 0
        self.records = self.records.enumerated().filter { $0 >= lastKnown || counted(in: $1) != nil }.map(\.element)
    }

    // swiftlint:disable discouraged_optional_collection - not to know is not the same as none: it covers the table

    /// Whose results this table can count: whatever had begun when the API first gave it. Nil if that is not known.
    ///
    /// The table's own round is not enough to clear a race: the API renumbers the rounds, and does not say whether a
    /// Sprint or its race came last. But if the time is wrong or still to come, because the clock was changed, only the
    /// round says something.
    func counted(in record: StandingsRecord) -> [ResultSession]? {
        guard let known = sessions[record.standings.year] else {
            // The season before the first one of this app is over. Any other calendar was lost.
            let isBeforeFirst = sessions.keys.min().map { record.standings.year < $0 } ?? false
            return isBeforeFirst && !lostYears.contains(record.standings.year) ? [] : nil
        }
        return known.filter { session in
            if record.hasWrongTime == true || record.changedAt > now {
                return session.round.map { $0 <= record.standings.round } ?? (session.start < now)
            }
            if session.start < record.changedAt { return true }
            guard let round = session.round, session.isFirstOfRound else { return false }
            return round <= record.standings.round && session.start < record.changedAt + Self.surprise
        }
    }

    /// Whether the round is higher than the number of races that had begun: this device does not know of a race, or its
    /// clock is wrong. Or the API still counts a race that was put off or cancelled.
    private func isUnexplained(_ record: StandingsRecord, orCancelled: Bool) -> Bool {
        guard sessions[record.standings.year] != nil, let counted = counted(in: record) else { return false }
        let races = counted.filter { orCancelled || $0.round != nil }
            .map { [$0.reference.race, $0.reference.circuitID] }
        return record.standings.round > Set(races).count
    }

    /// Whether this table can have a result that nobody can name, and that was not lifted.
    private func isInDoubt(_ record: StandingsRecord) -> Bool {
        isUnexplained(record, orCancelled: false)
            && record.standings.round > results.lifted.rounds[record.standings.year] ?? 0
    }

    /// Whose results this table would give away. Nil if that is not known: then it stays covered as well.
    func hidden(in record: StandingsRecord) -> [ResultSession]? {
        counted(in: record)?.filter { session in lifted[session.reference].map { session.start > $0 } ?? true }
    }

    // swiftlint:enable discouraged_optional_collection

    /// The lifting of these results, as far as this table can have them.
    private func lift(_ sessions: [ResultSession], in record: StandingsRecord) -> LiftedResults {
        // After a Sprint, the race of the same round is still to come.
        let round = record.standings.round - (endsWithSprint(record) ? 1 : 0)
        return LiftedResults(
            sessions: sessions.map { session in
                LiftedResult(session: session.reference, until: max(session.start, min(record.changedAt, now)))
            }, rounds: [record.standings.year: round])
    }

    private func isLifted(_ record: StandingsRecord) -> Bool {
        hidden(in: record)?.isEmpty == true && !isInDoubt(record)
    }
    private func mayShow(_ record: StandingsRecord) -> Bool { results.showsAlways || isLifted(record) }

    /// The tables that may show, the newest first.
    var visible: [StandingsRecord] { records.reversed().filter(mayShow) }

    /// The table that the next lifting would show: the first one after what shows now, so that each race can wait for
    /// its own tap.
    var next: StandingsRecord? {
        let shown = records.lastIndex(where: mayShow) ?? -1
        return records.dropFirst(shown + 1).first
    }

    /// What to say about the next one, or nil if everything shows.
    var cover: StandingsOutlook.Cover? {
        guard let next else { return nil }
        let hidden = hidden(in: next)
        // One that the API does not count has no result, as far as anybody knows.
        let counted = hidden?.filter { $0.round != nil } ?? []
        // Nor can a name be given if there may be another one.
        let last = isUnexplained(next, orCancelled: true) ? nil : counted.last ?? hidden?.last
        return StandingsOutlook.Cover(
            results: lift(hidden ?? [], in: next), count: counted.count, race: last?.race,
            isSprint: last?.reference.kind == .sprint,
            canLift: hidden.map { $0.allSatisfy { $0.end <= now } } ?? false)
    }

    /// Whether the last result in this table is that of a Sprint, and the race of its round is still to come.
    func endsWithSprint(_ record: StandingsRecord) -> Bool {
        guard let last = counted(in: record)?.last else { return false }
        return last.reference.kind == .sprint && last.round == record.standings.round
    }

    /// Those worth keeping: the newest one whose covers are all lifted, and all after it. Of tables that count the same
    /// results, only the last. The switch does not matter, because it can be turned off again.
    var needed: [StandingsRecord] {
        let kept = records.enumerated().filter { index, record in
            guard let next = records.dropFirst(index + 1).first else { return true }
            guard let sessions = counted(in: record), let later = counted(in: next) else {
                return next.standings != record.standings
            }
            return later.map(\.reference) != sessions.map(\.reference) || (isInDoubt(next) && !isInDoubt(record))
        }.map(\.element)
        return Array(kept.dropFirst(kept.lastIndex(where: isLifted) ?? 0))
    }

    /// Every result that is in a table here.
    var all: LiftedResults { results(in: records) }

    /// The same without those of the last weekend. While results always show, these are the ones that may not have been
    /// seen yet.
    var older: LiftedResults {
        guard let last = records.last else { return LiftedResults() }
        let weekend = counted(in: last)?.last?.reference
        let earlier = results(
            in: records.filter { record in
                (record.standings.year, record.standings.round) != (last.standings.year, last.standings.round)
            })
        let sessions = all.sessions.filter { result in
            guard let weekend else { return true }
            let session = result.session
            return (session.year, session.race, session.circuitID) != (weekend.year, weekend.race, weekend.circuitID)
        }
        return LiftedResults(sessions: sessions, rounds: earlier.rounds)
    }

    private func results(in records: [StandingsRecord]) -> LiftedResults {
        records.reduce(into: LiftedResults()) { $0.add(lift(counted(in: $1) ?? [], in: $1)) }
    }
}

extension SeasonStore {
    /// Every table on this device that is still needed, also those that are covered. Only for the code that decides
    /// what may show and what to fetch.
    func standingsOnDevice(at now: Date) -> KnownStandings {
        let year = Day(now, in: .gmt).year
        let records = (year - 3...year).flatMap { year in
            earlierStandings(year: year) + [standings(year: year)].compactMap(\.self)
        }
        // Without a readable file everything stays covered.
        return known(records, (try? shownResults()) ?? ShownResults(), at: now)
    }

    /// These tables with what is known about their races.
    func known(_ records: [StandingsRecord], _ results: ShownResults, at now: Date) -> KnownStandings {
        let years = Set(records.map(\.standings.year))
        let seasons = seasons(around: now, also: years)
        return KnownStandings(
            records: records, results: results, seasons: seasons,
            lostYears: years.filter { seasons.season(year: $0) == nil && hasCalendarFile(year: $0) }, at: now)
    }

    /// Whether every result shows at once. Off until somebody turns it on.
    public var showsResults: Bool { (try? shownResults().showsAlways) ?? false }

    /// Turns that on or off. Off covers again what was not lifted before, such as the last weekend's results: they may
    /// not have been seen. Returns whether that is a change.
    @discardableResult
    public func setShowsResults(_ shows: Bool) throws -> Bool {
        try changeShownResults { $0.showsAlways = shows }
    }

    /// Lifts this cover, and no other. Returns whether it was still there.
    @discardableResult
    public func lift(_ cover: StandingsOutlook.Cover) throws -> Bool {
        try changeShownResults { results in
            results.lifted.add(cover.results)
            results.liftedHere.add(cover.results)
        }
    }

    /// Lifts what was lifted on the other device. Returns whether that is news here. If the clock there is fast, it
    /// must not take the place of what is lifted here.
    @discardableResult
    public func lift(_ results: LiftedResults, at now: Date) throws -> Bool {
        try changeShownResults { $0.lifted.add(results.known(at: now)) }
    }

    /// What the iPhone tells the watch: all that it may show itself. The switch stays here, or a watch out of reach
    /// would go on showing results after it is turned off.
    public func liftedResults(at now: Date) -> LiftedResults {
        let known = standingsOnDevice(at: now)
        var results = known.results.lifted
        if known.results.showsAlways { results.add(known.all) }
        return results
    }

    /// What the watch tells the iPhone: only what was lifted on the watch, and not what it has from there.
    public var resultsLiftedHere: LiftedResults { (try? shownResults().liftedHere) ?? LiftedResults() }
}
