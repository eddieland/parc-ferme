import Foundation

/// Reads a season's races and standings from the Jolpica API (https://github.com/jolpica/jolpica-f1).
///
/// It sends a request each time it is asked. `SeasonUpdater` decides when that is allowed.
public struct JolpicaClient: Sendable {
    /// Sends a request. Tests pass their own, so that they never use the network.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    enum Failure: Error, Equatable {
        /// The server refused. `retryAfter` is in seconds, if it said how long to wait.
        case refused(status: Int, retryAfter: TimeInterval?)
        /// The answer is not what was asked for, or only a part of it.
        case unexpectedAnswer
    }

    private let userAgent: String
    private let transport: Transport

    public init(userAgent: String, transport: @escaping Transport = Self.network) {
        self.userAgent = userAgent
        self.transport = transport
    }

    public static let network = network(timeout: 20)

    /// Waits this many seconds for each answer.
    public static func network(timeout: TimeInterval) -> Transport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: configuration)
        return { try await session.data(for: $0) }
    }

    /// Every race the API lists for the season: none if it does not have the season yet.
    ///
    /// The list leaves out cancelled races without saying so.
    func races(year: Int, now: Date) async throws -> [Race] {
        let data = try await get("ergast/f1/\(year)/races/", ["limit": "100"], now: now)
        guard let content = (try? Self.decoder.decode(RacesAnswer.self, from: data))?.mRData,
            content.raceTable.season == String(year), content.offset == "0",
            content.total == String(content.raceTable.races.count)
        else { throw Failure.unexpectedAnswer }
        return try content.raceTable.races.map { try $0.race() }
    }

    /// The races of the season that the API marks as cancelled. This part of the API is an alpha version.
    func cancelledRaces(year: Int, now: Date) async throws -> [CancelledRace] {
        let data = try await get("f1/alpha/core/rounds/", ["year": String(year), "is_cancelled": "true"], now: now)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let answer = try? decoder.decode(RoundsAnswer.self, from: data) else {
            throw Failure.unexpectedAnswer
        }
        return answer.data.filter { $0.isCancelled && $0.season.year == year }.map { round in
            CancelledRace(name: round.name, circuitName: round.circuit.name)
        }
    }

    /// For the part of the API that has names such as "MRData" and "RaceTable", which start with a capital letter.
    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .custom { path in
            guard let key = path.last else { preconditionFailure("The decoder asked for a key without a name") }
            return AnswerKey(lowercasingFirstLetterOf: key)
        }
        return decoder
    }

    private static let server: URL = {
        guard let url = URL(string: "https://api.jolpi.ca") else { preconditionFailure("The API's address is wrong") }
        return url
    }()

    func get(_ path: String, _ query: [String: String], now: Date) async throws -> Data {
        let url = Self.server.appending(path: path)
            .appending(queryItems: query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await transport(request)
        guard let response = response as? HTTPURLResponse else { throw Failure.unexpectedAnswer }
        guard response.statusCode == 200 else {
            let wait = response.value(forHTTPHeaderField: "Retry-After").flatMap { text in
                Self.seconds(retryAfter: text, now: now)
            }
            throw Failure.refused(status: response.statusCode, retryAfter: wait)
        }
        return data
    }

    /// The header holds either a number of seconds or a date.
    static func seconds(retryAfter text: String, now: Date) -> TimeInterval? {
        let text = text.trimmingCharacters(in: .whitespaces)
        if let seconds = Int(text) { return TimeInterval(max(0, seconds)) }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = .gmt
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return format.date(from: text).map { max(0, $0.timeIntervalSince(now)) }
    }
}

// The API's own fields. Its numbers are text.

private struct RacesAnswer: Decodable {
    struct Table: Decodable {
        let season: String
        let races: [ListedRace]
    }
    struct Content: Decodable {
        let offset: String
        let total: String
        let raceTable: Table
    }
    let mRData: Content
}

private struct ListedRace: Decodable {
    struct Venue: Decodable {
        struct Location: Decodable {
            let locality: String
            let country: String
        }
        let circuitId: String
        let circuitName: String
        let location: Location
    }
    struct Time: Decodable {
        let date: String
        let time: String?
    }

    let raceName: String
    let circuit: Venue
    let date: String
    let time: String?
    let firstPractice: Time?
    let secondPractice: Time?
    let thirdPractice: Time?
    let sprintQualifying: Time?
    let sprint: Time?
    let qualifying: Time?

    func race() throws -> Race {
        let times: [(SessionKind, Time?)] = [
            (.practice1, firstPractice), (.practice2, secondPractice), (.sprintQualifying, sprintQualifying),
            (.practice3, thirdPractice), (.sprint, sprint), (.qualifying, qualifying),
            (.race, Time(date: date, time: time)),
        ]
        let sessions = try times.compactMap { kind, time in
            try time.map { Session(kind: kind, time: try $0.sessionTime()) }
        }
        return Race(
            name: raceName, circuitID: circuit.circuitId, circuitName: circuit.circuitName,
            locality: circuit.location.locality, country: circuit.location.country, sessions: sessions)
    }
}

extension ListedRace.Time {
    /// A time that is missing or cannot be read is to be confirmed. A date that cannot be read is an error.
    fileprivate func sessionTime() throws -> SessionTime {
        guard let day = Day(date) else { throw JolpicaClient.Failure.unexpectedAnswer }
        if let time, time.wholeMatch(of: /([01]\d|2[0-3]):[0-5]\d:[0-5]\dZ/) != nil,
            let start = try? Date("\(date)T\(time)", strategy: .iso8601)
        {
            return .at(start)
        }
        return .toBeConfirmed(day)
    }
}

private struct RoundsAnswer: Decodable {
    struct Round: Decodable {
        struct Circuit: Decodable { let name: String }
        struct Season: Decodable { let year: Int }
        let name: String
        let isCancelled: Bool
        let circuit: Circuit
        let season: Season
    }
    let data: [Round]
}

private struct AnswerKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(lowercasingFirstLetterOf key: any CodingKey) {
        stringValue = key.stringValue.prefix(1).lowercased() + key.stringValue.dropFirst()
        intValue = key.intValue
    }

    init(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }
}
