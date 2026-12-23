import Foundation
import Testing

@testable import ParcFermeKit

struct SeasonMatchingTests {
    private let spring = Race.sample("Spring Grand Prix", circuit: "spring", times: [.race: "2030-03-10T13:00:00Z"])
    private let summer = Race.sample("Summer Grand Prix", circuit: "summer", times: [.race: "2030-06-09T13:00:00Z"])
    private let autumn = Race.sample("Autumn Grand Prix", circuit: "autumn", times: [.race: "2030-09-08T13:00:00Z"])
    private let now = date("2030-01-01T00:00:00Z")

    private func record(_ races: [Race], after old: SeasonRecord? = nil) -> SeasonRecord {
        .updated(old, year: 2030, races: races, at: now)
    }

    @Test func doesNotDependOnTheRoundNumber() {
        #expect(Race.matches(of: [spring, summer, autumn], in: [summer, autumn]) == [1: 0, 2: 1])
    }

    @Test func followsARaceToAnotherCircuit() {
        // As in 2026: another circuit and date, and a longer name.
        let moved = Race.sample(
            "Spring Grand Prix in Summerland", circuit: "other", times: [.race: "2030-10-06T07:00:00Z"])
        #expect(Race.matches(of: [spring, summer], in: [summer, moved]) == [0: 1, 1: 0])
        let season = record([summer, moved]).season(published: [spring, summer])
        #expect(season.races.map(\.name) == ["Summer Grand Prix", "Spring Grand Prix in Summerland"])
        #expect(season.races.allSatisfy { $0.status == .scheduled })
    }

    @Test func followsARaceToAnotherName() {
        let renamed = Race.sample("Printemps Grand Prix", circuit: "spring", times: [.race: "2030-03-10T13:00:00Z"])
        #expect(Race.matches(of: [spring], in: [summer, renamed]) == [0: 1])
    }

    @Test func tellsApartTwoRacesAtOneCircuit() {
        let first = Race.sample("Hill Grand Prix", circuit: "hill", times: [.race: "2030-07-07T13:00:00Z"])
        let second = Race.sample("Valley Grand Prix", circuit: "hill", times: [.race: "2030-07-14T13:00:00Z"])
        #expect(Race.matches(of: [first, second], in: [second]) == [1: 0])
        // Neither name is known, so the nearest date decides.
        let renamed = Race.sample("Lake Grand Prix", circuit: "hill", times: [.race: "2030-07-13T13:00:00Z"])
        #expect(Race.matches(of: [first], in: [second, renamed]) == [0: 1])
    }

    @Test func theAPIWins() {
        let published = Race.sample(
            "Spring Grand Prix", circuit: "spring", zone: "Europe/Rome", note: "Subject to something",
            times: [.practice1: "2030-03-08T10:00:00Z", .race: "2030-03-10T13:00:00Z"])
        let listed = Race.sample(
            "Spring Grand Prix", circuit: "spring",
            times: [.practice1: "2030-03-15T10:00:00Z", .race: "2030-03-17T14:00:00Z"])
        let race = record([listed]).season(published: [published]).races[0]
        #expect(race.sessions == listed.sessions)
        #expect(race.timeZoneID == "Europe/Rome")
        #expect(race.note == "Subject to something")
    }

    @Test func dropsWhatBelongsToTheOldCircuit() {
        let published = Race.sample(circuit: "old", zone: "Europe/Rome", note: "Note", times: [.race: "2030-03-10"])
        let race = record([Race.sample(circuit: "new", times: [.race: "2030-03-10"])]).season(published: [published])
            .races[
                0]
        #expect(race.timeZoneID == nil && race.note == nil)
    }

    @Test func aPublishedTimeFillsAMissingOneOnlyOnTheSameDate() {
        let published = Race.sample(
            zone: "America/Los_Angeles",
            times: [.qualifying: "2030-11-22T04:00:00Z", .race: "2030-11-23T04:00:00Z"])
        // November 22 at the venue, and November 23 in UTC. The API could mean either.
        for day in ["2030-11-22", "2030-11-23"] {
            let race = record([Race.sample(times: [.race: day])]).season(published: [published]).races[0]
            #expect(race.sessions == published.sessions)
        }
        let moved = Race.sample(times: [.qualifying: "2030-11-29", .race: "2030-11-30"])
        #expect(record([moved]).season(published: [published]).races[0].sessions == moved.sessions)
    }

    @Test func aMissingRaceIsNotCalledCancelled() {
        let old = record([spring, summer, autumn])
        let new = record([spring, autumn], after: old)
        let races = new.season(published: []).races
        #expect(races.map(\.name) == ["Spring Grand Prix", "Summer Grand Prix", "Autumn Grand Prix"])
        #expect(races.map(\.status) == [.scheduled, .notConfirmed, .scheduled])
        // The same when only the published calendar has it, on a first launch in the middle of a season.
        #expect(
            record([spring, autumn]).season(published: [spring, summer, autumn]).races.map(\.status)
                == [.scheduled, .notConfirmed, .scheduled])
    }

    @Test func aRaceIsCancelledWhenTheAPISaysSoAndUntilItIsBack() {
        var gone = record([spring, autumn], after: record([spring, summer, autumn]))
        gone.cancelled = [CancelledRace(name: "Summer Grand Prix", circuitName: "summer circuit")]
        #expect(gone.season(published: [summer]).races.map(\.status) == [.scheduled, .cancelled, .scheduled])

        let still = record([spring, autumn], after: gone)
        #expect(still.season(published: []).races.map(\.status) == [.scheduled, .cancelled, .scheduled])

        let back = record([spring, summer, autumn], after: still)
        #expect(back.dropped.isEmpty)
        #expect(back.season(published: []).races.map(\.status) == [.scheduled, .scheduled, .scheduled])
    }

    @Test func anOldFlagEndsWhenTheRaceIsBack() {
        var gone = record([spring], after: record([spring, summer]))
        gone.cancelled = [CancelledRace(name: summer.name, circuitName: summer.circuitName)]
        let goneAgain = record([spring], after: record([spring, summer], after: gone))
        #expect(goneAgain.season(published: []).races.map(\.status) == [.scheduled, .notConfirmed])
    }

    @Test func aFlagIsForOneRaceWhenTwoShareACircuit() {
        let hill = Race.sample("Hill Grand Prix", circuit: "hill", times: [.race: "2030-07-07T13:00:00Z"])
        let valley = Race.sample("Valley Grand Prix", circuit: "hill", times: [.race: "2030-07-14T13:00:00Z"])
        var gone = record([spring], after: record([spring, hill, valley]))
        gone.cancelled = [CancelledRace(name: hill.name, circuitName: hill.circuitName)]
        #expect(gone.season(published: []).races.map(\.status) == [.scheduled, .cancelled, .notConfirmed])
    }

    @Test func aFlagUnderAnotherNameCountsForTheOnlyRaceThere() {
        var gone = record([spring])
        gone.cancelled = [CancelledRace(name: "Sommer Grand Prix", circuitName: summer.circuitName)]
        #expect(gone.season(published: [spring, summer]).races.map(\.status) == [.scheduled, .cancelled])
    }

    @Test func noPublishedTimeFollowsARaceToAnotherCircuit() {
        let published = Race.sample(
            circuit: "old", times: [.qualifying: "2030-03-09T13:00:00Z", .race: "2030-03-10T13:00:00Z"])
        for time in ["2030-03-10T07:00:00Z", "2030-03-10"] {
            let moved = Race.sample(circuit: "new", times: [.race: time])
            #expect(record([moved]).season(published: [published]).races[0].sessions == moved.sessions)
        }
    }

    @Test func theRestOfTheWeekendIsAddedToARaceListedAlone() {
        let published = Race.sample(times: [.qualifying: "2030-03-09T13:00:00Z", .race: "2030-03-10T13:00:00Z"])
        let later = Race.sample(times: [.race: "2030-03-10T13:03:00Z"])
        let sessions = record([later]).season(published: [published]).races[0].sessions
        #expect(sessions == [published.sessions[0], later.sessions[0]])
    }
}
