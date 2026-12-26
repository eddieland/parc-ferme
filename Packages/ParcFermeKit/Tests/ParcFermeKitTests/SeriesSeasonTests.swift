import Foundation
import SwiftUI
import Testing

@testable import ParcFermeKit

/// The season of a series that somebody follows, and what a cancelled race does.
struct SeriesSeasonTests: AlarmPlanning {
    private static var season: Season {
        let calendar = PublishedCalendar.bundled.first { $0.year == 2027 }!
        return Season(year: 2027, races: calendar.races, source: .bundled(calendar.published))
    }

    // MARK: The same week

    @Test func namesTheGrandPrixOfTheSameWeek() {
        let weekends = BigRace.Series.wec.races.map { race in
            "\(race.shortName): \(Self.season.grandPrix(inTheWeekOf: race)?.shortName ?? "-")"
        }
        #expect(
            weekends == [
                "Qatar: -", "Imola: Japanese GP", "Silverstone: -", "Spa: -", "Le Mans: -", "São Paulo: Austrian GP",
                "Austin: Spanish GP", "Fuji: Azerbaijan GP", "Bahrain: São Paulo GP",
            ])
    }

    @Test func aCancelledGrandPrixHasNoWeek() throws {
        let fuji = try #require(BigRace.Series.wec.races.first { $0.shortName == "Fuji" })
        var races = Self.season.races
        let index = try #require(races.firstIndex { $0.name.hasPrefix("Azerbaijan") })
        races[index].status = .cancelled
        let season = Season(year: 2027, races: races, source: Self.season.source)
        #expect(season.grandPrix(inTheWeekOf: fuji) == nil)
    }

    // MARK: Beside a Grand Prix

    /// From Monday until it is over, and always the one of that week.
    @Test(arguments: ["GMT", "Europe/Paris", "Pacific/Auckland", "America/Los_Angeles"])
    func fiveRacesShareAWeek(id: String) throws {
        let timeZone = zone(id)
        let races = BigRace.Series.wec.races
        func name(_ now: Date) -> String? {
            Self.season.sharedRace(at: now, of: races, in: timeZone)?.race.shortName
        }
        var shown: [String] = []
        var now = date("2027-01-01T00:00:00Z")
        while now < date("2028-01-01T00:00:00Z") {
            if let name = name(now), shown.last != name { shown.append(name) }
            now += 86400
        }
        #expect(shown == ["Imola", "São Paulo", "Austin", "Fuji", "Bahrain"])
        let austin = try #require(races.first { $0.shortName == "Austin" })
        let monday = Day("2027-09-06")!.start(in: timeZone)
        #expect(name(monday - 1) == nil && name(monday) == "Austin")
        #expect(name(austin.span.end - 1) == "Austin" && name(austin.span.end) == nil)
    }

    @Test func aCancelledRaceIsNotBesideAGrandPrix() {
        let races = BigRace.Series.wec.races.map(\.cancelled)
        #expect(Self.season.sharedRace(at: date("2027-07-08T12:00:00Z"), of: races, in: .gmt) == nil)
    }

    // MARK: Dates

    @Test func saysTheDaysThatItIsRunOn() throws {
        func text(_ name: String, _ id: String) throws -> String {
            let race = try #require(BigRace.Series.wec.races.first { $0.shortName == name })
            return race.shortDateText(in: zone(id), locale: Locale(identifier: "en_US"))
        }
        #expect(try text("Le Mans", "Europe/Paris") == "Jun 12\u{2009}–\u{2009}13")
        #expect(try text("Spa", "Europe/Paris") == "May 15")
        // It ends after midnight there, but it is a race of one day.
        #expect(try text("Austin", "Europe/Paris") == "Sep 12")
        #expect(try text("Fuji", "Asia/Tokyo") == "Sep 26")
        #expect(try text("Fuji", "America/Los_Angeles") == "Sep 25")
    }

    /// Le Mans has an organiser and a site of its own.
    @Test func linksToTheSiteThatTheRacesAreFrom() {
        let series = BigRace.Series.wec
        let sites = Set(series.races.filter(\.isForFollowersOnly).flatMap(\.sources).map { $0.host() })
        #expect(sites == [series.results.host()] && series.results.scheme == "https")
    }

    // MARK: A cancelled race

    /// The whole year is as if they were not in the list.
    @Test func nothingCountsDownToACancelledRace() {
        let seasons = KnownSeasons(seasons: [Self.season])
        func leaders(_ races: [BigRace]) -> [String] {
            let outlooks: [UpNext] = .timeline(from: date("2027-01-01T00:00:00Z"), limit: 2000) { now in
                seasons.upNext(at: now, bigRaces: races, in: .gmt)
            }
            return outlooks.map { "\($0.now) \($0.bigRace?.race.name ?? "-")" }
        }
        let races = BigRace.bundled
        let names = ["Le Mans", "Silverstone"]
        let cancelled = leaders(races.map { names.contains($0.shortName) ? $0.cancelled : $0 })
        #expect(cancelled == leaders(races.filter { !names.contains($0.shortName) }))
        #expect(!cancelled.contains { $0.contains("Le Mans") || $0.contains("Silverstone") })
    }

    @Test(arguments: [BigRaceReminder.notification, .alarm])
    func noReminderComesForACancelledRace(reminder: BigRaceReminder) {
        let race = BigRace.sample("Long", start: "2030-05-20T15:00:00Z", length: .hours(6))
        let choices = settings { $0.setReminder(reminder, for: race) }
        func plan(_ race: BigRace, record: ReminderRecord = ReminderRecord(), at now: String) -> ReminderPlan {
            ReminderPlan(
                season: self.race("2030-06-10T13:00:00Z"), bigRaces: [race], settings: choices, record: record,
                access: ReminderAccess(canNotify: true, canSetAlarms: true), isOpen: false, now: date(now),
                timeZone: london, locale: Locale(identifier: "en_US"))
        }
        let before = plan(race, at: "2030-05-01T12:00:00Z")
        #expect(before.alarmDate(for: race) != nil || before.notificationDate(for: race) != nil)

        let after = plan(race.cancelled, record: applied(before), at: "2030-05-01T13:00:00Z")
        #expect(after.alarmDate(for: race) == nil && after.notificationDate(for: race) == nil)
        // Whoever counts on an alarm hears why it is gone.
        #expect(after.changes.map(\.text) == (reminder == .alarm ? ["Race, Long: the race is cancelled."] : []))
        #expect(!race.cancelled.isAhead(at: date("2030-05-01T13:00:00Z")))

        let again = plan(race, record: applied(after), at: "2030-05-01T14:00:00Z")
        #expect(again.alarms == before.alarms)
    }

    /// No countdown, and never a weekday that reads as today.
    @Test func whenItIsBesideAGrandPrix() throws {
        let race = try #require(BigRace.Series.wec.races.first { $0.shortName == "São Paulo" })
        func text(_ now: String, _ id: String = "Europe/Paris") -> String {
            var environment = EnvironmentValues()
            environment.locale = Locale(identifier: "en_US")
            environment.timeZone = zone(id)
            return BigRaceOutlook(race: race, now: date(now), timeZone: zone(id)).alsoWhen
                ._resolveText(in: environment).replacing("\u{202F}", with: " ")
        }
        #expect(text("2027-07-08T12:00:00Z") == "Also on Sunday, 4:30 PM")
        #expect(text("2027-07-11T10:00:00Z") == "Also today, 4:30 PM")
        #expect(text("2027-07-11T16:00:00Z") == "Also under way, since 4:30 PM")
        // In Auckland it is on the Monday after the week that it belongs to.
        #expect(text("2027-07-05T00:00:00Z", "Pacific/Auckland") == "Also on Monday, July 12, 2:30 AM")
        #expect(text("2027-07-06T00:00:00Z", "Pacific/Auckland") == "Also on Monday, 2:30 AM")
    }

    // MARK: More reminders than iOS keeps

    /// A Grand Prix on each day from 2 January 2030, and a notification for each and for one more race.
    private func crowded(
        _ race: BigRace, _ other: BigRace? = nil, at now: String, asking reminder: BigRaceReminder = .notification,
        breakBefore: Int = 100
    ) -> ReminderPlan {
        let grandsPrix = (0..<100).map { index in
            let start = date("2030-01-02T13:00:00Z") + Double(index + (index < breakBefore ? 0 : 40)) * 86400
            return Race.sample(
                "Race \(index) Grand Prix", circuit: "c\(index)", times: [.race: start.formatted(.iso8601)])
        }
        let races = [race, other].compactMap(\.self)
        let choices = settings { choices in
            for race in races { choices.setReminder(reminder, for: race) }
        }
        return ReminderPlan(
            season: Season(year: 2030, races: grandsPrix, source: .bundled(Day("2029-12-01")!)), bigRaces: races,
            settings: choices, record: ReminderRecord(),
            access: ReminderAccess(canNotify: true, canSetAlarms: false), isOpen: false, now: date(now),
            timeZone: london, locale: Locale(identifier: "en_US"))
    }

    @Test func theGrandsPrixStayFirst() {
        let race = BigRace.sample("Followed", start: "2030-02-20T15:00:00Z", length: .hours(6)).forFollowersOnly
        let early = crowded(race, at: "2030-01-01T00:00:00Z")
        #expect(early.notifications.count == ReminderPlan.limit && early.left == 37)
        #expect(early.notifications.allSatisfy { !$0.marks.contains(where: \.session.isBigRace) })
        #expect(early.isWaiting(race))
        #expect(early.notifications.last?.body.contains("Open the app to get more") == true)
        // The first one of the four weeks before it says so. The race would pass without a word if nobody opened the
        // app.
        let words = "\nOpen the app, so that it can plan the reminder for Followed."
        #expect(
            early.notifications.filter { $0.body.contains(words) }.map(\.fireDate) == [date("2030-01-24T12:45:00Z")])
        // In time it gets its place: always giving way would lose what somebody asked for.
        let late = crowded(race, at: "2030-01-24T00:00:00Z")
        #expect(late.notifications.count == ReminderPlan.limit)
        #expect(late.notificationDate(for: race) == date("2030-02-20T14:45:00Z"))
        #expect(!late.isWaiting(race) && !late.notifications.contains { $0.body.contains(words) })
    }

    /// After a break of 40 days, nothing in the weeks before the race could ask to open the app.
    @Test func itDoesNotGiveWayWithoutAWord() {
        let race = BigRace.sample("Followed", start: "2030-02-20T10:00:00Z", length: .hours(6)).forFollowersOnly
        let result = crowded(race, at: "2030-01-01T00:00:00Z", breakBefore: 10)
        #expect(result.notificationDate(for: race) == date("2030-02-20T09:45:00Z"))
        #expect(result.notifications.count == ReminderPlan.limit && !result.isWaiting(race))
    }

    /// The next one to move up comes after another race of the series, which nothing would speak of then.
    @Test func noneIsPassedOverAtTheLimit() {
        let race = BigRace.sample("Followed", start: "2030-02-20T15:00:00Z", length: .hours(6)).forFollowersOnly
        // This race and the Grands Prix until 5 March are 64. The next Grand Prix is on 6 March at 13:00.
        let edge = BigRace.sample("Edge", start: "2030-03-06T10:00:00Z", length: .hours(6)).forFollowersOnly
        let result = crowded(race, edge, at: "2030-01-01T00:00:00Z")
        #expect(result.notificationDate(for: race) != nil && result.isWaiting(edge))
        #expect(result.notifications.last?.body.contains("Open the app to get more") == true)
        #expect(result.notifications.last.map { $0.fireDate < edge.span.start } == true)
    }

    /// The notification in the place of an alarm that iOS does not take waits too. The others have theirs.
    @Test func theStandInOfAnAlarmWaits() {
        let race = BigRace.sample("Followed", start: "2030-02-20T15:00:00Z", length: .hours(6)).forFollowersOnly
        let result = crowded(race, at: "2030-01-01T00:00:00Z", asking: .alarm)
        #expect(result.isUnset(race) && result.isWaiting(race) && result.isUnsetNotified)
    }

    /// With every session of 2027, there are more than iOS keeps until the summer.
    @Test(arguments: ["2027-01-01T00:00:00Z", "2027-02-20T00:00:00Z", "2027-03-01T00:00:00Z"])
    func whoFollowsEverythingHearsOfQatar(now: String) throws {
        let qatar = try #require(BigRace.Series.wec.races.first)
        let choices = settings { choices in
            choices.notifies = true
            choices.followed = Set(SessionGroup.allCases)
            choices.setReminder(.notification, for: qatar)
        }
        let result = ReminderPlan(
            season: Self.season, bigRaces: BigRace.Series.wec.races, settings: choices, record: ReminderRecord(),
            access: ReminderAccess(canNotify: true, canSetAlarms: true), isOpen: false, now: date(now),
            timeZone: london, locale: Locale(identifier: "en_US"))
        #expect(result.left > 0)
        let start = try #require(qatar.start.start)
        let asks = result.notifications.first { $0.body.contains("the reminder for \(qatar.name)") }?.fireDate
        #expect((result.notificationDate(for: qatar) == nil) == (asks != nil))
        if let asks { #expect(asks < start && start.timeIntervalSince(asks) < 29 * 86400) }
    }

    /// The next 64 in the order they come, as it was before anybody could follow a series.
    @Test func aRaceThatEverybodySeesKeepsItsPlace() {
        let race = BigRace.sample("Long", start: "2030-02-20T15:00:00Z", length: .hours(24))
        let result = crowded(race, at: "2030-01-01T00:00:00Z")
        #expect(result.notificationDate(for: race) == date("2030-02-20T14:45:00Z"))
        #expect(result.notifications.count == ReminderPlan.limit && result.left == 37)
        #expect(!result.isWaiting(race))
    }
}

extension BigRace {
    fileprivate var forFollowersOnly: BigRace {
        BigRace(
            name: name, shortName: shortName, series: .wec, isForFollowersOnly: true, isCancelled: isCancelled,
            locality: locality, country: country, timeZone: timeZone, coordinates: coordinates, start: start,
            length: length, sources: sources, read: read)
    }

    var cancelled: BigRace {
        BigRace(
            name: name, shortName: shortName, series: series, isForFollowersOnly: isForFollowersOnly,
            isCancelled: true, locality: locality, country: country, timeZone: timeZone, coordinates: coordinates,
            start: start, length: length, sources: sources, read: read)
    }
}
