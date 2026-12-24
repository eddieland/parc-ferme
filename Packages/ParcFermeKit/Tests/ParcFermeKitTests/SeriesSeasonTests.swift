import Foundation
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
}

extension BigRace {
    fileprivate var cancelled: BigRace {
        BigRace(
            name: name, shortName: shortName, series: series, isForFollowersOnly: isForFollowersOnly,
            isCancelled: true, locality: locality, country: country, timeZone: timeZone, start: start, length: length,
            sources: sources, read: read)
    }
}
