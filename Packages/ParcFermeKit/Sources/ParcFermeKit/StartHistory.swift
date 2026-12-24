import Foundation

/// What the calendar says about the start of one session.
enum StartState: Hashable, Codable, Sendable {
    case at(Date)
    case timeUnknown
    /// No longer part of the weekend, although the race is.
    case dropped
    case cancelled

    var date: Date? {
        if case .at(let date) = self { date } else { nil }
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
        let dates = states.compactMap { $0?.date }
        guard let first = dates.min(), let last = dates.max() else { return false }
        return last > now && first < now + nearTime
    }
}

extension Season {
    /// What this season says about a session, or nil if it does not know the race.
    func startState(of session: SessionReference) -> StartState? {
        guard let race = race(of: session) else { return nil }
        if race.status == .cancelled { return .cancelled }
        guard let session = race.sessions.first(where: { $0.kind == session.kind }) else { return .dropped }
        return session.time.start.map(StartState.at) ?? .timeUnknown
    }

    /// What is different in a newer calendar, noticed at this moment.
    ///
    /// The first time that is published for a session is not a move, unless one of the known moves took one away.
    func moves(to new: Season, after known: [StartMove], at now: Date) -> [StartMove] {
        // Also the sessions that only the newer one has: they can be back after they were dropped.
        let sessions = (races.map { ($0, self) } + new.races.map { ($0, new) }).flatMap { race, season in
            race.sessions.compactMap { new.current(season.reference(to: $0.kind, of: race)) }
        }
        var seen: Set<SessionReference> = []
        return sessions.filter { seen.insert($0).inserted }.compactMap { session in
            guard let old = startState(of: session), let current = new.startState(of: session), old != current else {
                return nil
            }
            let isMove =
                switch (old, current) {
                case (.at, _), (.cancelled, .at): true
                case (.timeUnknown, .at), (.dropped, .at): known.contains { $0.session == session }
                default: false
                }
            return isMove ? StartMove(session: session, from: old, noticed: now) : nil
        }
    }
}

extension SeasonRecord {
    /// Adds what has changed since the season that was shown before this record, and forgets what is no news any more.
    ///
    /// The first list from the API takes the place of the calendar in the app. Whatever is different then has not
    /// moved: two sources disagree. Only in the next seven days does it count, because someone may rely on it.
    ///
    /// - Parameters:
    ///   - before: the season as it was shown, without the person's own choices.
    ///   - old: the record it came from, or nil if it was the calendar in the app.
    ///   - published: the calendar in the app for this year.
    mutating func noteMoves(since before: Season?, _ old: SeasonRecord?, published: [Race]) {
        let season = season(published: published)
        let known = (old?.moves ?? []).filter { $0.isNews(at: fetchedAt) }.map { move in
            var move = move
            move.session = season.current(move.session) ?? move.session
            return move
        }
        let new = before?.moves(to: season, after: known, at: fetchedAt) ?? []
        moves =
            known
            + new.filter { move in
                old != nil || StartMove.isNear(move.from, season.startState(of: move.session), at: fetchedAt)
            }
    }
}
