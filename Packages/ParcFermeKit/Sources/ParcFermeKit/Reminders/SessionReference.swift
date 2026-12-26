import Foundation

/// The kinds of session as someone chooses them: the three practices are one choice.
public enum SessionGroup: String, CaseIterable, Codable, Sendable {
    case practice, sprintQualifying, sprint, qualifying, race

    public var name: LocalizedStringResource {
        switch self {
        case .practice: "Practice"
        case .sprintQualifying: SessionKind.sprintQualifying.name
        case .sprint: SessionKind.sprint.name
        case .qualifying: SessionKind.qualifying.name
        case .race: SessionKind.race.name
        }
    }

    /// As in "every race at night".
    public var inSentence: String {
        let name = String(localized: name)
        return switch self {
        case .practice, .qualifying, .race: name.lowercased()
        case .sprintQualifying, .sprint: name
        }
    }
}

extension SessionKind {
    /// The kind of session that someone follows: all three practices count as one.
    public var group: SessionGroup {
        switch self {
        case .practice1, .practice2, .practice3: .practice
        case .sprintQualifying: .sprintQualifying
        case .sprint: .sprint
        case .qualifying: .qualifying
        case .race: .race
        }
    }
}

/// Names one session in a way that can be saved, and that still finds it after the API has renamed or moved its race.
public struct SessionReference: Hashable, Codable, Sendable {
    let year: Int
    let race: String
    let circuitID: String
    public let kind: SessionKind
    /// The fixed moment this reminder belongs to, if it is for a 24-hour race's key time.
    public let keyTime: RaceKeyTime?

    init(year: Int, race: String, circuitID: String, kind: SessionKind, keyTime: RaceKeyTime? = nil) {
        self.year = year
        self.race = race
        self.circuitID = circuitID
        self.kind = kind
        self.keyTime = keyTime
    }

    init(year: Int, race: Race, kind: SessionKind) {
        self.init(year: year, race: race.name, circuitID: race.circuitID, kind: kind)
    }

    /// Unique in a season, and the same each time while the race keeps its name and circuit.
    var id: String {
        "\(year), \(race), \(circuitID), \(kind.rawValue)" + (keyTime.map { ", \($0.rawValue)" } ?? "")
    }

    /// Whether it can be the same session under another name or at another circuit.
    func isLike(_ other: Self) -> Bool {
        year == other.year && kind == other.kind && keyTime == other.keyTime
            && (Race.event(race) == Race.event(other.race) || circuitID == other.circuitID)
    }
}

extension Season {
    /// The race that this session belongs to now. The rules are those of `Race.matches`: the event's name first, then
    /// the circuit, which is proof only if no other race is run there.
    func race(of session: SessionReference) -> Race? {
        guard !session.isBigRace, session.year == year else { return nil }
        let sameEvent = races.filter { $0.event == Race.event(session.race) }
        if let race = sameEvent.first(where: { $0.circuitID == session.circuitID }) ?? sameEvent.first { return race }
        let sameCircuit = races.filter { $0.circuitID == session.circuitID }
        return sameCircuit.count == 1 ? sameCircuit.first : nil
    }

    func reference(to kind: SessionKind, of race: Race) -> SessionReference {
        SessionReference(year: year, race: race, kind: kind)
    }
}

/// A session at the time it had when something was said about it. At another time it is news again.
struct SessionMark: Hashable, Codable, Sendable {
    let session: SessionReference
    let start: Date
}
