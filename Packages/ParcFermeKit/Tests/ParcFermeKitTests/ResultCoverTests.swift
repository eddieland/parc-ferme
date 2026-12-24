import Foundation
import Testing

@testable import ParcFermeKit

private let first = Race.sample("First Grand Prix", circuit: "first", times: [.race: "2030-03-10T10:00:00Z"])
private let weekend = Race.sample(
    "Second Grand Prix", circuit: "second", times: [.sprint: "2030-05-04T10:00:00Z", .race: "2030-05-05T10:00:00Z"])
private let third = Race.sample("Third Grand Prix", circuit: "third", times: [.race: "2030-05-12T10:00:00Z"])
private let last = Race.sample("Last Grand Prix", circuit: "last", times: [.race: "2030-12-08T10:00:00Z"])

private typealias Points = KeyValuePairs<String, String>
private let lastYear: Points = ["Old": "400", "One": "300"]
private let afterFirst: Points = ["One": "25", "Two": "18", "Three": "15"]
private let afterSprint: Points = ["One": "30", "Two": "26", "Three": "15"]
private let afterSecond: Points = ["Two": "51", "One": "48", "Three": "15", "Newcomer": "4"]
private let afterThird: Points = ["Three": "52", "Two": "51", "One": "48", "Newcomer": "4"]

/// Everything about the standings that the app, a widget, a complication, VoiceOver and a widget's settings can show:
/// they have no other source.
private struct Shown: Equatable {
    var tables: [StandingsOutlook] = []
    var choices: [[StandingsChoice]] = []

    init(_ device: Device, favourite: String? = "three") {
        for championship in Championship.allCases {
            for isPreview in [false, true] {
                tables.append(
                    device.store.standings(championship, at: device.now, favourite: favourite, isPreview: isPreview))
            }
            choices.append(device.store.standingsChoices(championship, at: device.now))
        }
    }

    var label: String? { tables[0].label.map { String(localized: $0.text) } }
    var names: [String] { tables[0].rows.map(\.name) }
    var cover: StandingsOutlook.Cover? { tables[0].cover }
    var title: String? { cover.map { String(localized: $0.title) } }

    /// Without the time of day, and without the cover, which only says what it covers.
    func looksLike(_ other: Self) -> Bool {
        func plain(_ shown: Self) -> [StandingsOutlook] {
            shown.tables.map { table in
                StandingsOutlook(
                    now: .distantPast, championship: table.championship, label: table.label,
                    fetchedAt: table.fetchedAt, rows: table.rows)
            }
        }
        return plain(self) == plain(other) && choices == other.choices
    }
}

struct ResultCoverTests {
    private let device = Self.device("2030-03-01T00:00:00Z")

    private static func device(_ now: String, _ races: [Race] = [first, weekend, third, last]) -> Device {
        Device(now, published: [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: races)])
    }

    /// Asks for the standings at this moment, and gets these.
    private func fetch(_ now: String, _ round: Int, _ points: Points, on device: Device? = nil) async {
        let device = device ?? self.device
        device.now = date(now)
        device.server.reply { url in
            url.path().contains("/2029/")
                ? (200, [:], Answer.standings(url, round: 24, lastYear))
                : (200, [:], Answer.standings(url, round: round, points))
        }
        await device.updater.refresh(.standings)
    }

    /// Lifts the cover that shows now.
    private func lift(on device: Device? = nil) throws {
        let device = device ?? self.device
        #expect(try device.store.lift(#require(Shown(device).cover)))
    }

    /// Up to the first race, with its cover lifted.
    private func seeFirst() async throws {
        await fetch("2030-03-01T00:00:00Z", 0, [:])
        await fetch("2030-03-10T13:00:00Z", 1, afterFirst)
        try lift()
    }

    // MARK: What stays covered

    @Test func nothingChangesUntilTheTap() async throws {
        await fetch("2030-03-01T00:00:00Z", 0, [:])
        let before = Shown(device)
        #expect(before.label == "2029 final" && before.names == ["Old", "One"] && before.cover == nil)

        await fetch("2030-03-10T13:00:00Z", 1, afterFirst)
        #expect(device.store.standings(year: 2030) != nil)
        #expect(Shown(device).looksLike(before))
        #expect(Shown(device).title == "First GP")
        // It does not go away by itself, also not in the next year.
        device.now = date("2031-01-20T00:00:00Z")
        #expect(Shown(device).looksLike(before))

        try lift()
        #expect(Shown(device).label == "2030, round 1" && Shown(device).cover == nil)
        #expect(Shown(device).tables[2].rows.map(\.name) == ["One", "Two", "Three"])
    }

    /// The Sprint and the race have a cover each.
    @Test func eachResultWaitsForItsOwnTap() async throws {
        try await seeFirst()
        let before = Shown(device)
        await fetch("2030-05-04T12:00:00Z", 2, afterSprint)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "Sprint, Second GP")
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        await fetch("2030-05-12T13:00:00Z", 3, afterThird)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "Sprint, Second GP")
        // A favourite that only a covered table has says so nowhere.
        #expect(Shown(device, favourite: "newcomer").names == before.names)

        try lift()
        #expect(Shown(device).label == "Round 2, Sprint" && Shown(device).names == ["One", "Two", "Three"])
        #expect(Shown(device).tables[0].rows[0].points == 30 && Shown(device).title == "Second GP")
        try lift()
        #expect(Shown(device).label == "2030, round 2" && Shown(device).names.first == "Two")
        #expect(Shown(device).choices[0].map(\.id) == ["two", "one", "three", "newcomer", "old"])
        #expect(Shown(device).title == "Third GP")
        try lift()
        #expect(Shown(device).names.first == "Three" && Shown(device).cover == nil)
    }

    @Test func aSeasonIsNotFinalBeforeItsLastResultIsLifted() async throws {
        let device = Self.device("2030-11-30T00:00:00Z", [first, last])
        await fetch("2030-11-30T00:00:00Z", 1, afterFirst, on: device)
        try lift(on: device)
        // Asked again in vain, which does not make it final either.
        await fetch("2030-12-08T13:00:00Z", 1, afterFirst, on: device)
        await fetch("2030-12-08T17:00:00Z", 2, afterSecond, on: device)
        device.now = date("2030-12-20T00:00:00Z")
        #expect(Shown(device).label == "2030, round 1" && Shown(device).names.first == "One")
        try lift(on: device)
        #expect(Shown(device).label == "2030 final")
    }

    @Test func aCorrectionShowsOnlyWithItsResult() async throws {
        try await seeFirst()
        // Of a result that is lifted: at once.
        await fetch("2030-03-12T13:00:00Z", 1, ["Two": "25", "One": "18"])
        #expect(Shown(device).names.first == "Two" && Shown(device).cover == nil)
        // Of one that is covered: under the same cover.
        let before = Shown(device)
        await fetch("2030-05-12T13:00:00Z", 3, afterThird)
        await fetch("2030-05-14T13:00:00Z", 3, afterSecond)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "3 results, up to Third GP")
        try lift()
        #expect(Shown(device).names.first == "Two" && Shown(device).cover == nil)
    }

    /// A race that is not in the API's list, or cancelled, can have been run all the same.
    @Test func onlyWhatWasLiftedIsLifted() async throws {
        try await seeFirst()
        // Another race at the same track, which this device does not know under that name.
        let other = SessionReference(year: 2030, race: "Other Grand Prix", circuitID: "second", kind: .race)
        let later = date("2030-05-05T13:00:00Z")
        try device.store.lift(LiftedResults(sessions: [LiftedResult(session: other, until: later)]), at: later)
        let before = Shown(device)
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "2 results, up to Second GP")
        // The same race under a longer name.
        let renamed = SessionReference(year: 2030, race: "Second Grand Prix in Town", circuitID: "x", kind: .race)
        try device.store.lift(
            LiftedResults(sessions: [LiftedResult(session: renamed, until: device.now)]), at: device.now)
        #expect(Shown(device).title == "Sprint, Second GP")
    }

    // MARK: In doubt

    /// No older table is here, so there is nothing to show beside the cover.
    private func expectCoveredWithoutATable(_ device: Device, _ title: String?) {
        let shown = Shown(device)
        #expect(shown.title == title)
        for table in shown.tables {
            // The gallery has its invented names.
            #expect(table.label == nil ? table.rows.isEmpty : table.label?.isExample == true)
            #expect(table.fetchedAt == nil || table.label?.isExample == true)
        }
        // By name: the order of the table would say who leads.
        #expect(shown.choices[0].map(\.id) == ["newcomer", "one", "three", "two"])
    }

    @Test func aNewDeviceInTheMiddleOfAWeekend() async throws {
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        expectCoveredWithoutATable(device, "3 results, up to Second GP")
        try lift()
        #expect(Shown(device).label == "2030, round 2" && Shown(device).cover == nil)
    }

    /// The last version left one table and no word about what was seen.
    @Test func anUpdateInTheMiddleOfAWeekend() async {
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        for name in ["shown-results", "earlier-standings-2030"] {
            try? FileManager.default.removeItem(at: device.folder.url.appending(path: "\(name).json"))
        }
        expectCoveredWithoutATable(device, "3 results, up to Second GP")
    }

    @Test(arguments: ["", "{", "[]", "{\"showsAlways\":true}"])
    func aDamagedFileCoversEverything(text: String) async throws {
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        try device.store.setShowsResults(true)
        try device.write(text, to: "shown-results.json")
        try device.write(text, to: "earlier-standings-2030.json")
        expectCoveredWithoutATable(device, "3 results, up to Second GP")
    }

    /// As when a new version of the app cannot read the old one's file, and is offline.
    @Test func aTableWithoutItsCalendarStaysCovered() async {
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        let calendar = PublishedCalendar(year: 2029, published: Day("2028-12-01")!, races: [first])
        let store = SeasonStore(folder: device.folder.url, published: [calendar])
        let outlook = store.standings(.drivers, at: device.now)
        #expect(outlook.label == nil && outlook.rows.isEmpty && outlook.cover?.canLift == false)
    }

    /// The table has the round before this device expects the race: it was moved forward, or the clock is wrong.
    @Test func aRaceThatWasRunEarlierThanExpected() async throws {
        try await seeFirst()
        let before = Shown(device)
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        try lift()
        let old = Shown(device)
        #expect(!old.looksLike(before))
        let table = Standings(year: 2030, round: 3, drivers: [], constructors: [])
        device.now = date("2030-05-11T10:00:00Z")
        #expect(device.store.startAttempt(.init(date: device.now, wait: 0), for: .standings))
        #expect(device.store.save(.updated(nil, table, at: device.now), from: device.now))
        #expect(Shown(device).looksLike(old) && Shown(device).cover?.canLift == false)
        device.now = date("2030-05-12T12:00:00Z")
        #expect(Shown(device).cover?.canLift == true)
    }

    /// Whoever corrects a start can be wrong too, so the earlier of the two counts for the cover.
    @Test func aStartOfOnesOwnUncoversNothing() async throws {
        try await seeFirst()
        let before = Shown(device)
        let season = try #require(device.store.season(at: device.now))
        try device.store.choices.change { choices in
            choices.setStart(date("2030-05-04T20:00:00Z"), of: .sprint, in: season.races[1], of: season)
        }
        device.now = date("2030-05-04T13:00:00Z")
        let table = Standings(year: 2030, round: 2, drivers: [], constructors: [])
        #expect(device.store.startAttempt(.init(date: device.now, wait: 0), for: .standings))
        #expect(device.store.save(.updated(nil, table, at: device.now), from: device.now))
        #expect(Shown(device).looksLike(before))
        // The result would come later without a cover, if it could be lifted during the session.
        #expect(Shown(device).cover?.canLift == false)
    }

    // MARK: The switch

    @Test func theSwitchShowsEverythingAtOnce() async throws {
        #expect(!device.store.showsResults)
        try await seeFirst()
        let before = Shown(device)
        await fetch("2030-05-04T12:00:00Z", 2, afterSprint)
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        try device.store.setShowsResults(true)
        #expect(Shown(device).label == "2030, round 2" && Shown(device).cover == nil)
        // Off again, as after a slip: every cover is back, one by one.
        try device.store.setShowsResults(false)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "Sprint, Second GP")
    }

    @Test func turnedOffItCoversTheLastWeekendAgain() async throws {
        try device.store.setShowsResults(true)
        await fetch("2030-03-01T00:00:00Z", 0, [:])
        await fetch("2030-03-10T13:00:00Z", 1, afterFirst)
        let before = Shown(device)
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        #expect(Shown(device).names.first == "Two" && Shown(device).cover == nil)
        try device.store.setShowsResults(false)
        #expect(Shown(device).looksLike(before) && Shown(device).title == "2 results, up to Second GP")
    }

    // MARK: Everything else

    /// Nothing but the standings knows of results: the countdown, the notifications and the alarms stay the same.
    @Test func theRestOfTheAppDoesNotNotice() async throws {
        try await seeFirst()
        device.now = date("2030-05-05T13:00:00Z")
        func rest() throws -> ([UpNext], [DateInterval], [String]) {
            let season = try #require(device.store.season(at: device.now))
            var settings = ReminderSettings()
            settings.notifies = true
            let plan = ReminderPlan(
                season: season, bigRaces: [], settings: settings, record: ReminderRecord(),
                access: ReminderAccess(canNotify: true, canSetAlarms: true), isOpen: false, now: device.now,
                timeZone: .gmt)
            return (
                device.store.upNexts(from: device.now, bigRaces: [], in: .gmt, limit: 20),
                device.store.sessionWindows(from: device.now),
                plan.notifications.map { "\($0.title) \($0.body) \($0.fireDate)" }
            )
        }
        let before = try rest()
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond)
        #expect(try rest() == before)
        #expect(!before.2.isEmpty)
    }

    // MARK: The watch

    /// Tells one device what was lifted on the other, as the two apps do it.
    private func tell(_ device: Device, _ results: LiftedResults) throws {
        let received = try #require(LiftedResults(message: results.message))
        #expect(received == results)
        try device.store.lift(received, at: device.now)
    }

    @Test func theWatchCoversByItselfAndOnlyALiftedCoverTravels() async throws {
        let watch = Self.device("2030-03-01T00:00:00Z")
        for device in [device, watch] {
            await fetch("2030-03-01T00:00:00Z", 0, [:], on: device)
            await fetch("2030-03-10T13:00:00Z", 1, afterFirst, on: device)
        }
        let before = Shown(watch)
        #expect(before.label == "2029 final" && before.title == "First GP")
        // Nothing was lifted, and an older app says nothing.
        try tell(watch, device.store.liftedResults(at: device.now))
        #expect(LiftedResults(message: PhoneChoices(theme: .lime, favourites: [:]).message) == nil)
        #expect(Shown(watch) == before)
        // From the iPhone to the watch.
        try lift()
        #expect(Shown(watch) == before)
        try tell(watch, device.store.liftedResults(at: device.now))
        #expect(Shown(watch).label == "2030, round 1")
        // An older message changes nothing.
        try tell(watch, LiftedResults(sessions: []))
        #expect(Shown(watch).label == "2030, round 1")
        // From the watch to the iPhone. The next race is covered on both.
        for device in [device, watch] { await fetch("2030-05-04T12:00:00Z", 2, afterSprint, on: device) }
        #expect(Shown(device).title == "Sprint, Second GP" && Shown(watch).title == "Sprint, Second GP")
        try lift(on: watch)
        try tell(device, watch.store.resultsLiftedHere)
        #expect(Shown(device).label == "Round 2, Sprint")
    }

    /// Out of reach, the watch would go on showing every result after the switch is off.
    @Test func theSwitchDoesNotTravel() async throws {
        let watch = Self.device("2030-03-01T00:00:00Z")
        try device.store.setShowsResults(true)
        for device in [device, watch] { await fetch("2030-03-10T13:00:00Z", 1, afterFirst, on: device) }
        try tell(watch, device.store.liftedResults(at: device.now))
        #expect(Shown(watch).label == "2030, round 1" && !watch.store.showsResults)
        await fetch("2030-05-04T12:00:00Z", 2, afterSprint, on: watch)
        #expect(Shown(watch).title == "Sprint, Second GP")
        // What the watch only has from the iPhone does not come back and lift it there again.
        #expect(watch.store.resultsLiftedHere.isEmpty)
        try device.store.setShowsResults(false)
        #expect(Shown(device).title == "First GP")
    }
}
