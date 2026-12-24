import Foundation

/// The two championships.
public enum Championship: String, CaseIterable, Codable, Sendable {
    case drivers, constructors
}

public struct Team: Hashable, Codable, Sendable {
    public let id: String
    public let name: String
}

/// One driver's place in the table.
struct DriverStanding: Hashable, Codable {
    let id: String
    /// The usual three letters. The API does not have them for everyone.
    let code: String?
    let givenName: String
    let familyName: String
    /// Nil if the API gives no place.
    let position: Int?
    /// Can be a half.
    let points: Double
    /// Every team of the season, in the order of the first race for each. So the last one is not always the current
    /// one: a driver can go back.
    let teams: [Team]
}

struct TeamStanding: Hashable, Codable {
    let team: Team
    let position: Int?
    let points: Double
}

/// Both tables of a season, in the API's order: it has already settled ties by the better results.
struct Standings: Hashable, Codable {
    let year: Int
    /// The last race weekend that they count.
    let round: Int
    let drivers: [DriverStanding]
    let constructors: [TeamStanding]
}

extension Standings {
    /// Invented names and points for the widget gallery, because the app has no standings of its own before the first
    /// fetch. Never shown anywhere else.
    static func sample(year: Int) -> Self {
        let teams = [
            "Amber", "Birch", "Cobalt", "Dune", "Ember", "Fjord", "Granite", "Harbour", "Indigo", "Juniper", "Kestrel",
        ].map { Team(id: "sample-\($0)", name: $0) }
        let names = [
            "Adler", "Bishop", "Castell", "Duarte", "Ekström", "Fontaine", "Grant", "Hayashi", "Ivers", "Jansen",
            "Keller", "Lombard", "Moreau", "Novak", "Okafor", "Prescott", "Quinn", "Romero", "Sorel", "Tanaka", "Urban",
            "Vidal",
        ]
        let points = names.indices.map { Double((names.count - 1 - $0) * 11) }
        return Self(
            year: year, round: 12,
            drivers: names.enumerated().map { index, name in
                DriverStanding(
                    id: "sample-\(name)", code: name.prefix(3).uppercased(), givenName: "Sam", familyName: name,
                    position: index + 1, points: points[index], teams: [teams[index / 2]])
            },
            constructors: teams.enumerated().map { index, team in
                TeamStanding(team: team, position: index + 1, points: points[index * 2] + points[index * 2 + 1])
            })
    }
}

/// What is kept from the API about one season's standings.
struct StandingsRecord: Codable, Equatable {
    /// As in `SeasonRecord`.
    static let currentVersion = 1

    var version = currentVersion
    let standings: Standings
    /// When the API was last asked.
    let fetchedAt: Date
    /// When it first gave this answer.
    let changedAt: Date
    /// Whether that was still to come at a later answer, so that the clock was wrong. Nil if not, as in older files.
    var hasWrongTime: Bool?  // swiftlint:disable:this discouraged_optional_boolean - so that older files can be read

    /// The record after a new answer to a request of this time. If the app was suspended in between, the answer can
    /// come much later, and have a result that was not there when it was asked for.
    static func updated(_ old: Self?, _ standings: Standings, at now: Date, answered: Date? = nil) -> Self {
        let answered = max(answered ?? now, now)
        guard let old, old.standings == standings else {
            return Self(standings: standings, fetchedAt: now, changedAt: answered)
        }
        // It keeps a time that is to come: an earlier one could say that it does not have the last race.
        return Self(
            standings: standings, fetchedAt: now, changedAt: old.changedAt,
            hasWrongTime: old.changedAt > answered ? true : old.hasWrongTime)
    }
}
