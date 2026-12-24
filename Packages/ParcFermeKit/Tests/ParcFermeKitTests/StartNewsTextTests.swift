import Foundation
import Testing

@testable import ParcFermeKit

/// The words for a start that has moved. The race was on Sunday at 3 PM in London, and it is Friday noon.
struct StartNewsTextTests: AlarmPlanning {
    private static let old = "2030-03-10T15:00:00Z"
    private let old = Self.old
    private let friday = "2030-03-08T12:00:00Z"

    /// A day without a time is the one at the venue. Another one is worth a word, and the same one is not.
    @Test(arguments: [
        ("2030-03-10", Self.old, "it starts Sunday, March 10, at 3:00 PM."),
        ("2030-03-09", Self.old, "it starts Sunday, March 10, at 3:00 PM, not Saturday, March 9."),
        (Self.old, "2030-03-10", "it is on Sunday, March 10. The time is not known yet."),
        ("2030-03-09", "2030-03-10", "it is on Sunday, March 10, not Saturday, March 9. The time is not known yet."),
    ])
    func saysWhichDayItWas(before: String, now: String, text: String) throws {
        let race = Race.sample(times: [.race: now])
        let from = Race.sample(times: [.race: before])
        let session = SessionReference(year: 2030, race: race, kind: .race)
        let season = Season(
            year: 2030, races: [race], source: .api(date(friday)),
            moves: [StartMove(session: session, from: StartState(of: .race, in: from), noticed: date(friday) - 60)])
        let news = try #require(plan(season, settings()).news.first)
        #expect(news.text.replacing("\u{202F}", with: " ") == "Example Grand Prix: " + text)
    }

    @Test func aSessionThatWasDroppedTakesPlaceAfterAll() {
        let race = Race.sample(times: [.race: old])
        let session = SessionReference(year: 2030, race: race, kind: .race)
        let back = Season(
            year: 2030, races: [race], source: .api(date(friday)),
            moves: [StartMove(session: session, from: .dropped, noticed: date(friday) - 60)])
        #expect(plan(back, settings()).news.map(\.title) == ["Race takes place after all"])
        let gone = Season(
            year: 2030, races: [.sample(times: [.qualifying: "2030-03-09T15:00:00Z"])], source: .api(date(friday)),
            moves: [StartMove(session: session, from: .at(date(old)), noticed: date(friday) - 60)])
        #expect(plan(gone, settings()).news.map(\.title) == ["Race is off"])
    }

    @Test func aRaceThatIsNotConfirmedSaysSo() {
        var race = Race.sample(times: [.race: "2030-03-10T16:00:00Z"])
        race.status = .notConfirmed
        let season = Season(
            year: 2030, races: [race], source: .api(date(friday)),
            moves: [
                StartMove(
                    session: SessionReference(year: 2030, race: race, kind: .race), from: .at(date(old)),
                    noticed: date(friday) - 60)
            ])
        #expect(plan(season, settings()).news.first?.text.hasSuffix("The race is not confirmed.") == true)
    }
}
