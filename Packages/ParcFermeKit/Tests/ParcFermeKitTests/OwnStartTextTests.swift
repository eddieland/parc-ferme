import SwiftUI
import Testing

@testable import ParcFermeKit

/// How a start that the person has set differs from an official one. The official race is on Sunday, May 5, at 1 PM.
@MainActor
struct OwnStartTextTests {
    private let official = "2030-05-05T13:00:00Z"

    private func string(_ text: Text?) throws -> String {
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "en_US")
        environment.timeZone = .gmt
        return try #require(text)._resolveText(in: environment).replacing("\u{202F}", with: " ")
    }

    private func season(_ own: String?, official: String) -> Season {
        let season = Season(
            year: 2030, races: [.sample(times: [.race: official])], source: .api(date("2030-05-01T09:10:00Z")))
        var choices = SessionChoices()
        choices.setStart(
            own.map(date), of: .race, in: season.races[0], of: season)
        return season.with(choices)
    }

    @Test(arguments: [
        ("2030-05-02", "Sun, May 5, 2:30 PM"), ("2030-05-04", "Tomorrow, 2:30 PM"), ("2030-05-05", "Today, 2:30 PM"),
    ])
    func theWidgetsMarkIt(today: String, spoken: String) throws {
        let own = season("2030-05-05T14:30:00Z", official: official)
        let outlook = own.outlook(at: date(today + "T08:00:00Z"), in: .gmt)
        #expect(try string(outlook.spokenTitle) == "Race, your own time")
        let written = try string(outlook.when)
        // The pencil is an image in the text.
        #expect(written != spoken && written.hasSuffix("2:30 PM"), "\(written)")
        #expect(try string(outlook.spokenWhen) == "\(spoken), your own time")
        let plain = season(nil, official: "2030-05-05T14:30:00Z").outlook(at: date(today + "T08:00:00Z"), in: .gmt)
        // The system joins a date and a time in its own way.
        let official = spoken.replacing("May 5, ", with: "May 5 at ")
        #expect(try string(plain.when) == official)
        #expect(try string(plain.spokenWhen) == official)
    }

    @Test func everyListSaysIt() throws {
        let own = season("2030-05-05T14:30:00Z", official: official)
        let outlook = own.outlook(at: date("2030-05-05T08:00:00Z"), in: .gmt)
        let item = try #require(outlook.schedule(of: own.races[0]).first)
        #expect(try string(item.timeText(in: .gmt)) != "2:30 PM")
        #expect(try string(item.description(in: .gmt)) == "Race, Sunday, May 5, 2:30 PM, your own time, next")
        #expect(try string(outlook.startTime) != "2:30 PM")
        #expect(try string(outlook.spokenStartTime) == "2:30 PM, your own time")
    }

    @Test(arguments: [
        ("2030-05-05T14:30:00Z", "2030-05-05T13:00:00Z", "1:00 PM"),
        ("2030-05-06T14:30:00Z", "2030-05-05T13:00:00Z", "Sun, May 5 at 1:00 PM"),
        ("2030-05-05T14:30:00Z", "2030-05-05", "not known"),
    ])
    func theOfficialTimeStandsBesideIt(own: String, official: String, text: String) throws {
        let session = season(own, official: official).races[0].sessions[0]
        #expect(try string(session.own?.officialText(in: .gmt, beside: session)) == text)
    }

    /// Also hours after the session should have begun, by the later one of both starts.
    @Test(arguments: [
        ("2030-05-06T12:00:00Z", true, true), ("2030-05-06T14:00:00Z", false, true),
        ("2030-05-06T15:00:00Z", false, false),
    ])
    func canBeSetForADay(now: String, official: Bool, own: Bool) {
        let races = [nil, "2030-05-05T14:30:00Z"].map { season($0, official: self.official).races[0] }
        #expect(races.map { $0.canSetStart(of: $0.sessions[0], at: date(now)) } == [official, own])
    }

    @Test func aCancelledRaceHasNoStartToSet() {
        var race = Race.sample(times: [.race: official])
        race.status = .cancelled
        #expect(!race.canSetStart(of: race.sessions[0], at: date("2030-05-01T08:00:00Z")))
    }

    /// The picker begins in the middle of the day at the track, wherever the person is.
    @Test func withoutATimeThePickerBeginsAtNoon() {
        let race = Race.sample(zone: "Asia/Tokyo", times: [.race: "2030-05-05"])
        #expect(race.startToSet(for: race.sessions[0]) == date("2030-05-05T03:00:00Z"))
    }
}
