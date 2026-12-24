import Foundation

/// The sessions of a race weekend, in the order they are usually run.
public enum SessionKind: String, CaseIterable, Codable, Sendable {
    case practice1, practice2, sprintQualifying, practice3, sprint, qualifying, race

    var usualPlace: Int { Self.allCases.prefix { $0 != self }.count }

    public var name: LocalizedStringResource {
        switch self {
        case .practice1: "Practice 1"
        case .practice2: "Practice 2"
        case .practice3: "Practice 3"
        case .sprintQualifying: "Sprint Qualifying"
        case .sprint: "Sprint"
        case .qualifying: "Qualifying"
        case .race: "Race"
        }
    }
}

extension SessionKind {
    /// For a place with room for a few letters.
    var shortName: LocalizedStringResource {
        switch self {
        case .practice1: "FP1"
        case .practice2: "FP2"
        case .practice3: "FP3"
        case .sprintQualifying: "SQ"
        case .sprint: "Sprint"
        case .qualifying: "Quali"
        case .race: "Race"
        }
    }
}

/// When a session starts, as far as it has been published.
///
/// Saved as one text: `2027-03-14T15:00:00Z`, or `2027-03-14` when the time is to be confirmed.
public enum SessionTime: Hashable, Sendable {
    case at(Date)
    /// Only the date is known. It is the date at the venue.
    case toBeConfirmed(Day)

    public var start: Date? {
        if case .at(let date) = self { date } else { nil }
    }

    /// The date to show: in the given time zone if the time is known, and otherwise as published.
    public func day(in timeZone: TimeZone) -> Day {
        switch self {
        case .at(let date): Day(date, in: timeZone)
        case .toBeConfirmed(let day): day
        }
    }
}

extension SessionTime: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        if let day = Day(text) {
            self = .toBeConfirmed(day)
        } else if let date = try? Date(text, strategy: .iso8601) {
            self = .at(date)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date or a time: \(text)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .at(let date): try container.encode(date.formatted(.iso8601))
        case .toBeConfirmed(let day): try container.encode(day.description)
        }
    }
}

public struct Session: Hashable, Codable, Sendable {
    enum CodingKeys: CodingKey { case kind, time }

    public let kind: SessionKind
    public let time: SessionTime
    /// Worked out when the calendar is read, and never saved.
    var earlier: EarlierStart?
    /// If the time is the person's own and not the official one. Not saved here either.
    public internal(set) var own: OwnStart?

    public init(kind: SessionKind, time: SessionTime) {
        self.kind = kind
        self.time = time
    }
}

/// One Grand Prix weekend.
public struct Race: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case scheduled
        /// The API has this season but does not list this race, and does not say that it is cancelled.
        case notConfirmed
        /// The API says that it is cancelled.
        case cancelled
    }

    public let name: String
    public let circuitID: String
    public let circuitName: String
    public let locality: String
    public let country: String
    /// The venue's time zone, if known: the API does not give it.
    public internal(set) var timeZoneID: String?
    /// A condition published with the calendar, such as a pending homologation.
    public internal(set) var note: String?
    /// In a `Season`, in the order they are run.
    public internal(set) var sessions: [Session]
    /// Worked out when the calendar is read, and never saved.
    public internal(set) var status = Status.scheduled

    public var isSprintWeekend: Bool {
        sessions.contains { $0.kind == .sprint || $0.kind == .sprintQualifying }
    }

    public var timeZone: TimeZone? { timeZoneID.flatMap(TimeZone.init(identifier:)) }

    public var raceTime: SessionTime? { sessions.last { $0.kind == .race }?.time }

    /// The race's date at the venue, or in UTC if the venue's time zone is not known.
    var day: Day? { raceTime?.day(in: timeZone ?? .gmt) }

    /// The sessions by day, and within a day by start time. One without a time comes after those it usually follows.
    var sessionsInOrder: [Session] {
        let days = Dictionary(grouping: sessions) { $0.time.day(in: timeZone ?? .gmt) }
        return days.sorted { $0.key < $1.key }.flatMap { _, sessions in
            let usual = sessions.sorted { $0.kind.usualPlace < $1.kind.usualPlace }
            let timed = usual.compactMap { session in session.time.start.map { (session: session, start: $0) } }
            var result = timed.sorted { $0.start < $1.start }.map(\.session)
            for session in usual where session.time.start == nil {
                let before = result.lastIndex { $0.kind.usualPlace < session.kind.usualPlace }
                result.insert(session, at: before.map { $0 + 1 } ?? 0)
            }
            return result
        }
    }

    /// The first and last day of the weekend, in the given time zone where the times are known.
    public func days(in timeZone: TimeZone) -> ClosedRange<Day>? {
        let days = sessions.map { $0.time.day(in: timeZone) }
        guard let first = days.min(), let last = days.max() else { return nil }
        return first...last
    }
}

extension Session: Identifiable {
    /// Unique within a race.
    public var id: SessionKind { kind }
}

extension Race: Identifiable {
    /// Unique within a season, and the same when the API renumbers the rounds.
    public var id: String { "\(name), \(circuitID)" }
}

extension Race: Codable {
    enum CodingKeys: CodingKey {
        case name, circuitID, circuitName, locality, country, timeZoneID, note, sessions
    }
}

/// A season's races in date order, cancelled ones included.
public struct Season: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// The calendar in the app, as published on this day.
        case bundled(Day)
        /// The API, as read at this time.
        case api(Date)
    }

    /// When the source was asked. The calendar in the app is older than any answer.
    var fetched: Date { if case .api(let date) = source { date } else { .distantPast } }

    public let year: Int
    public let races: [Race]
    public let source: Source
    /// What the source has changed about the starts in the last days, oldest first.
    let moves: [StartMove]
    /// The starts that the person has set, also those that have ended since.
    let ownStarts: [SessionReference: OwnStart]

    init(
        year: Int, races: [Race], source: Source, moves: [StartMove] = [],
        ownStarts: [SessionReference: OwnStart] = [:]
    ) {
        self.year = year
        self.source = source
        self.moves = moves
        self.ownStarts = ownStarts
        self.races = races.map { race in
            var race = race
            race.sessions = race.sessionsInOrder.map { session in
                var session = session
                // Beside a time of their own, the person needs the official one and not an older one.
                session.earlier =
                    session.own == nil ? moves.earlierStart(of: session, in: race, year: year) : nil
                return session
            }
            return race
        }.sorted { a, b in
            guard let first = a.day, let second = b.day, first != second else { return a.day != nil && b.day == nil }
            return first < second
        }
    }
}
