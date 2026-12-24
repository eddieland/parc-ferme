import Foundation
import Testing

@testable import ParcFermeKit

/// What the large next-session widget and the season calendar show, with invented races and the published calendar.
struct SeasonOutlookTests {
    private let folder = TemporaryFolder()

    private func store(_ races: Race..., nextYear: [Race] = []) -> SeasonStore {
        let day = Day("2029-12-01")!
        var calendars = [PublishedCalendar(year: 2030, published: day, races: races)]
        if !nextYear.isEmpty { calendars.append(PublishedCalendar(year: 2031, published: day, races: nextYear)) }
        return SeasonStore(folder: folder.url, published: calendars)
    }

    private let spring = Race.sample(
        "Spring Grand Prix", circuit: "spring",
        times: [
            .practice1: "2030-05-03T10:00:00Z", .sprintQualifying: "2030-05-03T14:00:00Z",
            .sprint: "2030-05-04T10:00:00Z", .qualifying: "2030-05-04T14:00:00Z", .race: "2030-05-05T13:00:00Z",
        ])
    private let summer = Race.sample(
        "Summer Grand Prix", circuit: "summer",
        times: [.practice1: "2030-07-05T10:00:00Z", .race: "2030-07-07T13:00:00Z"])
    private let autumn = Race.sample(
        "Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T13:00:00Z"])

    private func cancelled(_ race: Race) -> Race {
        var race = race
        race.status = .cancelled
        return race
    }

    private func states(_ outlook: SeasonOutlook) -> [ScheduledSession.State] {
        outlook.race.map { outlook.next.schedule(of: $0).map(\.state) } ?? []
    }

    // MARK: The weekend

    @Test func saysWhereEachSessionStands() {
        let outlooks = store(spring).seasonOutlooks(from: date("2030-05-03T09:00:00Z"), in: .gmt)
        #expect(
            outlooks.compactMap { $0.race == nil ? nil : states($0) }.removingRepeats() == [
                [.next, .later, .later, .later, .later],
                [.underWay, .next, .later, .later, .later],
                [.over, .next, .later, .later, .later],
                [.over, .underWay, .next, .later, .later],
                [.over, .over, .next, .later, .later],
                [.over, .over, .underWay, .next, .later],
                [.over, .over, .over, .next, .later],
                [.over, .over, .over, .underWay, .next],
                [.over, .over, .over, .over, .next],
                [.over, .over, .over, .over, .underWay],
            ])
        #expect(outlooks.last?.now == date("2030-05-05T15:00:00Z"))
        #expect(outlooks.last?.race == nil)
    }

    @Test func changesWhenTheNextSessionDoes() {
        let store = store(spring, summer)
        let now = date("2030-04-01T09:00:00Z")
        #expect(store.seasonOutlooks(from: now, in: .gmt).map(\.next) == store.outlooks(from: now, in: .gmt))
    }

    @Test func aSessionWithoutATimeIsOverWhenALaterOneStarts() {
        let race = Race.sample(
            zone: "Europe/London",
            times: [
                .practice1: "2030-05-03", .practice2: "2030-05-03T14:00:00Z", .qualifying: "2030-05-04",
                .race: "2030-05-05T13:00:00Z",
            ])
        let store = store(race)
        #expect(
            states(store.seasonOutlook(at: date("2030-05-03T12:00:00Z"), in: .gmt)) == [.next, .later, .later, .later])
        #expect(
            states(store.seasonOutlook(at: date("2030-05-03T14:30:00Z"), in: .gmt)) == [
                .over, .underWay, .next, .later,
            ]
        )
        #expect(
            states(store.seasonOutlook(at: date("2030-05-05T12:00:00Z"), in: .gmt)) == [.over, .over, .over, .next])
    }

    /// No session of it may be said to run, or to be over.
    @Test func aRaceThatIsNotConfirmedHasNoStates() {
        var race = spring
        race.status = .notConfirmed
        let outlook = SessionOutlook(
            now: date("2030-05-04T10:10:00Z"), timeZone: .gmt,
            content: .next(NextSession(race: race, session: race.sessions[3], until: date("2030-05-04T14:00:00Z"))))
        #expect(outlook.schedule(of: race).allSatisfy { $0.state == .later })
        #expect(outlook.schedule(of: cancelled(spring)).allSatisfy { $0.state == .later })
    }

    /// The app also shows a race that is not the next one.
    @Test func onlyTheNextRaceHasANextSession() {
        let outlook = store(spring, summer).outlook(at: date("2030-05-04T12:00:00Z"), in: .gmt)
        #expect(outlook.schedule(of: summer).map(\.state) == [.later, .later])
        #expect(
            store(spring, summer).outlook(at: date("2030-06-01T12:00:00Z"), in: .gmt).schedule(of: spring)
                .allSatisfy { $0.state == .over })
    }

    /// Some of these viewers are far from the track, and some have a session on another day than the venue.
    @Test(arguments: ["Europe/London", "America/Los_Angeles", "Pacific/Auckland", "Asia/Kolkata"])
    func everyPublishedWeekendIsInOrderForAnyViewer(zoneID: String) throws {
        let store = SeasonStore(folder: folder.url)
        let zone = zone(zoneID)
        for race in try #require(store.season(year: 2027)).races {
            let first = try #require(race.sessions.first?.time.start)
            let outlook = store.seasonOutlook(at: first - 3600, in: zone)
            #expect(outlook.race == race)
            let schedule = outlook.next.schedule(of: race)
            #expect(schedule.map(\.state) == [.next, .later, .later, .later, .later])
            let days = schedule.map { $0.session.time.day(in: zone) }
            #expect(days == days.sorted())
            #expect(schedule.allSatisfy { $0.session.time.start != nil })
        }
    }

    /// Melbourne's clocks go back on April 7, 2030, and London's go forward on March 31.
    @Test(arguments: [
        ("2030-03-30T05:00:00Z", "Europe/London", "4:00 PM at the track"),
        ("2030-04-06T05:00:00Z", "Europe/London", "4:00 PM at the track"),
        ("2030-04-08T05:00:00Z", "Europe/London", "3:00 PM at the track"),
        ("2030-04-08T05:00:00Z", "America/Los_Angeles", "Mon 3:00 PM at the track"),
        ("2030-04-08T05:00:00Z", "Australia/Sydney", nil),
    ])
    func theTrackHasItsOwnTime(start: String, viewer: String, text: String?) {
        let session = Session(kind: .race, time: .at(date(start)))
        let shown = session.trackTimeText(
            at: zone("Australia/Melbourne"), in: zone(viewer), locale: Locale(identifier: "en_US"))
        #expect(shown.map { String(localized: $0) }?.replacing("\u{202F}", with: " ") == text)
    }

    /// Friday afternoon in Melbourne is still Thursday in Los Angeles.
    @Test func aDayStandsOnceWhenOnlySomeTimesAreKnown() {
        let race = Race.sample(
            zone: "Australia/Melbourne",
            times: [
                .practice1: "2030-03-08", .practice2: "2030-03-08T05:00:00Z", .practice3: "2030-03-09T01:00:00Z",
            ])
        let days = store(race).outlook(at: date("2030-03-01T12:00:00Z"), in: .gmt)
            .days(of: race, in: zone("America/Los_Angeles"))
        #expect(days.map { $0.map(\.session.kind) } == [[.practice2], [.practice1, .practice3]])
    }

    @Test func noTrackTimeIsGuessed() {
        let known = Session(kind: .race, time: .at(date("2030-04-08T05:00:00Z")))
        let unknown = Session(kind: .race, time: .toBeConfirmed(Day("2030-04-08")!))
        #expect(known.trackTimeText(at: nil, in: .gmt) == nil)
        #expect(unknown.trackTimeText(at: zone("Australia/Melbourne"), in: .gmt) == nil)
    }

    // MARK: The calendar

    /// A plain copy holds the place of the live text, so nothing that the text becomes may be longer.
    @Test(arguments: ["2030-05-01T12:00:00Z", "2030-05-04T00:00:00Z", "2030-05-04T23:01:00Z", "2030-05-05T00:00:00Z"])
    func theCountdownKeepsItsRoom(from: String) throws {
        let race = Race.sample(times: [.race: "2030-05-05T00:30:00Z"])
        let outlook = store(race).outlook(at: date(from), in: .gmt)
        let countdown = try #require(outlook.countdown)
        let room = countdown.longestShortText(from: outlook.now, in: .gmt).count
        let end = try #require(outlook.nextChange)
        for moment in stride(from: outlook.now, to: end, by: 60) {
            #expect(countdown.shortText(at: moment, in: .gmt).count <= room)
        }
    }

    @Test func listsTheRacesThatAreNotOver() {
        let store = store(spring, summer, autumn)
        func names(_ now: String) -> [String] {
            store.seasonOutlook(at: date(now), in: .gmt).races.map(\.name)
        }
        #expect(names("2030-01-01T12:00:00Z") == [spring.name, summer.name, autumn.name])
        #expect(names("2030-05-05T14:59:59Z") == [spring.name, summer.name, autumn.name])
        #expect(names("2030-05-05T15:00:00Z") == [summer.name, autumn.name])
        #expect(names("2030-09-08T15:00:00Z").isEmpty)
    }

    @Test func aCancelledRaceIsNeverNextAndGoesWhenItsWeekendIsOver() {
        let store = store(cancelled(spring), summer)
        let before = store.seasonOutlook(at: date("2030-05-01T12:00:00Z"), in: .gmt)
        #expect(before.race == summer)
        #expect(before.races == [cancelled(spring), summer])
        // Its last session would have started then.
        #expect(before.nextChange == date("2030-05-05T13:00:00Z"))
        let after = store.seasonOutlook(at: date("2030-05-05T13:00:00Z"), in: .gmt)
        #expect(after.races == [summer])
    }

    @Test func aLaterCancelledRaceStaysInItsPlace() {
        let outlook = store(spring, cancelled(summer), autumn).seasonOutlook(at: date("2030-05-01T12:00:00Z"), in: .gmt)
        #expect(outlook.races.map(\.status) == [.scheduled, .cancelled, .scheduled])
    }

    @Test func goesOnWithTheNextSeason() {
        let next = Race.sample("Winter Grand Prix", times: [.race: "2031-03-09T13:00:00Z"])
        let now = date("2030-09-08T15:00:00Z")
        #expect(store(autumn, nextYear: [next]).seasonOutlook(at: now, in: .gmt).races == [next])
        let alone = store(autumn).seasonOutlook(at: now, in: .gmt)
        #expect(alone.races.isEmpty && alone.race == nil && alone.nextChange == nil)
    }
}

extension Array where Element: Equatable {
    fileprivate func removingRepeats() -> Self {
        reduce(into: []) { result, element in
            if result.last != element { result.append(element) }
        }
    }
}
