import SwiftUI
import Testing

@testable import ParcFermeKit

/// Draws every race of the list in every shape, on the smallest and the largest device.
@MainActor
struct BigRaceViewTests {
    enum State: CaseIterable {
        case weeksAway, daysAway, dayBefore, onTheDay, lateHour, underWay, dayOnly, dayOnlySoon, laterDay
    }

    /// With the longest name that a Grand Prix has had.
    static func upNext(_ race: BigRace, _ state: State, grandPrix: String = "Emilia-Romagna Grand Prix")
        -> UpNext
    {
        // The system counts from the real time, so this does too.
        let now = Date.now
        let day = Day(now, in: .gmt)
        func start(_ days: Int) -> Date { day.adding(days: days).noon(in: .gmt) }
        // Where it is just after midnight, 22 hours from now is still today.
        let hour = Int(now.timeIntervalSince(day.start(in: .gmt)) / 3600)
        let midnight = TimeZone(secondsFromGMT: (hour > 12 ? 24 - hour : -hour) * 3600)!
        let race = BigRace(
            name: race.name, shortName: race.shortName, series: race.series,
            isForFollowersOnly: race.isForFollowersOnly, isCancelled: false, locality: race.locality,
            country: race.country,
            // A day without a time says that it is the track's, if that is another one.
            timeZone: [.dayOnlySoon, .dayOnly].contains(state) ? TimeZone(secondsFromGMT: 3600)! : .gmt,
            coordinates: race.coordinates,
            start: Self.start(state, now: now), length: length(state, from: day), sources: race.sources, read: race.read
        )
        let zone = state == .onTheDay ? midnight : .gmt
        let session = Session(kind: .practice1, time: .at(start(78)))
        var weekend = Race.sample(grandPrix, times: [:])
        weekend.sessions = [
            session, Session(kind: .sprintQualifying, time: .at(start(78) + 4 * 3600)),
            Session(kind: .sprint, time: .at(start(79))), Session(kind: .qualifying, time: .at(start(79) + 4 * 3600)),
            Session(kind: .race, time: .at(start(80))),
        ]
        return UpNext(
            session: SessionOutlook(
                now: now, timeZone: zone,
                content: .next(NextSession(race: weekend, session: session, until: start(78)))),
            bigRace: BigRaceOutlook(race: race, now: now, timeZone: zone), handover: nil)
    }

    private static func start(_ state: State, now: Date) -> SessionTime {
        let day = Day(now, in: .gmt)
        return switch state {
        case .weeksAway: .at(day.adding(days: 37).noon(in: .gmt))
        case .daysAway: .at(day.adding(days: 6).noon(in: .gmt))
        case .dayBefore: .at(day.adding(days: 1).end(in: .gmt) - 60)
        case .onTheDay: .at(now + 22 * 3600 + 1800)
        case .lateHour: .at(now - 21.5 * 3600)
        case .underWay: .at(now - 600)
        case .dayOnly: .toBeConfirmed(day.adding(days: 37))
        case .dayOnlySoon: .toBeConfirmed(day.adding(days: 1))
        case .laterDay: .toBeConfirmed(day.adding(days: -1))
        }
    }

    private static func length(_ state: State, from day: Day) -> BigRace.Length {
        switch state {
        case .underWay: .about(hours: 4)
        case .laterDay: .until(day.adding(days: 2))
        default: .hours(24)
        }
    }

    nonisolated private static let races = BigRace.bundled

    /// Every race once, and every state for the two longest names: races and states do not depend on each other.
    private static func races(in state: State) -> [BigRace] {
        state == .daysAway ? races : races.filter { ["Silverstone", "Nürburg"].contains($0.shortName) }
    }

    // MARK: Nothing is cut off

    @Test(arguments: State.allCases)
    func theComplicationsFit(state: State) throws {
        let shapes: [(ComplicationShape, CGSize)] = [
            (.circular, CGSize(width: 42, height: 42)), (.circular, CGSize(width: 50, height: 50)),
            (.rectangular, CGSize(width: 150, height: 57)), (.rectangular, CGSize(width: 181, height: 70)),
        ]
        for race in Self.races(in: state) {
            for (shape, area) in shapes {
                let view = UpNextComplication(upNext: Self.upNext(race, state), shape: shape, colors: nil)
                #expect(try !isTruncated(view, in: area), "\(race.name), \(shape) \(area.width)")
            }
        }
    }

    @Test(arguments: State.allCases)
    func theLockScreenFits(state: State) throws {
        for race in Self.races(in: state) {
            let upNext = Self.upNext(race, state)
            #expect(
                try !isTruncated(
                    UpNextAccessory(upNext: upNext, shape: .circular), in: CGSize(width: 72, height: 72)),
                "\(race.name), round")
            #expect(
                try !isTruncated(
                    UpNextAccessory(upNext: upNext, shape: .rectangular), in: CGSize(width: 157, height: 72)),
                "\(race.name), wide")
        }
    }

    /// Inside the widget's margins.
    @Test(arguments: State.allCases)
    func theWidgetsFit(state: State) throws {
        let sizes: [(NextSessionCard.Size, CGSize)] = [
            (.small, CGSize(width: 116, height: 116)), (.small, CGSize(width: 138, height: 138)),
            (.medium, CGSize(width: 289, height: 116)), (.large, CGSize(width: 289, height: 292)),
        ]
        for race in Self.races(in: state) {
            for (size, area) in sizes {
                let view = UpNextCard(upNext: Self.upNext(race, state), theme: .lime, size: size)
                #expect(try !isTruncated(view, in: area), "\(race.name), \(size) \(area.width)")
            }
        }
    }

    @Test(arguments: State.allCases)
    func theWatchScreenFits(state: State) throws {
        for race in Self.races(in: state) {
            for area in [CGSize(width: 142, height: 150), CGSize(width: 188, height: 200)] {
                let view = WatchUpNext(upNext: Self.upNext(race, state), theme: .lime)
                #expect(try !isTruncated(view, in: area), "\(race.name), \(area.width)")
            }
        }
    }

    /// The car is what the small shapes have in common with the widget of a Grand Prix.
    @Test func theCarIsStillThere() throws {
        let blank = Theme.lime.with(text: .clear, accent: .clear)
        for race in Self.races {
            let upNext = Self.upNext(race, .weeksAway)
            for area in [CGSize(width: 116, height: 116), CGSize(width: 138, height: 138)] {
                let card = UpNextCard(upNext: upNext, theme: blank).frame(width: area.width, height: area.height)
                #expect(try pixels(of: card).count { $0.w > 200 } > 500, "\(race.name), \(area.width)")
            }
            let watch = WatchUpNext(upNext: upNext, theme: blank).frame(width: 142, height: 150)
            #expect(try pixels(of: watch).count { $0.w > 200 } > 500, "\(race.name), watch")
        }
    }

    // MARK: Contrast

    @Test(arguments: Theme.all)
    func textIsReadableOnThePattern(theme: Theme) throws {
        let upNext = Self.upNext(try #require(Self.races.first { $0.name.hasPrefix("Nürburg") }), .lateHour)
        let sizes: [(NextSessionCard.Size, CGSize)] = [
            (.small, CGSize(width: 148, height: 148)), (.medium, CGSize(width: 321, height: 148)),
            (.large, CGSize(width: 321, height: 324)),
        ]
        for (size, area) in sizes {
            func draw(_ drawn: Theme) throws -> [Pixel] {
                try pixels(
                    of: UpNextCard(upNext: upNext, theme: drawn, size: size)
                        .padding(16)
                        .frame(width: area.width, height: area.height)
                        .background { ThemeBackground(theme: theme, isForWeekend: size == .large, hasCar: true) })
            }
            let front = try draw(theme)
            let bare = try draw(theme.with(text: .clear, accent: .clear))
            var found = 0
            for color in [theme.text, theme.accent] {
                let expected = color.resolve(in: EnvironmentValues())
                let behind = zip(front, bare).filter { $0 != $1 && isClose($0, to: expected) }.map(\.1)
                found += behind.count
                for pixel in Set(behind) { #expect(contrast(luminance(expected), luminance(pixel)) >= 4.5, "\(size)") }
            }
            #expect(found > 100, "\(size)")
        }
    }

    // MARK: Words

    @Test func saysHowFarItIs() throws {
        let race = try #require(Self.races.first)
        func words(_ state: State) throws -> [String] {
            let progress = try #require(Self.upNext(race, state).bigRace?.progress)
            return [false, true].map { String(localized: progress.text(short: $0)) }
        }
        #expect(try words(.lateHour) == ["Hour 22 of 24", "22/24"])
        #expect(try words(.laterDay) == ["Day 2 of 4", "Day 2"])
        #expect(try words(.underWay) == ["Under way", "Now"])
    }

    /// Its day belongs to the track. In New York, half of this Sunday is still Saturday.
    @Test func aDayWithoutATimeIsTheTracks() throws {
        let race = try #require(Self.races.first { $0.shortName == "Bathurst" })
        func when(_ zone: TimeZone) -> Text {
            BigRaceOutlook(race: race, now: date("2027-02-13T15:00:00Z"), timeZone: zone).when
        }
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        func width(_ text: Text) throws -> Int { try #require(ImageRenderer(content: text).cgImage).width }
        #expect(try width(when(newYork)) > width(when(race.timeZone)) + 40)
    }

    /// It cannot scroll, so nothing may leave the area.
    @Test(arguments: [DynamicTypeSize.xxxLarge, .accessibility1, .accessibility3])
    func veryLargeTextStaysOnTheWatch(size: DynamicTypeSize) throws {
        let race = try #require(Self.races.first { $0.name.hasPrefix("Nürburg") })
        let margin = 30.0
        for area in [CGSize(width: 142, height: 150), CGSize(width: 188, height: 200)] {
            let drawn = try pixels(
                of: WatchUpNext(upNext: Self.upNext(race, .lateHour), theme: .lime)
                    .dynamicTypeSize(size)
                    .frame(width: area.width, height: area.height)
                    .padding(margin))
            let width = Int(area.width + 2 * margin)
            let letters = Theme.lime.text.resolve(in: EnvironmentValues())
            let rows = drawn.indices.filter { drawn[$0].w > 200 && isClose(drawn[$0], to: letters) }.map { $0 / width }
            #expect(try #require(rows.min()) >= Int(margin))
            #expect(try #require(rows.max()) < Int(margin + area.height))
        }
    }

    @Test func theGrandPrixStaysAsASmallLine() throws {
        let race = try #require(Self.races.first)
        let upNext = Self.upNext(race, .weeksAway, grandPrix: "Bahrain Grand Prix")
        #expect(
            upNext.session.secondLines.map { String(localized: $0) } == [
                "Bahrain GP in 80 days", "Grand Prix in 80 days",
            ])
        // One that is not confirmed has no countdown anywhere.
        var unconfirmed = try #require(upNext.session.session?.race)
        unconfirmed.status = .notConfirmed
        let session = try #require(unconfirmed.sessions.first)
        let unsure = SessionOutlook(
            now: .now, timeZone: .gmt,
            content: .next(NextSession(race: unconfirmed, session: session, until: .distantFuture)))
        #expect(unsure.secondLines.map { String(localized: $0) } == ["Then Bahrain GP"])
        let over = SessionOutlook(now: .now, timeZone: .gmt, content: .seasonOver(waitingFor: 2028))
        #expect(over.secondLines.isEmpty)
    }
}

/// The switch in the settings, and its way to the watch.
struct BigRaceStoreTests {
    @Test func isOnUntilSomebodyTurnsItOff() throws {
        let name = "BigRaceStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let folder = TemporaryFolder()
        let phone = PhoneChoicesStore(defaults: defaults, seasons: SeasonStore(folder: folder.url))
        let store = BigRaceStore(defaults: defaults)
        #expect(store.isOn && store.races == BigRace.bundled.filter { !$0.isForFollowersOnly })
        // As the message from the iPhone does it.
        let message = PhoneChoices(theme: .lime, favourites: [:], showsBigRaces: false).message
        phone.choices = try #require(PhoneChoices(message: message))
        #expect(!store.isOn && store.races.isEmpty)
        #expect(!phone.choices.showsBigRaces)
        // An app on the iPhone that does not know of it says nothing.
        #expect(PhoneChoices(message: ["theme": "lime"])?.showsBigRaces == true)
    }
}
