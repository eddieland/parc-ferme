import Foundation
import Testing

@testable import ParcFermeKit

private let first = Race.sample("First Grand Prix", circuit: "first", times: [.race: "2030-03-10T10:00:00Z"])
private let second = Race.sample("Second Grand Prix", circuit: "second", times: [.race: "2030-05-05T10:00:00Z"])
private let secondLater = Race.sample("Second Grand Prix", circuit: "second", times: [.race: "2030-10-06T10:00:00Z"])
private let third = Race.sample("Third Grand Prix", circuit: "third", times: [.race: "2030-05-12T10:00:00Z"])
private let thirdInJune = Race.sample("Third Grand Prix", circuit: "third", times: [.race: "2030-06-02T10:00:00Z"])
private let last = Race.sample("Last Grand Prix", circuit: "last", times: [.race: "2030-12-08T10:00:00Z"])

private typealias Points = KeyValuePairs<String, String>
private let afterFirst: Points = ["One": "25", "Two": "18", "Three": "15"]
private let afterSecond: Points = ["One": "50", "Two": "36", "Three": "30"]
private let afterThird: Points = ["Two": "61", "One": "50", "Three": "48"]

/// The result cover when the calendar, the clock or the files cannot be trusted.
struct ResultCoverDoubtTests {
    private static func device(_ races: [Race] = [first, second, third, last]) -> Device {
        Device(
            "2030-03-01T00:00:00Z",
            published: [PublishedCalendar(year: 2030, published: Day("2029-12-01")!, races: races)])
    }

    /// Asks for the standings, and gets these. `arrival` is when, if the app was suspended in between.
    private func fetch(
        _ now: String, _ round: Int, _ points: Points, on device: Device, arrival: String? = nil
    ) async {
        device.now = date(now)
        device.server.reply { url in
            if let arrival { device.now = date(arrival) }
            return (200, [:], Answer.standings(url, round: round, points))
        }
        await device.updater.refresh(.standings)
    }

    private func fetchCalendar(_ now: String, _ races: [Race], cancelled: [Race] = [], on device: Device) async {
        device.now = date(now)
        device.serve(2030, races, cancelled: cancelled)
        #expect(await device.updater.refresh())
    }

    private func outlook(_ device: Device) -> StandingsOutlook { device.store.standings(.drivers, at: device.now) }

    private func title(_ device: Device) -> String? {
        outlook(device).cover.map { String(localized: $0.title) }
    }

    private func lift(on device: Device) throws {
        let cover = try #require(outlook(device).cover)
        #expect(cover.canLift)
        try device.store.lift(cover)
    }

    /// The next race's cover also has the cancelled one, whose result nobody can have seen.
    @Test(arguments: [false, true])
    func aCancelledRaceThatIsHeldLaterIsCovered(showsAlways: Bool) async throws {
        let device = Self.device()
        await fetchCalendar("2030-03-01T00:00:00Z", [first, second, third, last], on: device)
        try device.store.setShowsResults(showsAlways)
        await fetch("2030-03-10T13:00:00Z", 1, afterFirst, on: device)
        if !showsAlways { try lift(on: device) }
        await fetchCalendar("2030-04-20T00:00:00Z", [first, third, last], cancelled: [second], on: device)
        await fetch("2030-05-12T13:00:00Z", 2, afterSecond, on: device)
        if !showsAlways {
            #expect(title(device) == "Third GP")
            try lift(on: device)
        }
        let told = device.store.liftedResults(at: device.now)
        #expect(outlook(device).cover == nil && outlook(device).rows.first?.name == "One")

        await fetchCalendar("2030-08-01T00:00:00Z", [first, third, secondLater, last], on: device)
        #expect(outlook(device).cover == nil && outlook(device).rows.first?.name == "One")
        try device.store.setShowsResults(false)
        await fetch("2030-10-06T13:00:00Z", 3, afterThird, on: device)
        try device.store.lift(told)
        #expect(title(device) == "Second GP")
        #expect(outlook(device).label?.round == 2 && outlook(device).rows.first?.name == "One")
        try lift(on: device)
        #expect(outlook(device).cover == nil && outlook(device).rows.first?.name == "Two")
    }

    /// A race that starts a little later than this device thought when its cover was lifted stays lifted.
    @Test func aSmallCorrectionOfTheStartCoversNothingAgain() async throws {
        let device = Self.device()
        await fetch("2030-03-10T13:00:00Z", 1, afterFirst, on: device)
        try lift(on: device)
        let later = Race.sample("First Grand Prix", circuit: "first", times: [.race: "2030-03-10T11:00:00Z"])
        await fetchCalendar("2030-03-11T00:00:00Z", [later, second, third, last], on: device)
        #expect(outlook(device).cover == nil && outlook(device).label?.round == 1)
    }

    @Test func aClockThatIsDaysSlow() async throws {
        let device = Self.device()
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond, on: device)
        try lift(on: device)
        // Really on 12 May.
        await fetch("2030-05-07T13:00:00Z", 3, afterThird, on: device)
        #expect(outlook(device).label?.round == 2 && outlook(device).rows.first?.name == "One")
        #expect(outlook(device).cover?.canLift == false)
        // The clock is right again. The next answer says that the table is still the same, and now it can be lifted.
        device.now = date("2030-05-12T14:00:00Z")
        #expect(outlook(device).label?.round == 2 && outlook(device).rows.first?.name == "One")
        await fetch("2030-05-12T14:00:00Z", 3, afterThird, on: device)
        #expect(outlook(device).label?.round == 2 && title(device) == "Third GP")
        try lift(on: device)
        #expect(outlook(device).cover == nil && outlook(device).rows.first?.name == "Two")
    }

    @Test func aClockThatWasFast() async throws {
        let device = Self.device()
        // Really on 10 March.
        await fetch("2030-12-20T13:00:00Z", 1, afterFirst, on: device)
        device.now = date("2030-03-10T14:00:00Z")
        #expect(title(device) == "First GP")
        try lift(on: device)
        #expect(outlook(device).cover == nil && outlook(device).label?.round == 1)
        // It asks again at once, and the next result is covered on its own.
        #expect(device.store.standingsAreDue(at: device.now))
        await fetch("2030-03-10T14:00:00Z", 1, afterFirst, on: device)
        #expect(!device.store.standingsAreDue(at: device.now))
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond, on: device)
        #expect(title(device) == "Second GP" && outlook(device).label?.round == 1)
    }

    /// The bundled calendar takes the damaged one's place, and has the race weeks later.
    @Test func aDamagedCalendarUncoversNothing() async throws {
        let device = Self.device([first, second, thirdInJune, last])
        await fetchCalendar("2030-03-01T00:00:00Z", [first, second, third, last], on: device)
        await fetch("2030-05-05T13:00:00Z", 2, afterSecond, on: device)
        try lift(on: device)
        await fetch("2030-05-12T13:00:00Z", 3, afterThird, on: device)
        #expect(title(device) == "Third GP")
        try device.write("{", to: "season-2030.json")
        #expect(outlook(device).label?.round == 2 && outlook(device).cover?.canLift == false)
        await fetchCalendar("2030-05-13T13:00:00Z", [first, second, third, last], on: device)
        #expect(title(device) == "Third GP" && outlook(device).cover?.canLift == true)
    }

    /// Asked between the Sprint and the race, answered after the race.
    @Test func anAnswerThatComesAfterTheRace() async throws {
        let weekend = Race.sample(
            "Second Grand Prix", circuit: "second",
            times: [.sprint: "2030-05-04T10:00:00Z", .race: "2030-05-05T10:00:00Z"])
        let device = Self.device([first, weekend, last])
        await fetch("2030-03-10T13:00:00Z", 1, afterFirst, on: device)
        try lift(on: device)
        await fetch("2030-05-04T12:00:00Z", 2, afterThird, on: device, arrival: "2030-05-05T13:00:00Z")
        #expect(device.store.standings(year: 2030)?.standings.round == 2)
        #expect(title(device) == "2 results, up to Second GP" && outlook(device).label?.round == 1)
    }

    /// A lost calendar is not that of a season before this app.
    @Test func aFinalWhoseCalendarIsDamagedStaysCovered() async throws {
        let device = Self.device([first, last])
        await fetchCalendar("2030-03-01T00:00:00Z", [first, last], on: device)
        await fetch("2030-12-08T13:00:00Z", 2, afterSecond, on: device)
        let next = PublishedCalendar(year: 2031, published: Day("2030-12-01")!, races: [])
        let store = SeasonStore(folder: device.folder.url, published: [next])
        // Its calendar is still read two years later.
        for now in ["2031-01-10T00:00:00Z", "2032-01-10T00:00:00Z"] {
            let cover = store.standings(.drivers, at: date(now)).cover
            #expect(cover.map { String(localized: $0.title) } == "2 results, up to Last GP")
        }
        try device.write("{", to: "season-2030.json")
        for now in ["2031-01-10T00:00:00Z", "2032-01-10T00:00:00Z"] {
            let outlook = store.standings(.drivers, at: date(now))
            #expect(outlook.rows.isEmpty && outlook.cover?.canLift == false)
        }
    }
}
