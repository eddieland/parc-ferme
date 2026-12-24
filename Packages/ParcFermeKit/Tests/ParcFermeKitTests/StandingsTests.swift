import Foundation
import Testing

@testable import ParcFermeKit

extension Answer {
    static func recorded(_ name: String) -> Data {
        try! Data(contentsOf: Bundle.module.url(forResource: name, withExtension: "json")!)
    }

    /// Invented drivers, each with a team of the same name, in the order of their points. None for no result yet.
    static func standings(_ url: URL, round: Int, _ points: KeyValuePairs<String, String>) -> Data {
        let rows = points.enumerated().map { index, row in
            let team = ["constructorId": row.key.lowercased(), "name": "\(row.key) F1 Team"]
            let place = ["position": "\(index + 1)", "positionText": "\(index + 1)", "points": row.value, "wins": "0"]
            let driver: [String: Any] = [
                "Driver": ["driverId": row.key.lowercased(), "givenName": "Alex", "familyName": row.key],
                "Constructors": [team],
            ]
            let isDrivers = url.path().contains("driverstandings")
            return (isDrivers ? driver : ["Constructor": team]).merging(place) { $1 }
        }
        let key = url.path().contains("driverstandings") ? "DriverStandings" : "ConstructorStandings"
        let year = url.pathComponents[3]
        let lists = rows.isEmpty ? [] : [["season": year, "round": "\(round)", key: rows] as [String: Any]]
        return json([
            "MRData": [
                "offset": "0", "total": "\(rows.count)", "StandingsTable": ["season": year, "StandingsLists": lists],
            ]
        ])
    }
}

private let now = date("2030-01-01T00:00:00Z")

/// Reads what the API really answered.
struct JolpicaStandingsTests {
    private let recorded = FakeServer { url in
        (200, [:], Answer.recorded("\(url.path().contains("driver") ? "drivers" : "constructors")-2026"))
    }

    @Test func asksForOneSeason() async throws {
        _ = try await recorded.client.driverStandings(year: 2026, now: now)
        _ = try await recorded.client.constructorStandings(year: 2026, now: now)
        #expect(
            recorded.requests.map(\.url?.absoluteString) == [
                "https://api.jolpi.ca/ergast/f1/2026/driverstandings/?limit=100",
                "https://api.jolpi.ca/ergast/f1/2026/constructorstandings/?limit=100",
            ])
        #expect(recorded.requests.allSatisfy { $0.value(forHTTPHeaderField: "User-Agent") == "Example/1.0" })
    }

    @Test func readsDrivers() async throws {
        let (round, rows) = try #require(try await recorded.client.driverStandings(year: 2026, now: now))
        #expect(round == 23)
        #expect(rows.map(\.code) == ["ANT", "VER", "LAW", "OCO", "ALO", "PER", "CAM"])
        #expect(rows.map(\.position) == [1, 2, 9, 17, 18, 24, 25])
        #expect(rows.map(\.points) == [442, 341, 91, 7, 7, 0, 0])
        // Changed teams and went back, which this answer does not say.
        #expect(rows[2].teams.map(\.id) == ["rb", "red_bull"])
        #expect(rows[5].familyName == "Pérez")
    }

    @Test func readsConstructors() async throws {
        let (round, rows) = try #require(try await recorded.client.constructorStandings(year: 2026, now: now))
        #expect(round == 23)
        #expect(rows.map(\.team.name) == ["Mercedes", "Ferrari", "RB F1 Team", "Aston Martin", "Cadillac F1 Team"])
        #expect(rows.map(\.points) == [736, 545, 116, 7, 0])
    }

    @Test func aSeasonWithoutAResultIsNoTable() async throws {
        let server = FakeServer { _ in (200, [:], Answer.recorded("drivers-2027")) }
        #expect(try await server.client.driverStandings(year: 2027, now: now) == nil)
    }

    @Test func rejectsAnswersThatAreNotTheWholeTable() async throws {
        let text = try #require(String(data: Answer.recorded("drivers-2026"), encoding: .utf8))
        let wrong = [
            text.replacingOccurrences(of: "\"total\": \"7\"", with: "\"total\": \"40\""),
            text.replacingOccurrences(of: "\"points\": \"442\"", with: "\"points\": \"many\""),
            text.replacingOccurrences(of: "\"round\": \"23\"", with: "\"round\": \"last\""),
            text.replacingOccurrences(of: "\"season\": \"2026\"", with: "\"season\": \"2025\""),
            "<html>",
        ]
        for body in wrong {
            let server = FakeServer { _ in (200, [:], Data(body.utf8)) }
            await #expect(throws: JolpicaClient.Failure.unexpectedAnswer) {
                try await server.client.driverStandings(year: 2026, now: now)
            }
        }
    }
}

private let hour: TimeInterval = 3600
private let day = 24 * hour

/// A Sprint weekend, a cancelled race and the last one.
private let first = Race.sample(
    "First Grand Prix", circuit: "first", times: [.sprint: "2030-03-09T10:00:00Z", .race: "2030-03-10T10:00:00Z"])
private let second = Race.sample("Second Grand Prix", circuit: "second", times: [.race: "2030-06-09T10:00:00Z"])
private let last = Race.sample("Last Grand Prix", circuit: "last", times: [.race: "2030-12-08T10:00:00Z"])
private let published = [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: [first, second, last])]

/// When the standings are asked for, and which ones are shown.
struct StandingsUpdaterTests {
    private func device(_ now: String) -> Device { Device(now, published: published, showsResults: true) }

    private func serve(_ device: Device, _ tables: [Int: (round: Int, points: KeyValuePairs<String, String>)]) {
        device.server.reply { url in
            let table = tables[Int(url.pathComponents[3])!]
            return (200, [:], Answer.standings(url, round: table?.round ?? 0, table?.points ?? [:]))
        }
    }

    private func label(_ device: Device) -> String? {
        guard let label = device.store.standings(.drivers, at: device.now).label else { return nil }
        return "\(label.year) \(label.isFinal ? "final" : "round \(label.round)")"
    }

    /// Asks every hour, as an app that is opened all the time would. Returns the hours at which requests were sent.
    private func hoursWithRequests(_ device: Device, for hours: Int) async -> [Int] {
        var result: [Int] = []
        for passed in 0..<hours {
            let count = device.server.requests.count
            await device.updater.refresh(.standings)
            if device.server.requests.count > count { result.append(passed) }
            device.now += hour
        }
        return result
    }

    @Test func saysWhenNothingWasEverFetched() async {
        let device = device("2030-01-01T00:00:00Z")
        #expect(await device.updater.refresh(.standings) == false)
        let outlook = device.store.standings(.constructors, at: device.now, favourite: "one")
        #expect(outlook.label == nil)
        #expect(outlook.rows.isEmpty)
        // Offline does not count.
        serve(device, [2029: (23, ["One": "10"])])
        #expect(await device.updater.refresh(.standings))
        #expect(label(device) == "2029 final")
    }

    @Test func asksOnceBeforeTheSeasonAndThenNotUntilAResult() async {
        let device = device("2030-01-01T00:00:00Z")
        serve(device, [2029: (23, ["One": "10"])])
        #expect(await hoursWithRequests(device, for: 24 * 67 + 11) == [0])
        #expect(device.server.requests.count == 2)
        #expect(device.server.requests.allSatisfy { $0.url!.path().contains("/2029/") })
        #expect(label(device) == "2029 final")
    }

    @Test func switchesAfterTheFirstResultWhichIsASprint() async {
        let device = device("2030-01-01T00:00:00Z")
        serve(device, [2029: (23, ["One": "10"])])
        await device.updater.refresh(.standings)

        // The Sprint is over, but the API has no result yet: the old table stays, with its label.
        device.now = date("2030-03-09T11:45:00Z")
        #expect(await device.updater.refresh(.standings) == false)
        #expect(device.server.requests.last?.url?.path().contains("/2030/") == true)
        #expect(label(device) == "2029 final")

        serve(device, [2030: (1, ["Two": "8"])])
        device.now += 3 * hour
        #expect(await device.updater.refresh(.standings))
        #expect(label(device) == "2030 round 1")
        #expect(device.store.standings(.drivers, at: device.now).rows.map(\.name) == ["Two"])
    }

    @Test func asksUntilTheResultIsThereAndOnceMoreTwoDaysLater() async {
        let device = device("2030-06-08T13:00:00Z")
        serve(device, [2030: (1, ["One": "33"])])
        await device.updater.refresh(.standings)
        // From an hour after the race's usual end, every three hours.
        device.now = date("2030-06-09T12:00:00Z")
        #expect(await hoursWithRequests(device, for: 6) == [1, 4])
        serve(device, [2030: (2, ["One": "58"])])
        #expect(await hoursWithRequests(device, for: 24 * 30) == [1, 42])
        #expect(label(device) == "2030 round 2")
    }

    @Test func givesUpOnAResultThatDoesNotCome() async {
        let device = device("2030-06-08T13:00:00Z")
        serve(device, [2030: (1, ["One": "33"])])
        await device.updater.refresh(.standings)
        let before = device.server.requests.count
        device.now = date("2030-06-09T12:00:00Z")
        // Every three hours for a day, then every twelve, and for the last time when four days have passed.
        let hours = await hoursWithRequests(device, for: 24 * 30)
        #expect(hours.count == 15)
        #expect(hours.last! >= 24 * 4 && hours.last! < 24 * 4 + 12)
        // While nothing changes the drivers' table is enough to know.
        #expect(device.server.requests.count == before + 15)
    }

    /// The API counts it as round 2 although it was the third in the list.
    @Test func roundsLeaveOutCancelledRaces() async {
        let device = device("2030-12-01T00:00:00Z")
        device.server.reply { url in
            let isCancelledList = url.path().contains("alpha")
            return (200, [:], isCancelledList ? Answer.cancelled(2030, [second]) : Answer.races(2030, [first, last]))
        }
        await device.updater.refresh()
        device.now = date("2030-11-01T00:00:00Z")
        let seasons = device.store.seasons(around: device.now)
        #expect(seasons.seasons.flatMap(\.scoringSessions).map(\.round).suffix(1) == [2])
    }

    @Test func isFinalOnlyWithTheLastResult() async {
        let device = device("2030-12-08T11:30:00Z")
        serve(device, [2030: (2, ["One": "58"])])
        await device.updater.refresh(.standings)
        #expect(label(device) == "2030 round 2")
        // Over, but its result is missing.
        device.now = date("2030-12-08T13:00:00Z")
        await device.updater.refresh(.standings)
        #expect(label(device) == "2030 round 2")
        serve(device, [2030: (3, ["One": "83"])])
        device.now += 6 * hour
        await device.updater.refresh(.standings)
        #expect(label(device) == "2030 final")
        // Until the next season has a result, also in the new year.
        device.now = date("2031-02-01T00:00:00Z")
        #expect(label(device) == "2030 final")
    }

    @Test func oldStandingsAreNotFinalUntilTheApiWasAskedAgain() async {
        let device = device("2030-06-12T00:00:00Z")
        serve(device, [2030: (2, ["One": "58"])])
        await device.updater.refresh(.standings)
        // Offline for the last race and long after it.
        device.now = date("2030-12-20T00:00:00Z")
        #expect(label(device) == "2030 round 2")
        await device.updater.refresh(.standings)
        #expect(label(device) == "2030 final")
    }

    @Test func looksAgainSoonAfterASprintWeekend() async {
        let device = device("2030-03-10T13:00:00Z")
        serve(device, [2030: (1, ["One": "8"])])
        await device.updater.refresh(.standings)
        // That was the Sprint's result alone. The race's comes later, and is also round 1.
        serve(device, [2030: (1, ["One": "33"])])
        #expect(await hoursWithRequests(device, for: 24 * 30) == [11, 47])
        #expect(device.store.standings(.drivers, at: device.now).rows.first?.points == 33)
    }

    /// On a new device just after the first race, the API has nothing for this season yet.
    @Test func aNewDeviceShowsTheLastSeasonUntilThen() async {
        let device = device("2030-03-09T12:00:00Z")
        serve(device, [2029: (23, ["One": "10"])])
        #expect(await device.updater.refresh(.standings))
        #expect(label(device) == "2029 final")
    }

    @Test func aRefusalHoldsForTheCalendarToo() async {
        let device = device("2030-01-01T00:00:00Z")
        device.server.reply { _ in (429, ["Retry-After": "90000"], Data()) }
        await device.updater.refresh(.standings)
        device.now += 25 * hour - 1
        await device.updater.refresh()
        await device.updater.refresh(.standings)
        #expect(device.server.requests.count == 1)
        device.now += 1
        await device.updater.refresh()
        #expect(device.server.requests.count == 2)
    }

    @Test func oneTableAloneIsNotSaved() async {
        let device = device("2030-01-01T00:00:00Z")
        device.server.reply { url in
            guard url.path().contains("driver") else { throw URLError(.timedOut) }
            return (200, [:], Answer.standings(url, round: 23, ["One": "10"]))
        }
        #expect(await device.updater.refresh(.standings) == false)
        #expect(label(device) == nil)
    }

    @Test(arguments: ["", "{", "{\"version\":1}"])
    func ignoresADamagedFile(text: String) async throws {
        let device = device("2030-01-01T00:00:00Z")
        try device.write(text, to: "standings-2029.json")
        #expect(label(device) == nil)
        serve(device, [2029: (23, ["One": "10"])])
        #expect(await device.updater.refresh(.standings))
        #expect(label(device) == "2029 final")
    }

    @Test func theWidgetComesBackWhenAResultIsDue() async {
        let device = device("2030-06-01T00:00:00Z")
        serve(device, [2030: (1, ["One": "33"])])
        await device.updater.refresh(.standings)
        // A week at most, for a calendar that changes.
        #expect(device.store.nextStandingsFetch(after: device.now) == device.now + 7 * day)
        device.now += 7 * day
        #expect(device.store.nextStandingsFetch(after: device.now) == date("2030-06-09T13:00:00Z"))
        device.now = date("2030-06-09T13:00:00Z")
        await device.updater.refresh(.standings)
        #expect(device.store.nextStandingsFetch(after: device.now) == device.now + 3 * hour)
        serve(device, [2030: (2, ["One": "58"])])
        device.now += 3 * hour
        await device.updater.refresh(.standings)
        #expect(device.store.nextStandingsFetch(after: device.now) == date("2030-06-11T12:00:00Z"))
    }
}

struct StandingsOutlookTests {
    private let folder = TemporaryFolder()

    /// Saves invented standings: each driver has a name, points and teams.
    private func store(_ years: [Int: [(String, Double, [String])]]) -> SeasonStore {
        let store = SeasonStore(folder: folder.url, published: published)
        #expect(throws: Never.self) { try store.setShowsResults(true) }
        for (year, drivers) in years {
            #expect(store.startAttempt(SeasonStore.Attempt(date: now, wait: 0), for: .standings))
            let rows = drivers.enumerated().map { index, driver in
                DriverStanding(
                    id: driver.0.lowercased(), code: index == 0 ? "ONE" : nil, givenName: "Alex",
                    familyName: driver.0, position: index + 1, points: driver.1,
                    teams: driver.2.map { Team(id: $0.lowercased(), name: $0) })
            }
            let teams = [TeamStanding(team: Team(id: "long", name: "Long F1 Team"), position: 1, points: 1)]
            let standings = Standings(year: year, round: 1, drivers: rows, constructors: teams)
            #expect(store.save(.updated(nil, standings, at: now), from: now))
        }
        return store
    }

    private let ten = (1...10).map { ("Driver\($0)", Double(200 - $0 * 10), ["Team"]) }

    @Test(
        arguments: [
            (nil, 4, [1, 2, 3, 4]), ("driver3", 4, [1, 2, 3, 4]), ("driver4", 4, [1, 2, 3, 4]),
            ("driver5", 4, [1, 2, 3, 5]), ("driver10", 4, [1, 2, 3, 10]), ("driver10", 1, [10]),
            ("driver10", 2, [1, 10]), ("driver10", 12, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
        ] as [(String?, Int, [Int])])
    func theFavouriteAlwaysShows(favourite: String?, limit: Int, positions: [Int]) {
        let outlook = store([2029: ten]).standings(.drivers, at: now, favourite: favourite)
        let rows = outlook.rows(limit: limit)
        #expect(rows.map(\.position) == positions)
        #expect(rows.filter(\.isFavourite).map(\.id) == [favourite].compactMap(\.self))
    }

    /// The gallery has to show what the widget looks like, but not as a season's results, and never instead of them.
    @Test(arguments: [Championship.drivers, .constructors])
    func thePreviewIsNeverEmpty(championship: Championship) {
        let preview = store([:]).standings(championship, at: now, isPreview: true)
        #expect(preview.label.map { String(localized: $0.text) } == "Example")
        #expect(preview.rows.count == (championship == .drivers ? 22 : 11))
        #expect(preview.rows.first?.position == 1)
        let real = store([2029: ten])
        #expect(real.standings(championship, at: now, isPreview: true) == real.standings(championship, at: now))
    }

    @Test func aFavouriteWithoutAResultThisSeasonShowsWithoutPoints() throws {
        let store = store([2029: ten, 2030: Array(ten.prefix(6))])
        let later = date("2030-03-11T00:00:00Z")
        let row = try #require(store.standings(.drivers, at: later, favourite: "driver9").rows(limit: 3).last)
        #expect(row.name == "Driver9")
        #expect(row.position == nil && row.points == nil)
        // Last year's team may not be this year's.
        #expect(row.teams.isEmpty)
        // And it can still be chosen, after those of this season.
        #expect(store.standingsChoices(.drivers, at: later).map(\.id).suffix(1) == ["driver10"])
        #expect(store.standingsChoices(.drivers, at: later).count == 10)
    }

    @Test func anUnknownFavouriteChangesNothing() {
        let store = store([2029: ten])
        #expect(
            store.standings(.drivers, at: now, favourite: "nobody").rows == store.standings(.drivers, at: now).rows)
    }

    @Test func aTieKeepsTheOrderOfTheApi() {
        let store = store([2029: [("One", 25.5, ["A"]), ("Two", 25.5, ["B"]), ("Three", 7, ["A", "B"])]])
        let rows = store.standings(.drivers, at: now).rows
        #expect(rows.map(\.position) == [1, 2, 3])
        #expect(rows.map(\.gap) == [0, 0, 18.5])
        #expect(rows[0].gapText == nil)
        #expect(rows[1].gapText != nil)
    }

    @Test func namesWhatItCan() {
        let rows = store([2029: [("One", 9, ["A F1 Team"]), ("Two", 4, ["A F1 Team", "B"])]])
            .standings(.drivers, at: now).rows
        #expect(rows.map(\.code) == ["ONE", "Two"])
        #expect(rows.map(\.teamText) == ["A", "A, B"])
        #expect(Team(id: "x", name: "F1 Team").shortName == "F1 Team")
        let team = store([2029: [("One", 9, ["Red Bull"])]]).standings(.constructors, at: now).rows
        #expect(team.map(\.plates.count) == [1])
    }

    @Test(arguments: Championship.allCases)
    func aLinkNamesItsTable(championship: Championship) {
        #expect(Championship(link: championship.link) == championship)
        #expect(Race.id(in: championship.link) == nil)
        #expect(Championship(link: first.link) == nil)
    }
}
