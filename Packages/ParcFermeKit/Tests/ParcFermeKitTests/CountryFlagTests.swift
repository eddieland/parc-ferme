import SwiftUI
import Testing
import WidgetKit

@testable import ParcFermeKit

@MainActor
struct CountryFlagTests {
    nonisolated private static let races = PublishedCalendar.bundled.flatMap(\.races)

    /// Of the next-session widget and the calendar, on the smallest and the largest iPhone.
    nonisolated private static let areas = [
        CGSize(width: 148, height: 148), CGSize(width: 170, height: 170),
        CGSize(width: 321, height: 148), CGSize(width: 364, height: 170),
        CGSize(width: 321, height: 324), CGSize(width: 364, height: 382),
    ]

    nonisolated private static let longNamed = races.filter { race in
        ["Saudi", "Azerbaijan", "United States", "Mexico City", "Bahrain"].contains { race.name.hasPrefix($0) }
    }

    /// On the Mac, text does not follow its size.
    nonisolated private static let textSizes: [DynamicTypeSize] = {
        #if os(macOS)
            [.large]
        #else
            [.large, .xxxLarge, .accessibility3]
        #endif
    }()

    // MARK: The country

    @Test(arguments: Set(races.map(\.country)))
    func everyCountryOfTheCalendarHasAFlag(country: String) throws {
        let image = try #require(flagImage(of: country))
        #expect(image.width == 149 && image.height == 96)
        #expect(image.bytesPerRow * image.height < 60_000)
    }

    @Test(arguments: [
        ("gb", ["UK", "U.K.", "United Kingdom", "Great Britain", "great britain"]),
        ("us", ["USA", "US", "United States", "United States of America", "UNITED STATES"]),
        ("ae", ["UAE", "United Arab Emirates"]), ("tr", ["Türkiye", "Turkey", "Turkiye", "TÜRKİYE"]),
        ("kr", ["Korea", "South Korea", "Republic of Korea"]), ("nl", ["Netherlands", "The Netherlands", "Holland"]),
        ("sa", ["Saudi Arabia", "KSA"]), ("mx", ["Mexico", "México"]), ("br", ["Brazil", "Brasil"]),
        ("ar", ["Argentina"]), ("de", ["Germany"]), ("fr", ["France"]), ("in", ["India"]), ("ma", ["Morocco"]),
        ("my", ["Malaysia"]), ("rw", ["Rwanda"]), ("th", ["Thailand"]), ("za", ["South Africa"]),
    ])
    func knowsOtherSpellings(code: String, names: [String]) {
        for name in names {
            #expect(flagCode(of: name) == code, "\(name)")
            #expect(flagImage(of: name) != nil, "\(name)")
        }
    }

    @Test(arguments: ["", "Land", "Niger", "United"])
    func anUnknownCountryHasNoFlagAndNoGap(country: String) throws {
        #expect(flagCode(of: country) == nil)
        let plain = try size(of: Text("Race"))
        #expect(try size(of: FlaggedText(Text("Race"), country: country)) == plain)
    }

    /// As the API has it for 2026.
    @Test func aRaceThatMovedShowsWhereItIsHeld() async throws {
        let moved = race("Bahrain Grand Prix in Malaysia", in: "Kuala Lumpur", "Malaysia")
        let server = FakeServer { _ in (200, [:], Answer.races(2026, [moved])) }
        let read = try #require(try await server.client.races(year: 2026, now: .now).first)
        #expect(flagCode(of: read.country) == "my")
        #expect(read.spokenName(withPlace: true) == "Bahrain Grand Prix in Malaysia, Kuala Lumpur")
    }

    // MARK: What VoiceOver says

    @Test(arguments: [
        ("Miami Grand Prix", "Miami", "USA", "Miami Grand Prix, USA"),
        ("British Grand Prix", "Silverstone", "UK", "British Grand Prix, Silverstone, UK"),
        ("Monaco Grand Prix", "Monte Carlo", "Monaco", "Monaco Grand Prix, Monte Carlo"),
        ("Singapore Grand Prix", "Marina Bay", "Singapore", "Singapore Grand Prix, Marina Bay"),
        ("United States Grand Prix", "Austin", "USA", "United States Grand Prix, Austin"),
        ("Mexican Grand Prix", "Mexico City", "Mexico", "Mexican Grand Prix, Mexico City"),
        ("Example Grand Prix", "Town", "Land", "Example Grand Prix, Town, Land"),
    ])
    func theCountryIsSaidOnce(name: String, town: String, country: String, spoken: String) {
        #expect(race(name, in: town, country).spokenName(withPlace: true) == spoken)
    }

    @Test(arguments: races, [true, false])
    func everyRaceSaysItsCountryOnce(race: Race, withPlace: Bool) {
        let spoken = race.spokenName(withPlace: withPlace)
        let country = race.name.hasPrefix("United States") ? "United States" : race.country
        #expect(spoken.components(separatedBy: country).count == 2, "\(spoken)")
    }

    // MARK: The drawing

    /// With and without the flag, all text must be the same and in the same place.
    @Test(arguments: longNamed, areas)
    func theFlagLeavesTheTextAlone(race: Race, area: CGSize) throws {
        let size: NextSessionCard.Size = area.width < 200 ? .small : area.height < 200 ? .medium : .large
        for session in race.sessions where [.sprintQualifying, .qualifying].contains(session.kind) {
            let start = try #require(session.time.start)
            let outlook = SessionOutlook(
                now: start + 60, timeZone: .gmt,
                content: .underWay(NextSession(race: race, session: session, until: start + 3600)))
            for textSize in Self.textSizes {
                let changed = try change(in: area) { theme in
                    NextSessionCard(outlook: outlook, theme: theme, size: size).dynamicTypeSize(textSize)
                }
                #expect(changed.width <= 50 && changed.height <= 32, "\(session.kind) \(textSize) \(changed)")
                if textSize == .large, size == .large || session.kind != .sprintQualifying {
                    #expect(changed.width >= 30)
                }
            }
        }
    }

    #if !os(macOS)
        /// Not on the Mac, where a drawn `Link` has no content. Without the Sprint weekends: there the flag moves the
        /// word "Sprint".
        @Test(arguments: longNamed.filter { !$0.isSprintWeekend }, areas.filter { $0.width > 200 })
        func theCalendarsFlagLeavesTheTextAlone(race: Race, area: CGSize) throws {
            let session = try #require(race.sessions.first { $0.kind == .qualifying })
            let start = try #require(session.time.start)
            let outlook = SeasonOutlook(
                next: SessionOutlook(
                    now: start + 60, timeZone: .gmt,
                    content: .underWay(NextSession(race: race, session: session, until: start + 3600))),
                races: Self.races)
            for textSize in Self.textSizes {
                let changed = try change(in: area) { theme in
                    CalendarCard(outlook: outlook, theme: theme, size: area.height < 200 ? .medium : .large)
                        .dynamicTypeSize(textSize)
                }
                #expect(changed.width <= 50 && changed.height <= 32, "\(textSize) \(changed)")
                // This name leaves room for it in every size.
                if textSize == .large, race.name.hasPrefix("Azerbaijan") { #expect(changed.width >= 30) }
            }
        }
    #endif

    /// It carries a religious text.
    @Test func theFlagIsNeverMirrored() throws {
        let flag = CountryFlag("Saudi Arabia")
        let (normal, mirrored) = try (pixels(of: flag), pixels(of: flag.environment(\.layoutDirection, .rightToLeft)))
        #expect(normal == mirrored)
    }

    @Test func thereIsNoFlagWithoutColour() throws {
        let line = FlaggedText(Text("Race"), country: "Italy")
        let plain = try size(of: Text("Race"))
        #expect(try size(of: line).width > plain.width)
        for mode in [WidgetRenderingMode.accented, .vibrant] {
            #expect(try size(of: line.environment(\.widgetRenderingMode, mode)) == plain)
        }
    }

    private func race(_ name: String, in locality: String, _ country: String) -> Race {
        Race(
            name: name, circuitID: "example", circuitName: "Example", locality: locality, country: country,
            sessions: [Session(kind: .race, time: .at(date("2026-10-04T07:00:00Z")))])
    }

    private func size(of view: some View) throws -> CGSize {
        let image = try #require(ImageRenderer(content: view).cgImage)
        return CGSize(width: image.width, height: image.height)
    }

    /// Where a card is not the same without a flag. The car is left out, because it loses its colour too.
    private func change(in area: CGSize, card: (Theme) -> some View) throws -> CGRect {
        func opacity(text: Color, mode: WidgetRenderingMode) throws -> [Int] {
            let theme = Theme(
                id: "test", name: "Test", emoji: nil, car: Theme.lime.car, ground: .clear, field: text, text: text,
                accent: text.opacity(0.5), pattern: nil, patternColor: .clear, lightTint: .clear, darkTint: .clear)
            return try pixels(
                of: card(theme).padding(16).frame(width: area.width, height: area.height)
                    .environment(\.widgetRenderingMode, mode)
            ).map { Int($0.w) }
        }
        let with = try opacity(text: .black, mode: .fullColor)
        let without = try opacity(text: .black, mode: .accented)
        let car = try opacity(text: .clear, mode: .accented)
        let changed = with.indices.filter { car[$0] == 0 && abs(with[$0] - without[$0]) > 8 }
        return changed.reduce(CGRect.null) { part, index in
            let (row, column) = index.quotientAndRemainder(dividingBy: Int(area.width))
            return part.union(CGRect(x: column, y: row, width: 1, height: 1))
        }
    }
}
