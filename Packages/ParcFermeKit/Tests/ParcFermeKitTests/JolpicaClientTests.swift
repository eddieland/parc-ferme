import Foundation
import Testing

@testable import ParcFermeKit

struct JolpicaClientTests {
    private let now = date("2030-01-01T00:00:00Z")
    private let sprint = Race.sample(times: [
        .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
        .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
    ])
    private let standard = Race.sample(
        "Other Grand Prix", circuit: "other",
        times: [
            .practice1: "2030-05-10T10:00:00Z", .practice2: "2030-05-10T14:00:00Z", .practice3: "2030-05-11T10:00:00Z",
            .qualifying: "2030-05-11T14:00:00Z", .race: "2030-05-12T13:00:00Z",
        ])

    private func races(_ body: Data) async throws -> [Race] {
        try await FakeServer { _ in (200, [:], body) }.client.races(year: 2030, now: now)
    }

    @Test func asksPolitely() async throws {
        let server = FakeServer { _ in (200, [:], Answer.races(2030, [])) }
        _ = try await server.client.races(year: 2030, now: now)
        #expect(server.requests.map(\.url?.absoluteString) == ["https://api.jolpi.ca/ergast/f1/2030/races/?limit=100"])
        #expect(server.requests[0].value(forHTTPHeaderField: "User-Agent") == "Example/1.0")
    }

    @Test func readsBothKindsOfWeekend() async throws {
        let races = try await races(Answer.races(2030, [sprint, standard]))
        #expect(races == [sprint, standard])
    }

    @Test func aMissingOrUnclearTimeIsToBeConfirmed() async throws {
        let missing = Race.sample(times: [.qualifying: "2030-05-04", .race: "2030-05-05"])
        #expect(try await races(Answer.races(2030, [missing])) == [missing])
        let text = try #require(String(data: Answer.races(2030, [sprint]), encoding: .utf8))
        // Without the Z it could be a local time.
        for unclear in ["13:00:00", "25:61:00Z", "13:00:00Zjunk", ""] {
            let races = try await races(Data(text.replacingOccurrences(of: "13:00:00Z", with: unclear).utf8))
            #expect(races[0].raceTime == .toBeConfirmed(Day("2030-05-05")!))
        }
    }

    @Test func rejectsAnswersThatAreNotTheWholeSeason() async throws {
        let text = try #require(String(data: Answer.races(2030, [sprint]), encoding: .utf8))
        let wrong = [
            Answer.races(2030, [sprint], total: 2),
            Answer.races(2029, [sprint]),
            Data("<html>".utf8),
            Data(text.replacingOccurrences(of: "2030-05-05", with: "soon").utf8),
        ]
        for body in wrong {
            await #expect(throws: JolpicaClient.Failure.unexpectedAnswer) { try await races(body) }
        }
    }

    @Test func readsCancelledRaces() async throws {
        let server = FakeServer { [sprint] _ in (200, [:], Answer.cancelled(2030, [sprint])) }
        let cancelled = try await server.client.cancelledRaces(year: 2030, now: now)
        #expect(cancelled == [CancelledRace(name: sprint.name, circuitName: sprint.circuitName)])
        #expect(
            server.requests[0].url?.absoluteString
                == "https://api.jolpi.ca/f1/alpha/core/rounds/?is_cancelled=true&year=2030")
        // Another year's race would say nothing about this one.
        #expect(try await server.client.cancelledRaces(year: 2031, now: now).isEmpty)
    }

    @Test(
        arguments: [
            ("120", 120), (" 7 ", 7), ("-5", 0), ("Tue, 01 Jan 2030 01:00:00 GMT", 3600),
            ("Mon, 31 Dec 2029 23:00:00 GMT", 0), ("later", nil),
        ] as [(String, TimeInterval?)])
    func readsRetryAfter(text: String, seconds: TimeInterval?) async {
        let server = FakeServer { _ in (429, ["Retry-After": text], Data()) }
        await #expect(throws: JolpicaClient.Failure.refused(status: 429, retryAfter: seconds)) {
            try await server.client.races(year: 2030, now: now)
        }
    }
}
