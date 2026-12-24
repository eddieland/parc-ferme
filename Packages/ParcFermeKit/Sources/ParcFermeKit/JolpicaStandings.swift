import Foundation

extension JolpicaClient {
    /// The drivers' table, or nil while the season has no result.
    func driverStandings(year: Int, now: Date) async throws -> (round: Int, rows: [DriverStanding])? {
        guard let list = try await standings("driverstandings", year: year, now: now) else { return nil }
        let (round, rows) = try list.rows(list.driverStandings)
        let drivers = try rows.map { row in
            DriverStanding(
                id: row.driver.driverId, code: row.driver.code, givenName: row.driver.givenName,
                familyName: row.driver.familyName, position: row.position.flatMap { Int($0) },
                points: try row.points.number, teams: row.constructors.map(\.team))
        }
        return (round, drivers)
    }

    /// The constructors' table, or nil while the season has no result.
    func constructorStandings(year: Int, now: Date) async throws -> (round: Int, rows: [TeamStanding])? {
        guard let list = try await standings("constructorstandings", year: year, now: now) else { return nil }
        let (round, rows) = try list.rows(list.constructorStandings)
        let teams = try rows.map { row in
            TeamStanding(
                team: row.constructor.team, position: row.position.flatMap { Int($0) }, points: try row.points.number)
        }
        return (round, teams)
    }

    private func standings(_ table: String, year: Int, now: Date) async throws -> StandingsAnswer.List? {
        let data = try await get("ergast/f1/\(year)/\(table)/", ["limit": "100"], now: now)
        guard let content = (try? Self.decoder.decode(StandingsAnswer.self, from: data))?.mRData,
            content.standingsTable.season == String(year), content.offset == "0",
            content.standingsTable.standingsLists.count <= 1
        else { throw Failure.unexpectedAnswer }
        let list = content.standingsTable.standingsLists.first
        let count = (list?.driverStandings.count ?? 0) + (list?.constructorStandings.count ?? 0)
        guard content.total == String(count) else { throw Failure.unexpectedAnswer }
        return count == 0 ? nil : list
    }
}

// The API's own fields. Its numbers are text.

private struct StandingsAnswer: Decodable {
    struct Constructor: Decodable {
        let constructorId: String
        let name: String

        var team: Team { Team(id: constructorId, name: name) }
    }
    struct Driver: Decodable {
        let driverId: String
        let code: String?
        let givenName: String
        let familyName: String
    }
    struct DriverRow: Decodable {
        let position: String?
        let points: String
        let driver: Driver
        let constructors: [Constructor]
    }
    struct ConstructorRow: Decodable {
        let position: String?
        let points: String
        let constructor: Constructor
    }
    struct List: Decodable {
        let round: String
        /// Only the table that was asked for has rows.
        let driverStandings: [DriverRow]
        let constructorStandings: [ConstructorRow]

        enum CodingKeys: CodingKey { case round, driverStandings, constructorStandings }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            round = try values.decode(String.self, forKey: .round)
            driverStandings = try values.decodeIfPresent([DriverRow].self, forKey: .driverStandings) ?? []
            constructorStandings =
                try values.decodeIfPresent([ConstructorRow].self, forKey: .constructorStandings) ?? []
        }

        func rows<Row>(_ rows: [Row]) throws -> (Int, [Row]) {
            guard let round = Int(round), !rows.isEmpty else { throw JolpicaClient.Failure.unexpectedAnswer }
            return (round, rows)
        }
    }
    struct Table: Decodable {
        let season: String
        let standingsLists: [List]
    }
    struct Content: Decodable {
        let offset: String
        let total: String
        let standingsTable: Table
    }
    let mRData: Content
}

extension String {
    fileprivate var number: Double {
        get throws {
            guard let number = Double(self), number.isFinite else { throw JolpicaClient.Failure.unexpectedAnswer }
            return number
        }
    }
}
