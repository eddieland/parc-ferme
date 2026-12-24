import Foundation

/// A start that the person has set themselves, because the official one is wrong.
public struct OwnStart: Hashable, Codable, Sendable {
    public let start: Date
    /// What the calendar said then. When it says something else, this start has ended.
    let replaced: StartState
    /// When that calendar was fetched. Whatever the source has published after it ends this start, also if the answer
    /// was still on its way when the person set it.
    let seen: Date
    /// When the app found that it has ended. The calendar forgets in time why it did.
    var ended: Date?

    /// The official start that it stands in for, or nil if that was not known.
    public var official: Date? { replaced.date }
}

/// What the person has chosen for one session. Each choice is optional, so that others can be added.
struct SessionChoice: Equatable, Codable, Sendable {
    let session: SessionReference
    var ownStart: OwnStart?

    var isEmpty: Bool { ownStart == nil }
}

/// Everything that the person has chosen for single sessions.
public struct SessionChoices: Equatable, Codable, Sendable {
    /// At most one for each session.
    private(set) var entries: [SessionChoice] = []

    public init() {
        // Nothing is chosen yet.
    }

    /// Sets another start for a session, or goes back to the official one with nil or with that very time.
    ///
    /// The race and the season are the ones on the screen, even if there is a newer calendar by now.
    public mutating func setStart(_ start: Date?, of kind: SessionKind, in race: Race, of season: Season) {
        let session = season.reference(to: kind, of: race)
        let official = race.sessions.first { $0.kind == kind }?.own?.replaced ?? StartState(of: kind, in: race)
        let own = start.flatMap { start in
            start == official.date ? nil : OwnStart(start: start, replaced: official, seen: season.fetched)
        }
        change(session, in: season) { $0.ownStart = own }
    }

    private mutating func change(
        _ session: SessionReference, in season: Season, _ edit: (inout SessionChoice) -> Void
    ) {
        var choice = SessionChoice(session: session)
        // It may have been made under an older name of the race.
        if let index = entries.firstIndex(where: { season.current($0.session) == session }) {
            choice = entries.remove(at: index)
        }
        edit(&choice)
        if !choice.isEmpty { entries.append(choice) }
    }

    /// Notes which starts have ended. Forgets those that ended a week ago, and those of sessions that are long over.
    public mutating func forgetOldStarts(in season: Season, at now: Date) {
        let old = now - StartMove.newsTime
        for index in entries.indices {
            guard var own = entries[index].ownStart else { continue }
            if own.ended == nil, let session = season.current(entries[index].session),
                season.ownStarts[session] == own, !season.hasOwnStart(session)
            {
                own.ended = now
            }
            let isOver = max(own.start, own.official ?? .distantPast) < old
            entries[index].ownStart = isOver || own.ended.map { $0 < old } == true ? nil : own
        }
        entries.removeAll(where: \.isEmpty)
    }
}

/// Keeps the choices beside the calendar, where the app and its widgets can read them. Only the app changes them.
public struct SessionChoicesStore: Sendable {
    let folder: URL

    private var url: URL { folder.appending(path: "session-choices.json") }

    /// What is chosen, or nothing if the file is damaged.
    ///
    /// It throws if there is a file that cannot be read, as before the first unlock after a restart.
    public func choices() throws -> SessionChoices {
        do {
            return try JSONDecoder().decode(SessionChoices.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return SessionChoices()
        } catch is DecodingError {
            return SessionChoices()
        }
    }

    /// Changes the choices and saves them. Returns whether they are different now.
    @discardableResult
    public func change(_ edit: (inout SessionChoices) -> Void) throws -> Bool {
        let old = try choices()
        var new = old
        edit(&new)
        guard new != old else { return false }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(new).write(to: url, options: .atomic)
        return true
    }
}

extension SeasonStore {
    /// See `SessionChoices.forgetOldStarts(in:at:)`. For the app: nobody else changes the choices.
    public func forgetOldStarts(at now: Date) throws {
        guard let season = season(at: now) else { return }
        try choices.change { $0.forgetOldStarts(in: season, at: now) }
    }
}

extension Race {
    /// Whether the person may set another start for this session. Also after it should have begun: a late start is
    /// often not published for hours, and then the calendar takes the session for over.
    public func canSetStart(of session: Session, at now: Date) -> Bool {
        let latest = [session.time.start, session.own?.official].compactMap(\.self).max()
        let end = latest ?? session.time.day(in: timeZone ?? .gmt).end(in: timeZone ?? Self.lastTimeZone)
        return status != .cancelled && now < end + 24 * 3600
    }

    /// Where to begin when the person sets a start: at the one that is known, or else in the middle of its day.
    public func startToSet(for session: Session) -> Date {
        session.time.start ?? session.time.day(in: timeZone ?? .gmt).noon(in: timeZone ?? .gmt)
    }
}

extension Season {
    /// This season with the person's own starts in place of the official ones.
    func with(_ choices: SessionChoices) -> Season {
        var starts: [SessionReference: OwnStart] = [:]
        for choice in choices.entries {
            if let session = current(choice.session), let own = choice.ownStart { starts[session] = own }
        }
        guard !starts.isEmpty else { return self }
        let races = races.map { race in
            var race = race
            race.sessions = race.sessions.map { session in
                let reference = reference(to: session.kind, of: race)
                guard let own = starts[reference], !hasEnded(own, of: reference) else { return session }
                var session = Session(kind: session.kind, time: .at(own.start))
                session.own = own
                return session
            }
            return race
        }
        return Season(
            year: year, races: races, source: source, moves: moves + moves(endingOneOf: starts), ownStarts: starts)
    }

    /// A time that is published for the first time is no move, but it is one for a person who has set another.
    private func moves(endingOneOf starts: [SessionReference: OwnStart]) -> [StartMove] {
        guard case .api = source else { return [] }
        return starts.compactMap { session, own in
            guard hasEnded(own, of: session), startState(of: session) != own.replaced,
                !moves.contains(where: { $0.session == session && $0.noticed > own.seen })
            else { return nil }
            return StartMove(session: session, from: own.replaced, noticed: own.ended ?? fetched)
        }
    }

    /// Whether the person's own start counts for this session now.
    func hasOwnStart(_ session: SessionReference) -> Bool {
        race(of: session)?.sessions.contains { $0.kind == session.kind && $0.own != nil } ?? false
    }

    /// Whether the source has published something else since the person set this start.
    private func hasEnded(_ own: OwnStart, of session: SessionReference) -> Bool {
        if own.ended != nil { return true }
        // Also if it is back by now at what it was: then it has thought about it.
        if moves.contains(where: { $0.session == session && $0.from == own.replaced && $0.noticed > own.seen }) {
            return true
        }
        // The watch can still have an older calendar than the iPhone had. That ends nothing.
        guard case .api(let fetched) = source, fetched > own.seen else { return false }
        return startState(of: session) != own.replaced
    }
}
