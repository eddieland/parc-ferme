import SwiftUI
import Testing

@testable import ParcFermeKit

/// Draws the complications as large as they are on the smallest and the largest watch.
@MainActor
struct ComplicationTests {
    /// What the next-session complication can say, with the longest names.
    enum State: CaseIterable {
        case daysAway, dayBefore, onTheDay, lastMinutes, underWay, timeToBeConfirmed, notConfirmed, seasonOver
    }

    struct Size: CustomTestStringConvertible {
        let shape: ComplicationShape
        let area: CGSize
        var testDescription: String { "\(shape) \(area.width)x\(area.height)" }
    }

    /// Those of the smallest watch are measured on its simulator. The wide one is 12 points smaller each way there than
    /// the picture sizes in Apple's guidelines, so the largest is taken to be too.
    nonisolated private static let sizes = [
        Size(shape: .circular, area: CGSize(width: 42, height: 42)),
        Size(shape: .circular, area: CGSize(width: 50, height: 50)),
        Size(shape: .rectangular, area: CGSize(width: 150, height: 57)),
        Size(shape: .rectangular, area: CGSize(width: 181, height: 70)),
    ]

    static func outlook(_ state: State, _ kind: SessionKind, race name: String = "Emilia-Romagna Grand Prix")
        -> SessionOutlook
    {
        // The system counts from the real time, so this does too.
        let now = Date.now
        // In the time zone of a day that has just begun, 22 hours from now is still today.
        let zone = [.onTheDay, .lastMinutes].contains(state) ? zone(where: now) : .gmt
        var race = Race.sample(name, times: [:])
        let session = Session(kind: kind, time: time(state, now: now))
        race.sessions = [session]
        if state == .notConfirmed { race.status = .notConfirmed }
        let next = NextSession(race: race, session: session, until: now + 86400)
        let content: SessionOutlook.Content =
            switch state {
            case .underWay: .underWay(next)
            case .seasonOver: .seasonOver(waitingFor: 2028)
            default: .next(next)
            }
        return SessionOutlook(now: now, timeZone: zone, content: content)
    }

    private static func time(_ state: State, now: Date) -> SessionTime {
        let day = Day(now, in: .gmt)
        return switch state {
        case .daysAway: .at(day.adding(days: 88).noon(in: .gmt))
        case .dayBefore: .at(day.adding(days: 1).end(in: .gmt) - 60)
        case .onTheDay: .at(now + 22 * 3600 + 1800)
        case .lastMinutes: .at(now + 48 * 60 + 30)
        case .underWay: .at(now - 600)
        case .timeToBeConfirmed: .toBeConfirmed(day)
        case .notConfirmed, .seasonOver: .at(day.adding(days: 20).noon(in: .gmt))
        }
    }

    /// Where it is between midnight and 1 AM at this moment.
    private static func zone(where now: Date) -> TimeZone {
        let hour = Int(now.timeIntervalSince(Day(now, in: .gmt).start(in: .gmt)) / 3600)
        return TimeZone(secondsFromGMT: (hour > 12 ? 24 - hour : -hour) * 3600)!
    }

    @Test(arguments: State.allCases, sizes)
    func nothingIsCutOff(state: State, size: Size) throws {
        for kind in [SessionKind.sprintQualifying, .sprint, .qualifying, .practice1] {
            let outlook = Self.outlook(state, kind)
            // As on a watch that is awake, and always on.
            for isDimmed in [false, true] {
                // The colours change no measure. A tinted face draws it without them.
                let view = NextSessionComplication(outlook: outlook, shape: size.shape, colors: nil)
                    .environment(\.isLuminanceReduced, isDimmed)
                #expect(try !isTruncated(view, in: size.area), "\(kind), always on: \(isDimmed)")
                try expectInside(view, size, "\(kind), always on: \(isDimmed)")
                // After the season the round shape has only a symbol.
                if state != .seasonOver || size.shape != .circular {
                    try expectLegible(view, size, "\(kind), always on: \(isDimmed)")
                }
            }
        }
    }

    /// The round shape has room for one unit, and a curved line draws only a timer or plain text.
    @Test func countsAsEachShapeCan() throws {
        let day = Self.outlook(.onTheDay, .race)
        let start = try #require(day.session?.start)
        #expect(day.countdown == .clock(to: start))
        #expect(day.briefCountdown == .hoursAndMinutes(to: start))
        #expect(day.curvedHeadline == Text(timerInterval: day.now...start, countsDown: true))
        #expect(Self.outlook(.daysAway, .race).curvedHeadline == Text(verbatim: "88 days"))
        #expect(Self.outlook(.timeToBeConfirmed, .race).curvedHeadline == Text("TBC"))
        #expect(Self.outlook(.underWay, .race).curvedHeadline == Text("Now"))
    }

    @Test(arguments: Championship.allCases, sizes.filter { $0.shape == .rectangular })
    func theStandingsFit(championship: Championship, size: Size) throws {
        func row(_ place: Int, _ name: String, _ points: Double, isFavourite: Bool = false) -> StandingsOutlook.Row {
            StandingsOutlook.Row(
                id: name, position: place, name: name, fullName: name, code: "WWW", teams: [], plates: [],
                points: points, gap: 0, isFavourite: isFavourite)
        }
        let rows = [
            row(1, "Aston Martin", 1034), row(2, "Mercedes", 899), row(11, "Red Bull", 98.5, isFavourite: true),
        ]
        let labels = [
            StandingsOutlook.Label(year: 2027, round: 24, isFinal: false),
            StandingsOutlook.Label(year: 2027, round: 24, isFinal: false, isAfterSprint: true), nil,
        ]
        let cover = StandingsOutlook.Cover(
            results: LiftedResults(), count: 1, race: nil, isSprint: false, canLift: true)
        for (label, cover) in labels.flatMap({ [($0, nil), ($0, cover)] }) {
            let view = StandingsComplication(
                outlook: StandingsOutlook(
                    now: .now, championship: championship, label: label, fetchedAt: nil, rows: rows, cover: cover),
                colors: nil)
            #expect(try !isTruncated(view, in: size.area))
            try expectInside(view, size, "\(championship)")
            try expectLegible(view, size, "\(championship)")
        }
    }

    /// Without colours of its own it is one shape for the system to tint, and with them it has the theme's.
    @Test(arguments: Theme.all)
    func takesTheThemesColours(theme: Theme) {
        #expect(ComplicationColors(theme: theme, isFullColor: false, hasBackground: false) == nil)
        #expect(ComplicationColors(theme: theme, isFullColor: false, hasBackground: true) == nil)
        // `ThemeTests` checks that these are readable on black, on the greys, and on the field.
        #expect(
            ComplicationColors(theme: theme, isFullColor: true, hasBackground: false)?.accent
                == theme.tint(for: .dark))
        let inStack = ComplicationColors(theme: theme, isFullColor: true, hasBackground: true)
        #expect(inStack?.text == theme.text && inStack?.accent == theme.accent)
    }

    // MARK: Measuring

    /// 12 points is Apple's minimum on the watch.
    private func expectLegible(_ view: some View, _ size: Size, _ comment: Comment) throws {
        let lowest = try #require(try lowestLine(of: view, in: size.area), comment)
        #expect(try lowest >= lineHeight(of: 12), comment)
    }

    /// Nothing reaches out of the shape. A round one also loses its corners.
    private func expectInside(_ view: some View, _ size: Size, _ comment: Comment) throws {
        let (margin, area) = (10.0, size.area)
        let red = Color(red: 1, green: 0, blue: 0)
        let drawn = try pixels(
            of: view.foregroundStyle(red).frame(width: area.width, height: area.height).padding(margin))
        let letter = red.resolve(in: EnvironmentValues())
        let width = Int((area.width + 2 * margin).rounded(.up))
        var found = 0
        var outside = 0
        for (index, pixel) in drawn.enumerated() where pixel.w > 200 && isClose(pixel, to: letter) {
            let (row, column) = index.quotientAndRemainder(dividingBy: width)
            let point = CGPoint(x: Double(column) + 0.5 - margin, y: Double(row) + 0.5 - margin)
            found += 1
            let isInside =
                size.shape == .circular
                ? hypot(point.x - area.width / 2, point.y - area.height / 2) <= area.width / 2
                : CGRect(origin: .zero, size: area).contains(point)
            if !isInside { outside += 1 }
        }
        #expect(found > 20, comment)
        #expect(outside == 0, comment)
    }
}
