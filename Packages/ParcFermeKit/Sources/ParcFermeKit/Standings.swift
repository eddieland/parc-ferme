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

    /// The record after a new answer.
    static func updated(_ old: Self?, _ standings: Standings, at now: Date) -> Self {
        Self(
            standings: standings, fetchedAt: now,
            changedAt: old?.standings == standings ? old?.changedAt ?? now : now)
    }
}
