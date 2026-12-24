import SwiftUI
import Testing

@testable import ParcFermeKit

/// What is written beside a start that has moved, and what VoiceOver says. The race is on Sunday, May 5, at 1 PM.
@MainActor
struct MovedStartTextTests {
    private func string(_ text: Text?, in timeZone: TimeZone = .gmt) throws -> String {
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "en_US")
        environment.timeZone = timeZone
        return try #require(text)._resolveText(in: environment).replacing("\u{202F}", with: " ")
    }

    private func season(
        from old: String, status: Race.Status = .scheduled, time: String = "2030-05-05T13:00:00Z",
        checked: String = "2030-05-01T09:10:00Z"
    ) -> Season {
        var race = Race.sample(times: [.race: time])
        race.status = status
        let move = StartMove(
            session: SessionReference(year: 2030, race: race, kind: .race), from: .at(date(old)),
            noticed: date("2030-04-30T09:00:00Z"))
        return Season(year: 2030, races: [race], source: .api(date(checked)), moves: [move])
    }

    @Test(arguments: [
        // Later that day, seen some days before, on the day before and on the day itself.
        (
            "2030-05-05T15:00:00Z", "2030-05-02",
            ["Sun, May 5, 3:00 PM 1:00 PM", "Sun, 3:00 PM 1:00 PM", "3:00 PM 1:00 PM"]
        ),
        (
            "2030-05-05T15:00:00Z", "2030-05-04",
            ["Tomorrow, 3:00 PM 1:00 PM", "Sun, 3:00 PM 1:00 PM", "3:00 PM 1:00 PM"]
        ),
        ("2030-05-05T15:00:00Z", "2030-05-05", ["Today, 3:00 PM 1:00 PM", "3:00 PM 1:00 PM", "3:00 PM 1:00 PM"]),
        // On another day.
        (
            "2030-05-04T13:00:00Z", "2030-05-02",
            ["Sun, May 5, Sat 1:00 PM 1:00 PM", "Sun, Sat 1:00 PM 1:00 PM", "Sat Sun 1:00 PM"]
        ),
        // A week before, where the weekday would say nothing.
        (
            "2030-04-28T13:00:00Z", "2030-05-02",
            ["Sun, May 5, Apr 28 1:00 PM", "Sun, Apr 28 1:00 PM", "Apr 28 Sun 1:00 PM"]
        ),
    ])
    func theOldStartComesFirst(old: String, today: String, texts: [String]) throws {
        let outlook = season(from: old).outlook(at: date(today + "T08:00:00Z"), in: .gmt)
        let lengths = [SessionOutlook.WhenLength.full, .shortDay, .compact]
        #expect(try lengths.map { try string(outlook.when($0)) } == texts)
        #expect(try !string(outlook.when(.newOnly)).contains("3:00"))
    }

    @Test(arguments: [
        ("2030-05-05T15:00:00Z", "3:00 PM"), ("2030-05-04T13:00:00Z", "Saturday, May 4 at 1:00 PM"),
        ("2030-04-28T13:00:00Z", "Sunday, April 28 at 1:00 PM"),
    ])
    func voiceOverSaysWhatHasMoved(old: String, spoken: String) throws {
        let outlook = season(from: old).outlook(at: date("2030-05-02T08:00:00Z"), in: .gmt)
        let said = try string(outlook.spokenWhen)
        #expect(said == "Sun, May 5 at 1:00 PM, moved from \(spoken)")
        let race = try #require(outlook.session?.race)
        let row = try #require(outlook.schedule(of: race).last)
        #expect(try string(row.description(in: .gmt)) == "Race, Sunday, May 5, 1:00 PM, moved from \(spoken), next")
    }

    @Test func aRowHasTheOldStartFirst() throws {
        func row(_ old: String, isCompact: Bool) throws -> String {
            let outlook = season(from: old).outlook(at: date("2030-05-02T08:00:00Z"), in: .gmt)
            let race = try #require(outlook.session?.race)
            return try string(outlook.schedule(of: race).last?.timeText(in: .gmt, isCompact: isCompact))
        }
        #expect(try row("2030-05-05T15:00:00Z", isCompact: true) == "3:00 PM 1:00 PM")
        #expect(try row("2030-05-04T13:00:00Z", isCompact: false) == "Sat 1:00 PM 1:00 PM")
        #expect(try row("2030-05-04T13:00:00Z", isCompact: true) == "Sat 1:00 PM")
        #expect(try row("2030-04-28T13:00:00Z", isCompact: true) == "Apr 28 1:00 PM")
    }

    /// In Los Angeles the new start is on Sunday morning, and the old one was on Saturday evening.
    @Test func theDayIsTheViewers() throws {
        let losAngeles = zone("America/Los_Angeles")
        let outlook = season(from: "2030-05-05T05:00:00Z").outlook(at: date("2030-05-02T20:00:00Z"), in: losAngeles)
        #expect(try string(outlook.when(.compact), in: losAngeles) == "Sat Sun 6:00 AM")
        #expect(try string(outlook.when(.shortDay), in: losAngeles) == "Sun, Sat 10:00 PM 6:00 AM")
    }

    /// Weeks away and without a countdown, a weekday alone would be taken for this week's.
    @Test func aDayFarAwayKeepsItsDate() throws {
        let far = season(from: "2030-05-05T15:00:00Z", status: .notConfirmed)
            .outlook(at: date("2030-04-30T10:00:00Z") - 14 * 86400, in: .gmt)
        #expect(far.countdown == nil)
        #expect(try string(far.when(.shortDay)) == "Sun, May 5 at 1:00 PM")
        #expect(try string(far.when(.compact)) == "Sun, May 5 at 1:00 PM")
        let near = season(from: "2030-05-05T15:00:00Z", status: .notConfirmed)
            .outlook(at: date("2030-05-01T10:00:00Z"), in: .gmt)
        #expect(try string(near.when(.shortDay)) == "Sun, 3:00 PM 1:00 PM")
    }

    @Test func aStartThatIsUnknownAgainShowsTheOldOne() throws {
        let outlook = season(from: "2030-05-05T15:00:00Z", time: "2030-05-05")
            .outlook(at: date("2030-05-05T08:00:00Z"), in: .gmt)
        #expect(try string(outlook.when) == "Sun, May 5, 3:00 PM")
        #expect(try string(outlook.when(.compact)) == "Sun, 3:00 PM")
        #expect(try string(outlook.when(.newOnly)) == "Sun, May 5")
    }

    @Test func aCancelledRaceShowsNoOldStart() {
        let cancelled = season(from: "2030-05-05T15:00:00Z", status: .cancelled)
        let schedule = cancelled.outlook(at: date("2030-05-02T08:00:00Z"), in: .gmt).schedule(of: cancelled.races[0])
        #expect(schedule.map(\.movedFrom) == [nil])
    }

    /// Also in a race that is not confirmed, where no session counts as over.
    @Test func theOldStartGoesWhenTheSessionStarts() {
        let season = season(from: "2030-05-05T15:00:00Z", status: .notConfirmed)
        func movedFrom(at now: String) -> Date? {
            season.outlook(at: date(now), in: .gmt).schedule(of: season.races[0])[0].movedFrom
        }
        #expect(movedFrom(at: "2030-05-05T12:59:00Z") != nil)
        #expect(movedFrom(at: "2030-05-05T13:00:00Z") == nil)
    }

    @Test(arguments: [
        ("2030-05-05T07:10:00Z", "Checked 7:10 AM", "7:10 AM"), ("2030-05-04T21:10:00Z", "Checked Sat 9:10 PM", "Sat"),
        ("2030-04-27T21:10:00Z", "Checked Apr 27 at 9:10 PM", "Apr 27"),
    ])
    func saysWhenItWasChecked(checked: String, text: String, brief: String) throws {
        let outlook = season(from: "2030-05-05T15:00:00Z", checked: checked)
            .outlook(at: date("2030-05-05T08:00:00Z"), in: .gmt)
        #expect(try string(outlook.checkOfToday) == text)
        #expect(try string(outlook.briefCheckOfToday).hasSuffix(brief))
    }

    /// An entry in the timeline for each moment at which a text changes by itself.
    @Test func theTimelineHasEveryChange() {
        func changes(_ season: Season, from now: String) -> [Date] {
            [SessionOutlook].timeline(from: date(now), limit: 20) { season.outlook(at: $0, in: .gmt) }.map(\.now)
        }
        // The end of the news, a week after it was noticed.
        let late = season(from: "2030-05-10T15:00:00Z", time: "2030-05-10T13:00:00Z")
        #expect(changes(late, from: "2030-05-02T08:00:00Z").contains(date("2030-05-07T09:00:00Z")))
        #expect(late.changes(from: date("2030-05-06T20:00:00Z"), in: .gmt).contains(date("2030-05-07T09:00:00Z")))
        // The day of a session without a time begins.
        let unknown = season(from: "2030-05-05T15:00:00Z", time: "2030-05-05")
        #expect(changes(unknown, from: "2030-05-02T08:00:00Z").contains(date("2030-05-05T00:00:00Z")))
        // A session that runs past midnight.
        let night = season(from: "2030-05-05T21:00:00Z", time: "2030-05-05T23:00:00Z")
        #expect(changes(night, from: "2030-05-05T22:00:00Z").contains(date("2030-05-06T00:00:00Z")))
    }
}
