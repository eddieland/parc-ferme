import Foundation
import Testing

@testable import ParcFermeKit

/// The questions on the evening before.
struct AlarmOfferTests: AlarmPlanning {
    private func evening(_ change: ((inout ReminderSettings) -> Void)? = nil) -> ReminderSettings {
        settings { settings in
            settings.offersInEvening = true
            change?(&settings)
        }
    }

    @Test func asksOnceInTheEveningBefore() throws {
        let season = race(atNight)
        #expect(offers(plan(season, settings())).isEmpty)
        let first = plan(season, evening())
        let offer = try #require(offers(first).first)
        #expect(offers(first).count == 1)
        #expect(offer.kind == .offer)
        #expect(offer.fireDate == date("2030-03-09T20:00:00Z"))
        #expect(offer.title == "Set an alarm for the race?")
        #expect(
            offer.body == "Example Grand Prix: Saturday night, at 1:00\u{202F}AM on Sunday, March 10. "
                + "The alarm would ring at 12:45\u{202F}AM.")
        #expect(offer.offered == [reference(season)])
        #expect(offers(plan(season, evening(), record: applied(first), at: "2030-03-09T20:01:00Z")).isEmpty)
    }

    @Test func doesNotAskAboutWhatHasAnAnswer() {
        let season = race(atNight)
        for answer in [true, false] {
            let answered = evening { $0.answer(answer, for: reference(season)) }
            #expect(offers(plan(season, answered)).isEmpty)
        }
        #expect(offers(plan(season, evening { $0.offersAlarms = false })).isEmpty)
    }

    @Test func asksLaterIfTheUsualTimeHasPassed() {
        let season = race(atNight)
        #expect(
            offers(plan(season, evening(), at: "2030-03-09T20:30:00Z")).map(\.fireDate)
                == [date("2030-03-09T21:00:00Z")])
        #expect(offers(plan(season, evening(), at: "2030-03-09T22:45:00Z")).isEmpty)
    }

    @Test func asksOnceForAllSessionsOfANight() throws {
        let season = Season.sample(
            .sample(times: [.sprint: "2030-03-09T01:00:00Z", .qualifying: "2030-03-09T05:00:00Z", .race: atNight]))
        let result = offers(plan(season, evening()))
        #expect(result.map(\.kind) == [.offers, .offer])
        let first = try #require(result.first)
        #expect(first.title == "Set 2 alarms for tonight?")
        #expect(first.fireDate == date("2030-03-08T20:00:00Z"))
        #expect(first.offered.map(\.kind) == [.sprint, .qualifying])
        #expect(first.body.contains("Friday night, at 1:00\u{202F}AM on Saturday, March 9"))
        #expect(first.body.contains("Saturday, March 9, at 5:00\u{202F}AM"))
    }
}
