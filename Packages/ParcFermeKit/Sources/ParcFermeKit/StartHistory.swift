import Foundation

/// What the calendar says about the start of one session.
enum StartState: Hashable, Codable, Sendable {
    case at(Date)
    /// Only the day is known, as it is at the venue.
    case timeUnknown(Day)
    /// No longer part of the weekend, although the race is.
    case dropped
    case cancelled

    var date: Date? {
        if case .at(let date) = self { date } else { nil }
    }

    /// About when that is, or nil if it is never.
    fileprivate var moment: Date? {
        switch self {
        case .at(let date): date
        case .timeUnknown(let day): day.noon(in: .gmt)
        case .dropped, .cancelled: nil
        }
    }

    init(of kind: SessionKind, in race: Race) {
        let time = race.sessions.first { $0.kind == kind }?.time
        self =
            switch (race.status, time) {
            case (.cancelled, _): .cancelled
            case (_, .at(let date)): .at(date)
            case (_, .toBeConfirmed(let day)): .timeUnknown(day)
            case (_, nil): .dropped
            }
    }
}

/// A change that the source made to the start of one session, as this device found it.
struct StartMove: Hashable, Codable, Sendable {
    /// Under the name that the race has now.
    var session: SessionReference
    /// What the calendar said before.
    let from: StartState
    /// When this device got the new calendar. The source does not say when it changed something.
    let noticed: Date

    /// How long a move is worth showing.
    static let newsTime: TimeInterval = 7 * 24 * 3600
    /// How far ahead a session matters enough to say that it has moved.
    static let nearTime: TimeInterval = 7 * 24 * 3600

    func isNews(at now: Date) -> Bool { now < noticed + Self.newsTime }

    /// Whether one of these times is still to come, and one is in the next seven days.
    static func isNear(_ states: StartState?..., at now: Date) -> Bool {
        let dates = states.compactMap { $0?.moment }
        guard let first = dates.min(), let last = dates.max() else { return false }
        return last > now && first < now + nearTime
    }
}

/// The start that a session had until it moved, to show beside the new one for a while.
struct EarlierStart: Hashable, Sendable {
    let start: Date
    /// When the move is no news any more.
    let until: Date
}

extension [StartMove] {
    /// The moves that are still news, and of each of their sessions the last time that it had before those.
    func news(at now: Date) -> [StartMove] {
        let sessions = Set(filter { $0.isNews(at: now) }.map(\.session))
        let earlier = sessions.compactMap { session in
            last { $0.session == session && !$0.isNews(at: now) && $0.from.date != nil }
        }
        return filter { $0.isNews(at: now) || earlier.contains($0) }
    }

    /// The last time that this session had and has no more.
    func earlierStart(of session: Session, in race: Race, year: Int) -> EarlierStart? {
        let reference = SessionReference(year: year, race: race, kind: session.kind)
        let moves = filter { $0.session == reference }
        guard let start = moves.compactMap(\.from.date).last(where: { $0 != session.time.start }),
            let latest = moves.last
        else { return nil }
        return EarlierStart(start: start, until: latest.noticed + StartMove.newsTime)
    }
}

extension Season {
    /// What this season says about a session, or nil if it does not know the race.
    func startState(of session: SessionReference) -> StartState? {
        race(of: session).map { StartState(of: session.kind, in: $0) }
    }

    /// What is different in a newer calendar, noticed at this moment. `known` are the moves so far.
    func moves(to new: Season, after known: [StartMove], at now: Date) -> [StartMove] {
        // One to one, because two races can be run at one circuit.
        Race.matches(of: races, in: new.races).sorted { $0.value < $1.value }.flatMap { index, newIndex in
            let (old, race) = (races[index], new.races[newIndex])
            // Also the sessions that only the newer one has: they can be back after they were dropped.
            let kinds = SessionKind.allCases.filter { kind in
                (old.sessions + race.sessions).contains { $0.kind == kind }
            }
            return kinds.compactMap { kind in
                let session = new.reference(to: kind, of: race)
                let last = known.last { $0.session == session }
                var from = StartState(of: kind, in: old)
                // It was cancelled, and only the flag is gone since: the race was not back in the list.
                if old.status == .notConfirmed, last?.from == from { from = .cancelled }
                return Self.isMove(from, to: StartState(of: kind, in: race), in: race, after: last)
                    ? StartMove(session: session, from: from, noticed: now) : nil
            }
        }
    }

    private static func isMove(_ old: StartState, to new: StartState, in race: Race, after last: StartMove?) -> Bool {
        guard old != new else { return false }
        return switch (old, new) {
        // Held after all, but only if it is in the list again: the flag alone can come and go.
        case (.cancelled, _): race.status == .scheduled
        // The first time that is published is not a move, unless it is on another day or there was one before.
        case (.timeUnknown(let day), .at(let date)):
            last != nil || ![race.timeZone ?? .gmt, .gmt].contains { Day(date, in: $0) == day }
        case (.dropped, _): last != nil
        default: true
        }
    }
}

extension SeasonRecord {
    /// Adds what has changed since the season that was shown before this record, and forgets what is no news any more.
    ///
    /// The API's list takes the place of the calendar in the app, at once or in steps. Whatever is different then has
    /// not moved: two sources disagree. Only in the next seven days does it count, because someone may rely on it.
    ///
    /// - Parameters:
    ///   - before: the season as it was shown, without the person's own choices.
    ///   - old: the record it came from, or nil if it was the calendar in the app.
    ///   - published: the calendar in the app for this year.
    mutating func noteMoves(since before: Season?, _ old: SeasonRecord?, published: [Race]) {
        let season = season(published: published)
        let known = (old?.moves ?? []).news(at: fetchedAt).map { move in
            var move = move
            move.session = season.current(move.session) ?? move.session
            return move
        }
        // What the API itself said until now.
        let said = Season(year: year, races: (old?.races ?? []) + (old?.dropped ?? []), source: .api(fetchedAt))
        let new = before?.moves(to: season, after: known, at: fetchedAt) ?? []
        moves =
            known
            + new.filter { move in
                switch move.from {
                case .cancelled, .dropped: return true
                case .at, .timeUnknown:
                    return said.startState(of: move.session) == move.from
                        || StartMove.isNear(move.from, season.startState(of: move.session), at: fetchedAt)
                }
            }
    }
}
