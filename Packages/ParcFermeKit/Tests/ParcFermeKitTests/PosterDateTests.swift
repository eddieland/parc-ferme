import SwiftUI
import Testing

@testable import ParcFermeKit

/// The month above the day at the left of a row, and what is left to say beside it.
@MainActor
struct PosterDateTests {
    /// Languages of the iPhone with long short months, and with other letters, capitals or figures.
    nonisolated private static let locales = [
        "en_US", "ar_EG", "ca_ES", "cs_CZ", "de_DE", "el_GR", "es_MX", "fi_FI", "fr_CA", "fr_FR", "he_IL", "hi_IN",
        "hr_HR", "hu_HU", "id_ID", "ja_JP", "kk_KZ", "ko_KR", "lt_LT", "ml_IN", "nl_NL", "or_IN", "pl_PL", "pt_BR",
        "ro_RO", "ru_RU", "sk_SK", "te_IN", "th_TH", "tr_TR", "uk_UA", "vi_VN", "zh_Hans_CN",
    ]

    private func noon(_ day: String) -> Date { Day(day)!.noon(in: .gmt) }

    private func view(_ day: Date?, _ locale: Locale = Locale(identifier: "en_US")) -> some View {
        PosterDate(day: day)
            .environment(\.locale, locale)
            .environment(\.timeZone, .gmt)
            .foregroundStyle(Theme.lime.text)
            .tint(Theme.lime.accent)
    }

    // MARK: The month

    @Test(arguments: [
        ("en_US", "2027-03-21", "MAR"), ("fi_FI", "2027-03-21", "MAALIS"), ("de_DE", "2027-03-21", "MÄR"),
        // A dotted capital, and one without its accent.
        ("tr_TR", "2027-04-04", "NİS"), ("el_GR", "2027-03-21", "ΜΑΡ"),
    ])
    func theMonthIsInTheLanguagesOwnCapitals(locale: String, day: String, month: String) {
        #expect(PosterDate.month(of: noon(day), in: .gmt, locale: Locale(identifier: locale)) == month)
    }

    @Test func theMonthIsTheViewers() {
        let start = date("2027-04-01T02:00:00Z")
        let locale = Locale(identifier: "en_US")
        #expect(PosterDate.month(of: start, in: .gmt, locale: locale) == "APR")
        #expect(PosterDate.month(of: start, in: zone("America/New_York"), locale: locale) == "MAR")
    }

    @Test(arguments: locales)
    func nothingIsCutInAnyLanguage(id: String) throws {
        for month in 1...12 {
            let day = noon("2027-\(month < 10 ? "0" : "")\(month)-28")
            let view = view(day, Locale(identifier: id))
            #expect(try !isTruncated(view, in: CGSize(width: 64, height: 60)), "\(id), \(month)")
        }
    }

    // MARK: How it looks

    private struct Area {
        let rows: ClosedRange<Int>
        let columns: ClosedRange<Int>
    }

    /// The pixels that a colour fills.
    private func area(of color: Color, in view: some View) throws -> Area? {
        // Four pixels for each point, and room around it, so that nothing is left out.
        let margin = 20
        let width = 64 + 2 * margin
        let drawn = try pixels(
            of: view.frame(width: 64, height: 60).padding(Double(margin))
                .scaleEffect(4).frame(width: Double(width) * 4, height: Double(60 + 2 * margin) * 4))
        let expected = color.resolve(in: EnvironmentValues())
        let found = drawn.indices.filter { drawn[$0].w == 255 && isClose(drawn[$0], to: expected) }
        let (rows, columns) = (found.map { $0 / (width * 4) }, found.map { $0 % (width * 4) })
        guard let top = rows.min(), let bottom = rows.max(), let left = columns.min(), let right = columns.max() else {
            return nil
        }
        return Area(rows: top...bottom, columns: left...right)
    }

    @Test(arguments: ["2027-03-21", "2027-01-30", "2027-11-28", "2027-08-08"])
    func theMonthIsHalfAsTallAsTheDayAndOnTheSameEdge(day: String) throws {
        let view = view(noon(day))
        let month = try #require(try area(of: Theme.lime.accent, in: view))
        let figures = try #require(try area(of: Theme.lime.text, in: view))
        let share = Double(month.rows.count) / Double(figures.rows.count)
        #expect(share > 0.45 && share < 0.55, "\(share)")
        // Above it, with a gap of about 4 points.
        let gap = Double(figures.rows.lowerBound - month.rows.upperBound) / 4
        #expect(gap > 2.5 && gap < 5.5, "\(gap)")
        let shift = Double(abs(figures.columns.lowerBound - month.columns.lowerBound)) / 4
        #expect(shift < 2, "\(shift)")
    }

    #if os(iOS)
        /// The Mac's text styles have other sizes. The list of big races has the lowest rows, with two lines.
        @Test(arguments: [DynamicTypeSize.xSmall, .large, .xxxLarge])
        func noRowGetsTallerForIt(size: DynamicTypeSize) throws {
            func height(_ view: some View) throws -> Double {
                let renderer = ImageRenderer(content: view.dynamicTypeSize(size))
                renderer.scale = 8
                return Double(try #require(renderer.cgImage).height) / 8
            }
            let lines = VStack(spacing: 1) {
                Text(verbatim: "Name").font(.posterTitle)
                Text(verbatim: "Sat").font(.subheadline)
            }
            #expect(try height(view(noon("2027-03-21"))) <= height(lines))
        }
    #endif

    /// A race without a day.
    @Test func aQuestionMarkHasNoMonth() throws {
        #expect(try area(of: Theme.lime.accent, in: view(nil)) == nil)
        #expect(try area(of: Theme.lime.text, in: view(nil)) != nil)
    }

    // MARK: Beside it

    private func text(_ text: Text, in timeZone: TimeZone) -> String {
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "en_US")
        environment.timeZone = timeZone
        return text._resolveText(in: environment).replacing("\u{202F}", with: " ")
    }

    @Test(arguments: [
        ("Daytona 24 Hours", "America/New_York", "Sat 1:40 PM"), ("Daytona 24 Hours", "Asia/Tokyo", "Sun 3:40 AM"),
        ("Daytona 500", "America/New_York", "Sun, TBC"), ("Daytona 500", "Asia/Tokyo", "Sun at the track, TBC"),
        // Its last day is nowhere else.
        ("Pre-season testing", "Asia/Bahrain", "Feb 24 to Feb 27"),
    ])
    func onlyWhatTheDateDoesNotSay(name: String, id: String, expected: String) throws {
        let race = try #require(BigRace.bundled.first { $0.name == name })
        let timeZone = zone(id)
        #expect(text(race.whenBesideDate(in: timeZone), in: timeZone) == expected)
        let outlook = BigRaceOutlook(race: race, now: date("2027-01-02T12:00:00Z"), timeZone: timeZone)
        #expect(text(outlook.whenBesideDate, in: timeZone) == expected)
    }

    /// Close to the start it says something else than the date, and keeps that.
    @Test func aRaceThatIsNearSaysTodayAndWhenItEnds() throws {
        let race = try #require(BigRace.bundled.first { $0.name == "Daytona 24 Hours" })
        let timeZone = zone("America/New_York")
        func when(_ now: String) -> String {
            text(BigRaceOutlook(race: race, now: date(now), timeZone: timeZone).whenBesideDate, in: timeZone)
        }
        #expect(when("2027-01-29T17:00:00Z") == "Tomorrow, 1:40 PM")
        #expect(when("2027-01-30T17:00:00Z") == "Today, 1:40 PM")
        #expect(when("2027-01-30T20:00:00Z") == "Until Sun 1:40 PM")
    }

    /// The day before a race without a time, and on its day, there is no countdown.
    @Test(arguments: ["2027-02-20T17:00:00Z", "2027-02-21T17:00:00Z"])
    func aRaceWithoutATimeNeverSaysItsDateTwice(now: String) throws {
        let race = try #require(BigRace.bundled.first { $0.name == "Daytona 500" })
        let timeZone = zone("America/New_York")
        let outlook = BigRaceOutlook(race: race, now: date(now), timeZone: timeZone)
        #expect(text(outlook.whenBesideDate, in: timeZone) == "Sun, TBC")
    }

    /// The home screen's row says the same as the widgets, wherever the viewer is.
    @Test(arguments: ["2027-01-02T12:00:00Z", "2027-02-23T17:00:00Z", "2027-02-25T12:00:00Z"])
    func severalDaysStayAsInTheWidgets(now: String) throws {
        let race = try #require(BigRace.bundled.first { $0.name == "Pre-season testing" })
        let timeZone = zone("America/New_York")
        let outlook = BigRaceOutlook(race: race, now: date(now), timeZone: timeZone)
        #expect(text(outlook.whenBesideDate, in: timeZone) == text(outlook.when, in: timeZone))
    }

    @Test(arguments: [("Daytona 24 Hours", "Cancelled"), ("Pre-season testing", "Feb 24 to Feb 27 · Cancelled")])
    func aCancelledRaceSaysSo(name: String, expected: String) throws {
        let race = try #require(BigRace.bundled.first { $0.name == name })
        #expect(text(race.cancelled.whenBesideDate(in: race.timeZone), in: race.timeZone) == expected)
    }
}
