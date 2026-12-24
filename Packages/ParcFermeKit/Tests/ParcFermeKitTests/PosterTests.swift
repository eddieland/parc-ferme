import SwiftUI
import Testing

@testable import ParcFermeKit

struct PosterTests {
    private let race = Race.sample(times: [
        .practice1: "2030-05-03T10:00:00Z", .race: "2030-05-05T13:00:00Z",
    ])

    private func countdown(_ race: Race, at now: String, in timeZone: TimeZone = .gmt) -> PosterCount {
        let next = NextSession(race: race, session: race.sessions[0], until: .distantFuture)
        return SeasonPoster.count(to: next, at: date(now), in: timeZone)
    }

    @Test func everyThemeHasALine() {
        #expect(Set(PosterWords.all.keys) == Set(Theme.all.map(\.id)))
        #expect(PosterWords.all.values.allSatisfy { !$0.line.isEmpty && $0.backdrop?.isEmpty != true })
    }

    @Test(arguments: [
        ("2030-05-05", PosterCount.raceDay), ("2030-05-04", PosterCount.days(1)), ("2030-05-03", PosterCount.days(2)),
        ("2030-01-01", PosterCount.days(124)),
    ])
    func countsCalendarDays(day: String, count: PosterCount) {
        for time in ["00:00:00", "23:59:59"] {
            #expect(countdown(race, at: "\(day)T\(time)Z") == count)
        }
    }

    @Test func countsTheViewersOwnDays() {
        // Saturday evening in Las Vegas is Sunday in London.
        let race = Race.sample(times: [.race: "2027-11-21T04:00:00Z"])
        let now = "2027-11-20T12:00:00Z"
        #expect(countdown(race, at: now, in: zone("America/Los_Angeles")) == PosterCount.raceDay)
        #expect(countdown(race, at: now, in: zone("Europe/London")) == PosterCount.days(1))
    }

    @Test func aRaceWithoutATimeCountsToItsDate() {
        let race = Race.sample(times: [.race: "2030-05-05"])
        #expect(countdown(race, at: "2030-05-03T12:00:00Z") == PosterCount.days(2))
        // Already Monday for the viewer, but still Sunday at the venue.
        #expect(countdown(race, at: "2030-05-05T20:00:00Z", in: zone("Asia/Tokyo")) == PosterCount.raceDay)
    }

    @Test func givesNoNumberWithoutACertainRace() {
        var unsure = race
        unsure.status = .notConfirmed
        #expect(countdown(unsure, at: "2030-05-04T12:00:00Z") == .notConfirmed)
        let noRace = Race.sample(times: [.practice1: "2030-05-03T10:00:00Z"])
        #expect(countdown(noRace, at: "2030-05-01T12:00:00Z") == .noRace)
        #expect(SeasonPoster.count(to: nil, at: .now) == .noRace)
    }

    @Test func changesAtMidnightAndWhenASessionStartsOrEnds() {
        let now = date("2030-05-03T09:00:00Z")
        #expect(
            Array(SeasonPoster.changes(in: .sample(race), from: now, in: .gmt)) == [
                now, date("2030-05-03T10:00:00Z"), date("2030-05-03T11:00:00Z"), date("2030-05-04T00:00:00Z"),
                date("2030-05-05T00:00:00Z"), date("2030-05-05T13:00:00Z"), date("2030-05-05T15:00:00Z"),
            ])
    }

    @Test(arguments: [
        ("2030-05-03T09:59:59Z", nil), ("2030-05-03T10:00:00Z", "Practice 1 under way"),
        ("2030-05-03T11:00:00Z", nil), ("2030-05-05T14:59:59Z", "Race under way"),
    ])
    func saysWhichSessionIsOn(time: String, text: String?) {
        let outlook = SeasonPoster.outlook(of: .sample(race), at: date(time), in: .gmt)
        #expect(SeasonPoster.underWay(outlook) == text)
    }

    @Test func aRaceStaysUntilItsUsualEnd() {
        let season = Season.sample(race, .sample(times: [.race: "2030-05-12T13:00:00Z"]))
        let during = SeasonPoster.outlook(of: season, at: date("2030-05-05T14:59:59Z"), in: .gmt)
        #expect(during.session?.race == race)
        #expect(during.stage == .uncovered)
        let after = SeasonPoster.outlook(of: season, at: date("2030-05-05T15:00:00Z"), in: .gmt)
        #expect(SeasonPoster.count(to: after.session, at: after.now, in: .gmt) == .days(7))
        #expect(after.stage == .halo)
    }

    @Test func aRaceThatIsNotConfirmedStaysCovered() {
        var unsure = race
        unsure.status = .notConfirmed
        #expect(SeasonPoster.outlook(of: .sample(unsure), at: date("2030-05-05T12:00:00Z")).stage == .covered)
    }

    /// In dark mode too, where the light themes change.
    nonisolated private static let looks = Theme.all.flatMap { theme in
        [theme] + (theme.isLight ? [theme.onScreen(in: .dark)] : [])
    }

    @Test(arguments: Theme.all)
    func noScreenIsBrightAtNight(theme: Theme) {
        let night = theme.onScreen(in: .dark)
        #expect(!night.isLight)
        #expect(luminance(night.field.resolve(in: EnvironmentValues())) < 0.18)
        #expect(night.onScreen(in: .dark) == night)
        #expect(theme.onScreen(in: .light) == theme)
    }

    @Test(arguments: looks)
    func everyTextIsReadableOnTheField(theme: Theme) {
        let field = theme.field.resolve(in: EnvironmentValues())
        let quiet = theme.field.mix(with: theme.text, by: Theme.quietOpacity, in: .device)
        for color in [theme.text, theme.accent, quiet] {
            #expect(contrast(luminance(color.resolve(in: EnvironmentValues())), luminance(field)) >= 4.5)
        }
    }

    /// Draws the poster with and without its text, and compares each pixel of a letter with the one behind it, which
    /// can be of the disc. What the car hides is not in here: see the next test.
    @Test(arguments: looks, [PosterCount.days(3), .days(80), .days(120), .raceDay, .notConfirmed, .noRace])
    @MainActor
    func textIsReadableOnWhatIsBehindIt(theme: Theme, count: PosterCount) throws {
        for width in [280.0, 362] {
            let stage = count == .raceDay ? CoverStage.uncovered : .halo
            let card = PosterCard(theme: theme, stage: stage, count: count, race: count == .noRace ? nil : race)
            var bare = card
            bare.textOpacity = 0
            func draw(_ card: PosterCard) throws -> [Pixel] {
                try pixels(of: card.padding(20).background(theme.field).frame(width: width + 40))
            }
            let (front, back) = (try draw(card), try draw(bare))
            #expect(front.count == back.count)
            for color in [theme.text, theme.accent] {
                // Only the pixels that a letter fills: its edges are a mix.
                let expected = color.resolve(in: EnvironmentValues())
                let behind = zip(front, back).filter { $0 != $1 && isClose($0, to: expected) }.map(\.1)
                #expect(behind.count > 100)
                let worst = Set(behind).map { contrast(luminance(expected), luminance($0)) }.min()
                #expect(try #require(worst) >= 4.5, "\(width)")
            }
        }
    }

    /// The car stands in front of the number, and may only touch its edge. 280 is a small iPhone with zoomed display.
    @Test(arguments: [2, 3, 8, 10, 44, 80, 99], [280.0, 335, 362])
    @MainActor
    func theCarLeavesTheNumberReadable(days: Int, width: Double) throws {
        func draw(text: Double, car: Double) throws -> [Pixel] {
            var card = PosterCard(theme: .lime, stage: .covered, count: .days(days))
            (card.textOpacity, card.carOpacity) = (text, car)
            return try pixels(of: card.background(Theme.lime.field).frame(width: width))
        }
        let (number, car, field) = (try draw(text: 1, car: 0), try draw(text: 0, car: 1), try draw(text: 0, car: 0))
        let digits = field.indices.filter { number[$0] != field[$0] }
        #expect(digits.count > 1000)
        let hidden = digits.count { car[$0] != field[$0] }
        let share = Double(hidden) / Double(digits.count)
        #expect(share < 0.06, "\(share)")
    }

    /// Also while a session is on, when the poster shows both.
    @Test(arguments: [
        (PosterCount.days(2), "Practice 1 under way" as String?), (.raceDay, "Race under way"), (.days(1), nil),
    ])
    @MainActor
    func voiceOverStartsWithTheCount(count: PosterCount, underWay: String?) {
        let card = PosterCard(theme: .lime, stage: .covered, count: count, race: race, underWay: underWay)
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "en_US")
        let text = card.spoken._resolveText(in: environment)
        #expect(text.hasPrefix(String(localized: count.spoken) + ", "))
        #expect(text.hasSuffix(", " + (underWay ?? "")) == (underWay != nil))
    }
}
