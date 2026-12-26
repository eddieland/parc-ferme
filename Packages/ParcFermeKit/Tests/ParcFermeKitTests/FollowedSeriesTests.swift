import Foundation
import Testing

@testable import ParcFermeKit

/// Following the World Endurance Championship in 2027, and what must stay as it was for those who do not.
struct FollowedSeriesTests: AlarmPlanning {
    /// The list as it was before anybody could follow a series: each race, its start in UTC and its hours.
    private static let everybodys = [
        "Daytona 24 Hours, 2027-01-30T18:40:00Z, hours(24)",
        "Bathurst 12 Hours, 2027-02-14, hours(12)",
        "Daytona 500, 2027-02-21, about(hours: 4)",
        "Pre-season testing, 2027-02-24, until(2027-02-27)",
        "Nürburgring 24 Hours, 2027-05-29T13:00:00Z, hours(24)",
        "Indianapolis 500, 2027-05-30, about(hours: 4)",
        "Le Mans 24 Hours, 2027-06-12T14:00:00Z, hours(24)",
        "Spa 24 Hours, 2027-06-26, hours(24)",
        "Bristol Night Race, 2027-08-14, about(hours: 3)",
    ]

    /// The nine races, each with the UTC time that its page has beside the printed one.
    private static let championship = [
        "Qatar 1812 km, 2027-03-27T10:00:00Z, about(hours: 10)",
        "6 Hours of Imola, 2027-04-11T11:00:00Z, hours(6)",
        "6 Hours of Silverstone, 2027-04-25T11:30:00Z, hours(6)",
        "6 Hours of Spa, 2027-05-15T12:00:00Z, hours(6)",
        "Le Mans 24 Hours, 2027-06-12T14:00:00Z, hours(24)",
        "6 Hours of São Paulo, 2027-07-11T14:30:00Z, hours(6)",
        "6 Hours at Austin, 2027-09-12T18:00:00Z, hours(6)",
        "6 Hours of Fuji, 2027-09-26T02:00:00Z, hours(6)",
        "8 Hours of Bahrain, 2027-11-06T11:00:00Z, hours(8)",
    ]

    private static let zones = [TimeZone.gmt, zone("Pacific/Auckland"), zone("America/Los_Angeles")]

    private static var season: Season {
        let calendar = PublishedCalendar.bundled.first { $0.year == 2027 }!
        return Season(year: 2027, races: calendar.races, source: .bundled(calendar.published))
    }

    private let defaults: TemporaryDefaults
    private let store: BigRaceStore

    init() throws {
        defaults = try TemporaryDefaults()
        store = BigRaceStore(defaults: defaults.values)
    }

    private func lines(_ races: [BigRace]) -> [String] {
        races.map { race in
            let start =
                switch race.start {
                case .at(let date): date.formatted(.iso8601)
                case .toBeConfirmed(let day): day.description
                }
            let length = if case .until(let last) = race.length { "until(\(last))" } else { "\(race.length)" }
            return "\(race.name), \(start), \(length)"
        }
    }

    /// What leads at every change of the year: one line for each new race, and "-" for the Grand Prix.
    private func leaders(_ races: [BigRace], in timeZone: TimeZone = .gmt) -> [String] {
        let seasons = KnownSeasons(seasons: [Self.season])
        let outlooks: [UpNext] = .timeline(from: date("2027-01-01T00:00:00Z"), limit: 2000) { now in
            seasons.upNext(at: now, bigRaces: races, in: timeZone)
        }
        let lines = outlooks.map { ($0.now, $0.bigRace?.race.name ?? "-") }
        return zip(lines, [(.distantPast, "")] + lines).filter { $0.1 != $1.1 }.map(\.0)
            .map { "\($0.formatted(.iso8601).dropLast(4)) \($1)" }
    }

    // MARK: Somebody who follows nothing

    @Test func whoFollowsNothingHasTheListOfBefore() {
        #expect(store.followed.isEmpty)
        #expect(lines(store.races) == Self.everybodys)
        #expect(lines(store.listed) == Self.everybodys)
        // So nothing is below the poster in the week of a Grand Prix either.
        #expect(store.followedRaces.isEmpty)
        store.isOn = false
        #expect(store.races.isEmpty)
        // It can still be read in the settings.
        #expect(lines(store.listed) == Self.everybodys)
    }

    /// These lines are from the app as it was before.
    @Test func whoFollowsNothingSeesTheSameLeadAllYear() {
        #expect(
            leaders(store.races) == [
                "2027-01-01T00:00 Daytona 24 Hours",
                "2027-01-31T18:40 Bathurst 12 Hours",
                "2027-02-14T13:00 Daytona 500",
                "2027-02-22T05:00 Pre-season testing",
                "2027-02-27T21:00 -",
                "2027-05-24T00:00 Nürburgring 24 Hours",
                "2027-05-30T13:00 Indianapolis 500",
                "2027-05-31T00:00 -",
                "2027-06-07T00:00 Le Mans 24 Hours",
                "2027-06-13T14:00 -",
                "2027-06-21T00:00 Spa 24 Hours",
                "2027-06-26T22:00 -",
                "2027-08-02T00:00 Bristol Night Race",
                "2027-08-15T04:00 -",
            ])
    }

    /// Whatever they have asked for, and also if a choice for another race is left from before.
    @Test func whoFollowsNothingHasTheSameReminders() {
        for reminder in [BigRaceReminder.notification, .alarm] {
            let choices = settings { settings in
                for race in BigRace.bundled { settings.setReminder(reminder, for: race) }
            }
            let result = plan(choices, at: "2027-01-01T00:00:00Z")
            let names = ["Daytona 24 Hours", "Nürburgring 24 Hours", "Le Mans 24 Hours"]
            let asked = result.notifications.filter { $0.marks.contains(where: \.session.isBigRace) }
            #expect(reminder == .alarm ? result.alarms.map(\.raceName) == names : asked.map(\.body) == names)
            #expect(result.changes.isEmpty)
        }
    }

    // MARK: Somebody who follows it

    @Test func aFollowerHasTheWholeSeason() {
        store.followed = [.wec]
        #expect(lines(store.followedRaces) == Self.championship)
        #expect(lines(store.races.filter { !$0.isForFollowersOnly }) == Self.everybodys)
        #expect(store.listed == store.races && store.races == BigRace.bundled && store.hidden.isEmpty)
    }

    /// With the switch for all of them off, that for the series does nothing, and it is kept.
    @Test func theSeriesNeedsTheBigRaces() {
        store.followed = [.wec]
        store.isOn = false
        #expect(store.races.isEmpty && store.followedRaces.isEmpty)
        #expect(lines(store.listed) == Self.everybodys)
        #expect(store.hidden == BigRace.bundled)
        store.isOn = true
        #expect(store.races == BigRace.bundled)
    }

    /// At every sixth hour of every such week: from Monday, where the viewer is, until the end of race day.
    @Test(arguments: zones)
    func aGrandPrixAlwaysLeadsItsWeek(timeZone: TimeZone) throws {
        store.followed = [.wec]
        let races = store.races
        let seasons = KnownSeasons(seasons: [Self.season])
        for race in Self.season.races {
            let start = try #require(race.raceTime?.start)
            let end = Day(start, in: timeZone).end(in: timeZone)
            var now = Day(start, in: timeZone).monday.start(in: timeZone)
            while now < end {
                #expect(seasons.upNext(at: now, bigRaces: races, in: timeZone).bigRace == nil, "\(race.name), \(now)")
                now += 6 * 3600
            }
            #expect(seasons.upNext(at: end - 1, bigRaces: races, in: timeZone).bigRace == nil, "\(race.name)")
        }
    }

    /// The other five start in the week of a Grand Prix, so nothing counts down to them. Only in Los Angeles the race
    /// in Japan is on Saturday evening, so that its race day is over when Imola starts on Sunday.
    @Test(
        arguments: [
            ("GMT", ["Qatar", "Silverstone", "Spa"]), ("Pacific/Auckland", ["Qatar", "Silverstone", "Spa"]),
            ("America/Los_Angeles", ["Qatar", "Imola", "Silverstone", "Spa"]),
        ])
    func threeMoreRacesLeadInFreeWeeks(id: String, names: [String]) {
        let timeZone = zone(id)
        let seasons = KnownSeasons(seasons: [Self.season])
        func isCountedDownTo(_ race: BigRace) -> Bool {
            seasons.upNext(at: race.span.start - 60, bigRaces: BigRace.bundled, in: timeZone).bigRace?.race == race
        }
        let counted = BigRace.bundled.filter { $0.isForFollowersOnly && isCountedDownTo($0) }
        #expect(counted.map(\.shortName) == names)
    }

    // MARK: The first screen

    @Test func homeOffersWECOnlyWhileItIsFollowed() {
        #expect(HomeSeason.wec.available(in: store.activeSeries) == .formula1)
        store.followed = [.wec]
        #expect(HomeSeason.formula1.available(in: store.activeSeries) == .formula1)
        #expect(HomeSeason.wec.available(in: store.activeSeries) == .wec)

        store.isOn = false
        #expect(HomeSeason.wec.available(in: store.activeSeries) == .formula1)
        #expect(store.followed == [.wec])
        store.isOn = true
        #expect(HomeSeason.wec.available(in: store.activeSeries) == .wec)
        store.followed = []
        #expect(HomeSeason.wec.available(in: store.activeSeries) == .formula1)
    }

    @Test func homeSwitchesOnlyOnADeliberateSidewaysSwipe() {
        #expect(HomeSeason.formula1.afterSwipe(towardLeading: 70, vertical: 12) == .wec)
        #expect(HomeSeason.wec.afterSwipe(towardLeading: -70, vertical: -12) == .formula1)
        #expect(HomeSeason.wec.afterSwipe(towardLeading: 70, vertical: 0) == .wec)
        #expect(HomeSeason.formula1.afterSwipe(towardLeading: -70, vertical: 0) == .formula1)
        #expect(HomeSeason.formula1.afterSwipe(towardLeading: 30, vertical: 0) == .formula1)
        #expect(HomeSeason.formula1.afterSwipe(towardLeading: 70, vertical: 55) == .formula1)
        #expect(HomeSeason.wec.afterSwipe(towardLeading: -20, vertical: 100) == .wec)
    }

    /// As with any big race: once race day is over, one that is still running leads until its end.
    @Test func aRaceStillRunningLeadsAfterRaceDay() throws {
        let austin = try #require(BigRace.bundled.first { $0.shortName == "Austin" })
        let paris = zone("Europe/Paris")
        let seasons = KnownSeasons(seasons: [Self.season])
        func lead(_ now: String) -> BigRaceOutlook? {
            seasons.upNext(at: date(now), bigRaces: BigRace.bundled, in: paris).bigRace
        }
        #expect(lead("2027-09-12T21:59:59Z") == nil)
        #expect(lead("2027-09-12T22:00:00Z")?.race == austin)
        #expect(lead("2027-09-12T22:00:00Z")?.progress == .hour(5, of: 6))
        #expect(lead("2027-09-13T00:00:00Z") == nil)
    }

    // MARK: Turning it off again

    @Test func turningTheSeriesOffIsNoNews() throws {
        let imola = try #require(BigRace.bundled.first { $0.shortName == "Imola" })
        let leMans = try #require(BigRace.bundled.first { $0.shortName == "Le Mans" })
        let choices = settings { settings in
            settings.setReminder(.alarm, for: imola)
            settings.setReminder(.alarm, for: leMans)
        }
        store.followed = [.wec]
        let on = plan(choices, at: "2027-04-01T00:00:00Z")
        #expect(on.alarms.map(\.raceName) == [imola.name, leMans.name])

        store.followed = []
        let off = plan(choices, record: applied(on), at: "2027-04-01T01:00:00Z")
        // Le Mans is everybody's, so its alarm stays.
        #expect(off.alarms.map(\.raceName) == [leMans.name])
        #expect(off.changes.isEmpty && off.notifications.allSatisfy { $0.kind != .change })

        store.followed = [.wec]
        let again = plan(choices, record: applied(off), at: "2027-04-01T02:00:00Z")
        #expect(again.alarms == on.alarms && again.changes.isEmpty)
    }

    /// One that a later list does not have any more is still news to a follower.
    @Test func aRaceThatIsGoneIsStillNews() throws {
        let imola = try #require(BigRace.bundled.first { $0.shortName == "Imola" })
        let choices = settings { $0.setReminder(.alarm, for: imola) }
        store.followed = [.wec]
        let record = applied(plan(choices, at: "2027-04-01T00:00:00Z"))
        let result = plan(choices, without: imola, record: record, at: "2027-04-01T01:00:00Z")
        #expect(result.changes.first?.text.contains("no longer") == true)
    }

    private func plan(
        _ settings: ReminderSettings, without gone: BigRace? = nil, record: ReminderRecord = ReminderRecord(),
        at now: String
    ) -> ReminderPlan {
        ReminderPlan(
            season: Self.season, bigRaces: store.races.filter { $0 != gone },
            settings: settings, record: record, access: ReminderAccess(canNotify: true, canSetAlarms: true),
            isOpen: false, now: date(now), timeZone: london, hiddenBigRaces: store.hidden,
            locale: Locale(identifier: "en_US"))
    }

    // MARK: To the watch

    @Test func theWatchFollowsTheSame() throws {
        let folder = TemporaryFolder()
        let watch = PhoneChoicesStore(defaults: defaults.values, seasons: SeasonStore(folder: folder.url))
        for followed in [[.wec], []] as [Set<BigRace.Series>] {
            let message = PhoneChoices(theme: .lime, favourites: [:], followedSeries: followed).message
            watch.choices = try #require(PhoneChoices(message: message))
            #expect(watch.choices.followedSeries == followed && store.followed == followed)
        }
        // An app on the iPhone can be older than this, or know more series.
        #expect(PhoneChoices(message: ["theme": "lime"])?.followedSeries.isEmpty == true)
        let newer = PhoneChoices(message: ["theme": "lime", "followedSeries": ["later", "wec"]])
        #expect(newer?.followedSeries == [.wec])
    }

    // MARK: Small shapes

    @Test func aLongNameHasACode() {
        let names = BigRace.bundled.filter { $0.briefName != $0.shortName }.map(\.briefName)
        #expect(names == ["SIL", "SAO"])
    }
}

/// Defaults of their own, gone when the test ends.
private final class TemporaryDefaults {
    let values: UserDefaults
    private let name = "FollowedSeriesTests-\(UUID().uuidString)"

    init() throws { values = try #require(UserDefaults(suiteName: name)) }

    deinit { values.removePersistentDomain(forName: name) }
}
