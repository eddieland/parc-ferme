import SwiftUI
import Testing

@testable import ParcFermeKit

struct ThemeBannerTests {
    private let race = Race.sample(times: [
        .practice1: "2030-05-03T10:00:00Z", .race: "2030-05-05T13:00:00Z",
    ])

    private func countdown(_ race: Race, at now: String, in timeZone: TimeZone = .gmt) -> String {
        let next = NextSession(race: race, session: race.sessions[0], until: .distantFuture)
        return ThemeBanner.countdown(to: next, at: date(now), in: timeZone)
    }

    @Test func everyThemeHasALine() {
        #expect(Set(BannerWords.all.keys) == Set(Theme.all.map(\.id)))
        #expect(BannerWords.all.values.allSatisfy { !$0.line.isEmpty && $0.backdrop?.isEmpty != true })
    }

    @Test(arguments: [
        ("2030-05-05", "Race day"), ("2030-05-04", "Next race tomorrow"), ("2030-05-03", "Next race in 2 days"),
        ("2030-01-01", "Next race in 124 days"),
    ])
    func countsCalendarDays(day: String, text: String) {
        for time in ["00:00:00", "23:59:59"] {
            #expect(countdown(race, at: "\(day)T\(time)Z") == text)
        }
    }

    @Test func countsTheViewersOwnDays() {
        // Saturday evening in Las Vegas is Sunday in London.
        let race = Race.sample(times: [.race: "2027-11-21T04:00:00Z"])
        let now = "2027-11-20T12:00:00Z"
        #expect(countdown(race, at: now, in: zone("America/Los_Angeles")) == "Race day")
        #expect(countdown(race, at: now, in: zone("Europe/London")) == "Next race tomorrow")
    }

    @Test func aRaceWithoutATimeCountsToItsDate() {
        let race = Race.sample(times: [.race: "2030-05-05"])
        #expect(countdown(race, at: "2030-05-03T12:00:00Z") == "Next race in 2 days")
        // Already Monday for the viewer, but still Sunday at the venue.
        #expect(countdown(race, at: "2030-05-05T20:00:00Z", in: zone("Asia/Tokyo")) == "Race day")
    }

    @Test func givesNoNumberWithoutACertainRace() {
        var unsure = race
        unsure.status = .notConfirmed
        #expect(countdown(unsure, at: "2030-05-04T12:00:00Z") == "Next race not confirmed")
        let noRace = Race.sample(times: [.practice1: "2030-05-03T10:00:00Z"])
        #expect(countdown(noRace, at: "2030-05-01T12:00:00Z") == "See you next season")
        #expect(ThemeBanner.countdown(to: nil, at: .now) == "See you next season")
    }

    @Test func changesAtMidnightAndWhenASessionStartsOrEnds() {
        let now = date("2030-05-03T09:00:00Z")
        #expect(
            Array(ThemeBanner.changes(in: .sample(race), from: now, in: .gmt)) == [
                now, date("2030-05-03T10:00:00Z"), date("2030-05-03T11:00:00Z"), date("2030-05-04T00:00:00Z"),
                date("2030-05-05T00:00:00Z"), date("2030-05-05T13:00:00Z"), date("2030-05-05T15:00:00Z"),
            ])
    }

    @Test func aRaceStaysUntilItsUsualEnd() {
        let season = Season.sample(race, .sample(times: [.race: "2030-05-12T13:00:00Z"]))
        let during = ThemeBanner.outlook(of: season, at: date("2030-05-05T14:59:59Z"), in: .gmt)
        #expect(during.session?.race == race)
        #expect(during.stage == .uncovered)
        let after = ThemeBanner.outlook(of: season, at: date("2030-05-05T15:00:00Z"), in: .gmt)
        #expect(ThemeBanner.countdown(to: after.session, at: after.now, in: .gmt) == "Next race in 7 days")
        #expect(after.stage == .halo)
    }

    @Test func aRaceThatIsNotConfirmedStaysCovered() {
        var unsure = race
        unsure.status = .notConfirmed
        #expect(ThemeBanner.outlook(of: .sample(unsure), at: date("2030-05-05T12:00:00Z")).stage == .covered)
    }

    @Test(arguments: BannerWords.all.values.flatMap { $0.line.split(separator: " ") })
    @MainActor
    func noWordIsTooWideForTheCard(word: Substring) throws {
        let text = Text(word).font(.system(size: BannerCard.lineSize, weight: .heavy))
        #expect(Double(try #require(ImageRenderer(content: text).cgImage).width) <= BannerCard.textWidth)
    }

    /// Draws the banner with and without its text, and compares each pixel of a letter with the one behind it.
    @Test(arguments: Theme.all, [288.0, 343, 370, 740])
    @MainActor
    func textIsReadableOnWhatIsBehindIt(theme: Theme, width: Double) throws {
        let card = BannerCard(theme: theme, stage: .covered, detail: "Next race not confirmed")
        var bare = card
        bare.textOpacity = 0
        let front = try pixels(of: card.frame(width: width))
        let back = try pixels(of: bare.frame(width: width))
        #expect(front.count == back.count)
        for color in [theme.text, theme.accent] {
            // Only the pixels that a letter fills: its edges are a mix.
            let expected = color.resolve(in: EnvironmentValues())
            let behind = zip(front, back).filter { $0 != $1 && isClose($0, to: expected) }.map(\.1)
            #expect(behind.count > 100)
            let worst = Set(behind).map { contrast(luminance(expected), luminance($0)) }.min()
            #expect(try #require(worst) >= 4.5)
        }
    }

    private typealias Pixel = SIMD4<UInt8>

    @MainActor
    private func pixels(of view: some View) throws -> [Pixel] {
        let renderer = ImageRenderer(content: view)
        let image = try #require(renderer.cgImage)
        let (width, height) = (image.width, image.height)
        let context = try #require(
            unsafe CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = try unsafe #require(unsafe context.data).assumingMemoryBound(to: Pixel.self)
        return (0..<width * height).map { unsafe bytes[$0] }
    }

    private func isClose(_ pixel: Pixel, to color: Color.Resolved) -> Bool {
        zip([pixel.x, pixel.y, pixel.z], [color.red, color.green, color.blue])
            .allSatisfy { abs(Float($0) - $1 * 255) <= 2 }
    }

    private func luminance(_ pixel: Pixel) -> Float {
        luminance(
            Color.Resolved(red: Float(pixel.x) / 255, green: Float(pixel.y) / 255, blue: Float(pixel.z) / 255))
    }

    private func luminance(_ color: Color.Resolved) -> Float {
        0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
    }

    private func contrast(_ a: Float, _ b: Float) -> Float { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
}
