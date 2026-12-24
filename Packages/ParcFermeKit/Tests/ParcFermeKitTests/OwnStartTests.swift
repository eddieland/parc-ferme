import Foundation
import Testing

@testable import ParcFermeKit

private let official = "2030-03-10T15:00:00Z"

/// A start that the person has set, in what the app and its widgets read.
struct OwnStartTests {
    private let device = Device("2030-03-08T12:00:00Z", published: [])

    private func race(_ time: String?) -> Race { .sample(times: [.race: time ?? "2030-03-10"]) }

    private func serve(_ race: Race?, cancelled: [Race] = [], after wait: TimeInterval = 24 * 3600) async {
        device.now += wait
        let other = Race.sample("Other Grand Prix", circuit: "other", times: [.race: "2030-06-16T15:00:00Z"])
        device.serve(2030, [race, other].compactMap(\.self), cancelled: cancelled)
        #expect(await device.updater.refresh())
    }

    private var season: Season? { device.store.season(at: device.now) }
    private var session: Session? { season?.races.first?.sessions.first }

    private func set(_ start: String?) throws {
        let season = try #require(season)
        try device.store.choices.change { choices in
            choices.setStart(start.map(date), of: .race, in: season.races[0], of: season)
        }
    }

    /// The person sets their start while the answer with another one is on its way.
    @Test func aRequestUnderWayCounts() async throws {
        await serve(race(official), after: 0)
        let shown = try #require(season)
        await serve(race("2030-03-10T14:00:00Z"))
        // It counts from when the source was asked, which was before the tap.
        device.now += 5
        try device.store.choices.change { choices in
            choices.setStart(date("2030-03-10T16:30:00Z"), of: .race, in: shown.races[0], of: shown)
        }
        #expect(session?.time == .at(date("2030-03-10T14:00:00Z")))
        #expect(session?.own == nil)
    }

    @Test func takesThePlaceOfTheOfficialOne() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        #expect(session?.time == .at(date("2030-03-10T16:30:00Z")))
        #expect(session?.own?.official == date(official))
        #expect(session?.earlier == nil)
        // In the widgets and in what the reminders are planned from too.
        #expect(device.store.outlooks(from: device.now).first?.session?.start == date("2030-03-10T16:30:00Z"))
        #expect(try device.store.readableSeason(at: device.now)?.races.first?.sessions.first == session)
        // The calendar itself stays the official one.
        #expect(device.store.season(year: 2030)?.races.first?.sessions.first?.own == nil)
        try set(nil)
        #expect(session?.time == .at(date(official)) && session?.own == nil)
        #expect(try device.store.choices.choices() == SessionChoices())
    }

    @Test func setTwiceItStillKnowsTheOfficialOne() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        try set("2030-03-11T10:00:00Z")
        #expect(session?.time.start == date("2030-03-11T10:00:00Z") && session?.own?.official == date(official))
        // The official time is not a time of one's own.
        try set(official)
        #expect(session?.own == nil)
        #expect(try device.store.choices.choices() == SessionChoices())
    }

    /// The same calendar again changes nothing. Another start ends it, also if that is the person's or goes back.
    @Test(arguments: ["2030-03-10T14:00:00Z", "2030-03-10T16:30:00Z", "2030-03-11T10:00:00Z", nil])
    func endsWhenTheSourceSaysSomethingElse(new: String?) async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        await serve(race(official))
        #expect(session?.own != nil)
        await serve(race(new))
        #expect(session?.own == nil)
        #expect(session?.time.start == new.map(date))
        await serve(race(official), after: 6 * 3600)
        #expect(session?.own == nil && session?.time.start == date(official))
    }

    @Test func endsWhenTheRaceIsCancelled() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        await serve(nil, cancelled: [race(official)])
        let race = try #require(season?.races.first)
        #expect(race.status == .cancelled && race.sessions.first?.own == nil)
    }

    /// The race is missing from the list, and nobody says that it is cancelled.
    @Test func staysWhenTheRaceIsNotConfirmed() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        await serve(nil)
        #expect(season?.races.first?.status == .notConfirmed && session?.own != nil)
    }

    @Test func standsInForATimeThatIsNotKnown() async throws {
        await serve(race(nil), after: 0)
        try set("2030-03-10T16:30:00Z")
        #expect(session?.time.start == date("2030-03-10T16:30:00Z"))
        #expect(session?.own != nil && session?.own?.official == nil)
        await serve(race(official))
        #expect(session?.time.start == date(official) && session?.own == nil)
    }

    /// The calendar forgets a move after a week. The start that it ended does not come back then.
    @Test func whatHasEndedStaysSo() async throws {
        device.now = date("2030-02-20T12:00:00Z")
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        await serve(race("2030-03-10T14:00:00Z"))
        await serve(race(official))
        let ended = try #require(season)
        try device.store.choices.change { $0.forgetOldStarts(in: ended, at: device.now) }
        await serve(race(official), after: 7.5 * 24 * 3600)
        #expect(season?.moves.isEmpty == true)
        #expect(session?.own == nil)
        let later = try #require(season)
        try device.store.choices.change { $0.forgetOldStarts(in: later, at: device.now) }
        #expect(try device.store.choices.choices() == SessionChoices())
    }

    @Test func isForgottenAWeekAfterTheSession() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        for (now, isKept) in [("2030-03-17T16:00:00Z", true), ("2030-03-17T17:00:00Z", false)] {
            let season = try #require(season)
            try device.store.choices.change { $0.forgetOldStarts(in: season, at: date(now)) }
            #expect(try (device.store.choices.choices() != SessionChoices()) == isKept)
        }
    }

    @Test func followsARaceThatIsRenamed() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        await serve(.sample("Example Grand Prix in Town", times: [.race: official]))
        #expect(session?.own != nil)
        try set(nil)
        #expect(session?.own == nil)
        #expect(try device.store.choices.choices() == SessionChoices())
    }

    /// The watch gets the choice at once and its calendar only later.
    @Test func anOlderCalendarEndsNothing() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-10T16:30:00Z")
        let choices = try device.store.choices.choices()
        let old = Season(
            year: 2030, races: [race("2030-03-10T13:00:00Z")], source: .api(date("2030-03-07T12:00:00Z")))
        #expect(old.with(choices).races[0].sessions[0].time.start == date("2030-03-10T16:30:00Z"))
    }

    /// The source is asked around both times: it can still correct itself.
    @Test func bothStartsCountForTheChecks() async throws {
        await serve(race(official), after: 0)
        try set("2030-03-11T15:00:00Z")
        let starts = try #require(season?.races.first?.starts.map(\.earliest))
        #expect(Set(starts) == [date(official), date("2030-03-11T15:00:00Z")])
    }

    @Test func aDamagedFileIsNoChoice() async throws {
        await serve(race(official), after: 0)
        try device.write("{", to: "session-choices.json")
        #expect(try device.store.choices.choices() == SessionChoices())
        #expect(session?.time.start == date(official))
    }

    /// Before the first unlock after a restart. An alarm must not go back to the official time then.
    @Test func aFileThatCannotBeReadStopsThePlan() async throws {
        await serve(race(official), after: 0)
        try FileManager.default.createDirectory(
            at: device.folder.url.appending(path: "session-choices.json"), withIntermediateDirectories: true)
        #expect(throws: CocoaError.self) { try device.store.readableSeason(at: device.now) }
    }
}
