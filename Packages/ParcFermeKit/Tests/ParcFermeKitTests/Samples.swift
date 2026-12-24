import Foundation

@testable import ParcFermeKit

/// `2027-03-14T15:00:00Z`
func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

func zone(_ id: String) -> TimeZone { TimeZone(identifier: id)! }

extension Race {
    /// An invented race. Each time is a full time or only a date.
    static func sample(
        _ name: String = "Example Grand Prix", circuit: String = "example", zone: String? = nil, note: String? = nil,
        times: KeyValuePairs<SessionKind, String>
    ) -> Race {
        Race(
            name: name, circuitID: circuit, circuitName: "\(circuit) circuit", locality: "Town", country: "Land",
            timeZoneID: zone, note: note,
            sessions: times.map { kind, text in
                Session(kind: kind, time: Day(text).map(SessionTime.toBeConfirmed) ?? .at(date(text)))
            })
    }
}

extension Season {
    static func sample(_ races: Race...) -> Season {
        Season(year: 2030, races: races, source: .bundled(Day("2029-12-01")!))
    }
}

extension SeasonStore {
    /// The widgets' timeline without big races.
    func outlooks(from now: Date, in timeZone: TimeZone = .current, limit: Int = 20) -> [SessionOutlook] {
        upNexts(from: now, bigRaces: [], in: timeZone, limit: limit).map(\.session)
    }

    /// The complications' timeline without big races.
    func dailyOutlooks(from now: Date, in timeZone: TimeZone = .current, limit: Int = 20) -> [SessionOutlook] {
        dailyUpNexts(from: now, bigRaces: [], in: timeZone, limit: limit).map(\.session)
    }
}

/// What the API answers, in its own format.
enum Answer {
    static func races(_ year: Int, _ races: [Race], total: Int? = nil) -> Data {
        let list = races.enumerated().map { index, race in
            var item: [String: Any] = [
                "season": "\(year)", "round": "\(index + 1)", "url": "https://example.com", "raceName": race.name,
                "Circuit": [
                    "circuitId": race.circuitID, "circuitName": race.circuitName, "url": "https://example.com",
                    "Location": ["lat": "0", "long": "0", "locality": race.locality, "country": race.country],
                ],
            ]
            for session in race.sessions {
                let parts = text(of: session.time)
                if session.kind == .race {
                    item.merge(parts) { $1 }
                } else {
                    item[keys[session.kind]!] = parts
                }
            }
            return item
        }
        return json([
            "MRData": [
                "series": "f1", "limit": "100", "offset": "0", "total": "\(total ?? races.count)",
                "RaceTable": ["season": "\(year)", "Races": list],
            ]
        ])
    }

    static func cancelled(_ year: Int, _ races: [Race]) -> Data {
        json([
            "metadata": ["count": races.count],
            "data": races.map { race in
                [
                    "name": race.name, "number": 0, "is_cancelled": true, "season": ["year": year],
                    "circuit": ["name": race.circuitName],
                ]
            },
        ])
    }

    static func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject: object) }

    private static let keys: [SessionKind: String] = [
        .practice1: "FirstPractice", .practice2: "SecondPractice", .practice3: "ThirdPractice",
        .sprintQualifying: "SprintQualifying", .sprint: "Sprint", .qualifying: "Qualifying",
    ]

    private static func text(of time: SessionTime) -> [String: String] {
        switch time {
        case .at(let date):
            let parts = date.formatted(.iso8601).split(separator: "T")
            return ["date": String(parts[0]), "time": String(parts[1])]
        case .toBeConfirmed(let day): return ["date": day.description]
        }
    }
}

/// Stands in for the network: it notes each request and never sends one.
final class FakeServer: @unchecked Sendable {
    typealias Reply = @Sendable (URL) throws -> (status: Int, headers: [String: String], body: Data)

    private let lock = NSLock()
    private var sent: [URLRequest] = []
    private var current: Reply

    init(_ reply: @escaping Reply) { current = reply }

    var requests: [URLRequest] { lock.withLock { sent } }

    func reply(_ reply: @escaping Reply) { lock.withLock { current = reply } }

    var client: JolpicaClient {
        JolpicaClient(userAgent: "Example/1.0") { request in
            let reply = self.lock.withLock {
                self.sent.append(request)
                return self.current
            }
            let (status, headers, body) = try reply(request.url!)
            return (
                body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
            )
        }
    }
}

/// A folder that is removed when the test ends.
final class TemporaryFolder {
    let url = URL.temporaryDirectory.appending(path: "ParcFermeKitTests-\(UUID().uuidString)")

    deinit { try? FileManager.default.removeItem(at: url) }
}
