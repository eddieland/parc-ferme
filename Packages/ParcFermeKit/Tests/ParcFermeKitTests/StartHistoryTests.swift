import Foundation
import Testing

@testable import ParcFermeKit

private let hour: TimeInterval = 3600
private let day = 24 * hour

private func spring(
    _ race: String? = "2030-03-10T13:00:00Z", qualifying: String? = "2030-03-09T14:00:00Z",
    name: String = "Spring Grand Prix"
) -> Race {
    Race.sample(
        name, circuit: "spring",
        times: [.qualifying: qualifying ?? "2030-03-09", .race: race ?? "2030-03-10"])
}
private let autumn = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T13:00:00Z"])
private let published = [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: [spring(), autumn])]

struct StartHistoryTests {
    /// A device on the Thursday of the race week that already has the calendar from the API.
    /// `knowsTimes` is whether the calendar in the app has times too, and fills in what the API leaves out.
    private func device(
        _ now: String = "2030-03-07T08:00:00Z", _ races: [Race] = [spring(), autumn], knowsTimes: Bool = true
    ) async -> Device {
        let device = Device(now, published: knowsTimes ? published : [])
        device.serve(2030, races)
        #expect(await device.updater.refresh())
        return device
    }

    /// Lets the API answer with these races a day later, or after so long.
    private func serve(
        _ races: [Race], cancelled: [Race] = [], on device: Device, after wait: TimeInterval = day
    ) async {
        device.now += wait
        device.serve(2030, races, cancelled: cancelled)
        #expect(await device.updater.refresh())
    }

    private func moves(_ device: Device) -> [StartMove] { device.store.season(year: 2030)?.moves ?? [] }

    private func reference(_ kind: SessionKind, on device: Device) throws -> SessionReference {
        let season = try #require(device.store.season(year: 2030))
        return season.reference(to: kind, of: try #require(season.races.first))
    }

    @Test(arguments: ["2030-03-10T11:00:00Z", "2030-03-10T15:30:00Z", "2030-03-11T13:00:00Z"])
    func keepsTheOldStart(new: String) async throws {
        let device = await device()
        #expect(moves(device).isEmpty)
        await serve([spring(new), autumn], on: device)
        let race = try reference(.race, on: device)
        #expect(
            moves(device) == [
                StartMove(session: race, from: .at(date("2030-03-10T13:00:00Z")), noticed: device.now)
            ])
        #expect(device.store.season(year: 2030)?.startState(of: race) == .at(date(new)))
    }

    @Test func keepsEveryStepOfTwoMoves() async {
        let device = await device()
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device)
        await serve([spring("2030-03-10T12:00:00Z"), autumn], on: device)
        #expect(moves(device).map(\.from) == [.at(date("2030-03-10T13:00:00Z")), .at(date("2030-03-10T11:00:00Z"))])
        // An answer without news changes nothing.
        await serve([spring("2030-03-10T12:00:00Z"), autumn], on: device, after: 2 * hour)
        #expect(moves(device).count == 2)
    }

    @Test func forgetsAMoveAfterAWeek() async {
        let device = await device("2030-02-20T08:00:00Z")
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device)
        let noticed = device.now
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device, after: 6 * day)
        #expect(moves(device).map(\.noticed) == [noticed])
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device, after: day)
        #expect(moves(device).isEmpty)
    }

    /// The race goes first and is found among the cancelled ones with a second request, or only a day later.
    @Test(arguments: [false, true])
    func notesACancelledRace(late: Bool) async throws {
        let device = await device()
        if late {
            await serve([autumn], on: device)
            #expect(moves(device).isEmpty)
        }
        await serve([autumn], cancelled: [spring()], on: device)
        #expect(
            Set(moves(device)) == [
                StartMove(
                    session: try reference(.race, on: device), from: .at(date("2030-03-10T13:00:00Z")),
                    noticed: device.now),
                StartMove(
                    session: try reference(.qualifying, on: device), from: .at(date("2030-03-09T14:00:00Z")),
                    noticed: device.now),
            ])
        #expect(device.store.season(year: 2030)?.startState(of: try reference(.race, on: device)) == .cancelled)

        // It is held after all.
        await serve([spring(), autumn], on: device, after: 6 * hour)
        #expect(moves(device).filter { $0.from == .cancelled }.count == 2)
    }

    @Test func notesASessionThatIsDroppedAndComesBack() async throws {
        let device = await device(knowsTimes: false)
        let raceOnly = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10T13:00:00Z"])
        await serve([raceOnly, autumn], on: device, after: 6 * hour)
        let qualifying = try reference(.qualifying, on: device)
        #expect(moves(device).map(\.session) == [qualifying])
        #expect(device.store.season(year: 2030)?.startState(of: qualifying) == .dropped)
        await serve([spring(), autumn], on: device, after: 6 * hour)
        #expect(moves(device).map(\.from) == [.at(date("2030-03-09T14:00:00Z")), .dropped])
    }

    @Test func theFirstTimeIsNotAMove() async {
        let device = await device("2030-03-04T08:00:00Z", [spring(nil), autumn], knowsTimes: false)
        await serve([spring("2030-03-10T12:00:00Z"), autumn], on: device)
        #expect(moves(device).isEmpty)
        // But one that was taken back and comes again is.
        await serve([spring(nil), autumn], on: device)
        await serve([spring("2030-03-10T15:00:00Z"), autumn], on: device)
        #expect(moves(device).map(\.from) == [.at(date("2030-03-10T12:00:00Z")), .timeUnknown(Day("2030-03-10")!)])
    }

    @Test func followsARaceToItsNewName() async throws {
        let device = await device()
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device)
        await serve([spring("2030-03-10T11:00:00Z", name: "Spring Grand Prix in Example"), autumn], on: device)
        #expect(moves(device).map(\.session) == [try reference(.race, on: device)])
    }

    /// The calendar in the app and the first list from the API can disagree everywhere.
    @Test func theFirstListIsNoCrowdOfMoves() async throws {
        let early = Device("2030-01-10T08:00:00Z", published: published)
        early.serve(2030, [spring("2030-03-10T15:00:00Z", qualifying: "2030-03-09T16:00:00Z"), autumn])
        #expect(await early.updater.refresh())
        #expect(moves(early).isEmpty)

        // In the race week someone may rely on what the app has said until now.
        let late = Device("2030-03-07T08:00:00Z", published: published)
        let other = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T15:00:00Z"])
        late.serve(2030, [spring("2030-03-10T15:00:00Z"), other])
        #expect(await late.updater.refresh())
        #expect(moves(late).map(\.session) == [try reference(.race, on: late)])
    }

    /// It can come in steps: first the races alone, then the weekends, and a race that was missing.
    @Test func aListThatGrowsIsNoCrowdOfMoves() async {
        let device = Device("2030-01-10T08:00:00Z", published: published)
        device.serve(2030, [Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10"])])
        #expect(await device.updater.refresh())
        let other = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T15:00:00Z"])
        await serve([spring("2030-03-10T15:00:00Z", qualifying: "2030-03-09T16:00:00Z"), other], on: device)
        #expect(moves(device).isEmpty)
    }

    @Test func aSecondRaceAtACircuitIsNoMove() async {
        let device = await device()
        let night = Race.sample(
            "Night Grand Prix", circuit: "spring",
            times: [.qualifying: "2030-03-16T18:00:00Z", .race: "2030-03-17T18:00:00Z"])
        await serve([spring(), night, autumn], on: device)
        #expect(moves(device).isEmpty)
    }

    /// The time in the app is older than the one that the API takes back.
    @Test func aTimeThatIsTakenBackIsUnknown() async throws {
        let device = await device()
        await serve([spring("2030-03-10T15:00:00Z"), autumn], on: device, after: 6 * hour)
        await serve([spring(nil), autumn], on: device, after: 6 * hour)
        let race = try reference(.race, on: device)
        for _ in 0..<2 {
            #expect(device.store.season(year: 2030)?.startState(of: race) == .timeUnknown(Day("2030-03-10")!))
            #expect(moves(device).last?.from == .at(date("2030-03-10T15:00:00Z")))
            await serve([spring(nil), autumn], on: device, after: 6 * hour)
        }
        // Nor does the rest of the weekend come back from the calendar in the app.
        let raceOnly = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10"])
        await serve([raceOnly, autumn], on: device, after: 6 * hour)
        await serve([raceOnly, autumn], on: device, after: 6 * hour)
        #expect(device.store.season(year: 2030)?.startState(of: try reference(.qualifying, on: device)) == .dropped)
    }

    /// The new time comes days after the old one was taken back. The old one is shown for a week from then.
    @Test func theOldStartStaysAWeekAfterTheLatestMove() async throws {
        let device = await device("2030-03-01T08:00:00Z")
        await serve([spring(nil), autumn], on: device, after: 24 * hour)
        await serve([spring("2030-03-10T17:00:00Z"), autumn], on: device, after: 6 * 24 * hour)
        let noticed = device.now
        await serve([spring("2030-03-10T17:00:00Z"), autumn], on: device, after: 30 * hour)
        #expect(moves(device).map(\.from) == [.at(date("2030-03-10T13:00:00Z")), .timeUnknown(Day("2030-03-10")!)])
        let race = try #require(device.store.season(year: 2030)?.races.first?.sessions.last)
        #expect(race.earlier == EarlierStart(start: date("2030-03-10T13:00:00Z"), until: noticed + 7 * 24 * hour))
    }

    /// An API that cannot decide does not fill the device: before the last week, one time for each session is enough.
    @Test func onlyTheLastWeekIsKeptWhole() async {
        let device = await device("2030-02-01T08:00:00Z")
        for time in (0..<8).map({ "2030-03-10T\($0 + 14):00:00Z" }) {
            await serve([spring(time), autumn], on: device, after: 3 * 24 * hour)
        }
        #expect(
            moves(device).map(\.from) == [17, 18, 19, 20].map { .at(date("2030-03-10T\($0):00:00Z")) })
    }

    @Test func anotherDayIsAMoveAlsoWithoutATime() async {
        let device = await device("2030-03-04T08:00:00Z", [spring(nil), autumn], knowsTimes: false)
        let monday = Race.sample(
            "Spring Grand Prix", circuit: "spring", times: [.qualifying: "2030-03-09T14:00:00Z", .race: "2030-03-11"])
        await serve([monday, autumn], on: device)
        #expect(moves(device).map(\.from) == [.timeUnknown(Day("2030-03-10")!)])
    }

    /// The list of cancelled races can leave one out for a moment. Only the calendar itself brings a race back.
    @Test func anUnsteadyFlagIsOneMove() async {
        let device = await device()
        await serve([autumn], cancelled: [spring()], on: device)
        let first = moves(device)
        #expect(first.count == 2)
        await serve([autumn], on: device, after: 12 * hour)
        await serve([autumn], cancelled: [spring()], on: device, after: 6 * hour)
        #expect(moves(device) == first)
        // Held after all, also if the flag goes first.
        await serve([autumn], on: device, after: 12 * hour)
        await serve([spring(), autumn], on: device, after: hour)
        #expect(moves(device).dropFirst(2).map(\.from) == [.cancelled, .cancelled])
    }

    @Test func withoutANetworkNothingIsNoted() async {
        let device = await device()
        let record = device.store.record(year: 2030)
        device.server.reply { _ in throw URLError(.notConnectedToInternet) }
        device.now += day
        #expect(await device.updater.refresh() == false)
        #expect(device.store.record(year: 2030) == record)
    }

    /// The file of the version before this one has no moves. It must not send anyone back to the calendar in the app.
    @Test func readsAFileWithoutMoves() async throws {
        let device = await device()
        let data = try Data(contentsOf: device.folder.url.appending(path: "season-2030.json"))
        var file = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(file.removeValue(forKey: "moves") != nil)
        let old = try #require(String(bytes: JSONSerialization.data(withJSONObject: file), encoding: .utf8))
        try device.write(old, to: "season-2030.json")
        #expect(device.store.season(year: 2030)?.source == .api(device.now))
        // Nor does a move that this version cannot read.
        file["moves"] = [["from": "elsewhere"]]
        let newer = try #require(String(bytes: JSONSerialization.data(withJSONObject: file), encoding: .utf8))
        try device.write(newer, to: "season-2030.json")
        #expect(device.store.season(year: 2030)?.source == .api(device.now))
        await serve([spring("2030-03-10T11:00:00Z"), autumn], on: device)
        #expect(moves(device).count == 1)
    }

    @Test func onlyTheNextSevenDaysAreNear() {
        let now = date("2030-03-03T12:00:00Z")
        let near = StartState.at(now + 6 * day)
        let far = StartState.at(now + 8 * day)
        let past = StartState.at(now - hour)
        #expect(StartMove.isNear(near, .cancelled, at: now))
        #expect(StartMove.isNear(far, near, at: now))
        #expect(StartMove.isNear(past, near, at: now))
        #expect(StartMove.isNear(near, past, at: now))
        #expect(!StartMove.isNear(far, far, at: now))
        #expect(!StartMove.isNear(past, .cancelled, at: now))
        #expect(!StartMove.isNear(.dropped, nil, at: now))
    }
}
