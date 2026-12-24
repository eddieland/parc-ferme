import Foundation
import Testing

@testable import ParcFermeKit

struct NightTextTests {
    private let english = Locale(identifier: "en_US")

    @Test(arguments: [
        ("2030-03-10T00:00:00Z", "Saturday night, at 12:00\u{202F}AM on Sunday, March 10"),
        ("2030-03-10T04:59:00Z", "Saturday night, at 4:59\u{202F}AM on Sunday, March 10"),
        ("2030-03-10T05:00:00Z", "Sunday, March 10, at 5:00\u{202F}AM"),
        ("2030-03-10T23:30:00Z", "Sunday, March 10, at 11:30\u{202F}PM"),
    ])
    func namesTheNightItBelongsTo(time: String, text: String) {
        #expect(date(time).nightText(in: .gmt, locale: english) == text)
    }

    /// In New York on March 14, 2027 the clocks go from 2:00 to 3:00, and on November 7 from 2:00 back to 1:00.
    @Test(arguments: [
        ("2027-03-14T07:30:00Z", "Saturday night, at 3:30\u{202F}AM on Sunday, March 14"),
        ("2027-11-07T05:30:00Z", "Saturday night, at 1:30\u{202F}AM on Sunday, November 7"),
        ("2027-11-07T06:30:00Z", "Saturday night, at 1:30\u{202F}AM on Sunday, November 7"),
        ("2027-11-07T09:30:00Z", "Saturday night, at 4:30\u{202F}AM on Sunday, November 7"),
    ])
    func isRightWhenTheClocksChange(time: String, text: String) {
        #expect(date(time).nightText(in: zone("America/New_York"), locale: english) == text)
    }

    /// The same words and the same rule, for a place that shows the time already.
    @Test func theNightAloneHasTheSameName() {
        for minute in stride(from: 0, to: 24 * 60, by: 30) {
            let time = date("2030-03-10T00:00:00Z") + Double(minute * 60)
            let night = time.nightName(in: .gmt, locale: english)
            #expect(night == (minute < 5 * 60 ? "Saturday night" : nil))
            #expect(time.nightText(in: .gmt, locale: english).hasPrefix(night ?? "Sunday, March 10"))
        }
    }

    @Test func theRingHasADayIfItIsAnother() {
        let start = date("2030-03-10T00:05:00Z")
        #expect(
            date("2030-03-09T23:50:00Z").ringText(before: start, in: .gmt, locale: english)
                == "11:50\u{202F}PM on Saturday")
        #expect(date("2030-03-10T00:00:00Z").ringText(before: start, in: .gmt, locale: english) == "12:00\u{202F}AM")
    }
}
