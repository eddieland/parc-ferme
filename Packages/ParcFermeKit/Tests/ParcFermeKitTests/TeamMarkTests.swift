import SwiftUI
import Testing
import WidgetKit

@testable import ParcFermeKit

/// Every team since 1950 has a mark, and nobody takes one for another's.
struct TeamMarkTests {
    /// Every constructor in `Recorded/teams.json`, with its seasons.
    private struct Known: Decodable {
        let id: String
        let name: String
        /// Such as "1954-1955 2010-2026".
        let seasons: String

        var team: Team { Team(id: id, name: name) }
        var years: [Int] {
            seasons.split(separator: " ").flatMap { span in
                let ends = span.split(separator: "-").compactMap { Int($0) }
                return Array(ends[0]...ends[1])
            }
        }
    }

    private static let known = try! JSONDecoder().decode([Known].self, from: Answer.recorded("teams"))
    private static let years = 1950...2026

    private static func plates(in year: Int) -> [TeamPlate] {
        known.filter { $0.years.contains(year) }.map { $0.team.plate(in: year) }
    }

    // MARK: The rule

    @Test func everyTeamHasAReadableCode() {
        #expect(Self.known.count == 205)
        for known in Self.known {
            for year in known.years {
                let plate = known.team.plate(in: year)
                #expect(plate.code.wholeMatch(of: /[A-Z0-9]{2,3}/) != nil, "\(known.id) \(year) \(plate.code)")
                #expect(contrast(luminance(plate.ink), luminance(plate.ground)) >= 4.5, "\(known.id) \(year)")
            }
        }
    }

    /// On any colour that somebody may add.
    @Test func theLettersAreReadableOnEveryColour() {
        let steps = stride(from: 0, through: 1, by: 0.05).map { Float($0) }
        let lowest = steps.flatMap { red in
            steps.flatMap { green in
                steps.map { blue in
                    let plate = plate("ABC", Color.Resolved(red: red, green: green, blue: blue))
                    return contrast(luminance(plate.ink), luminance(plate.ground))
                }
            }
        }.min()
        #expect(lowest ?? 0 >= 4.5)
    }

    /// The codes differ in every season. Two that have a colour also differ in that or in the pattern, for people who
    /// do not see red and green apart too, because the small letters are not what one sees first.
    @Test(arguments: years)
    func noTwoTeamsOfASeasonLookAlike(year: Int) {
        let plates = Self.plates(in: year)
        #expect(plates.count > 8)
        for (index, one) in plates.enumerated() {
            for other in plates[(index + 1)...] {
                #expect(one.code != other.code, "\(one.name), \(other.name)")
                guard let first = one.color, let second = other.color, one.pattern == other.pattern else { continue }
                for sight in Sight.allCases {
                    #expect(distance(first, second, sight) > 0.08, "\(one.name), \(other.name), \(sight)")
                }
            }
        }
    }

    // MARK: The list

    @Test func theListIsInOrder() {
        for (id, entries) in TeamEntry.all {
            for (one, next) in zip(entries, entries.dropFirst()) {
                #expect(one.years.upperBound < next.years.lowerBound, "\(id): two entries for one season")
            }
            // A team that is newer than the recorded list cannot be in it.
            for entry in entries where entry.years.lowerBound <= Self.years.upperBound {
                let years = Self.known.first { $0.id == id }?.years ?? []
                #expect(years.contains { entry.years.contains($0) }, "\(id) did not race in \(entry.years)")
            }
        }
        for entry in TeamEntry.list.marks {
            if let source = entry.source { #expect(TeamEntry.list.sources[source] != nil, "\(entry.id)") }
        }
    }

    @Test(arguments: [
        #"{"id": "x", "from": 1949, "code": "ABC"}"#, #"{"id": "x", "from": 1960, "to": 1959, "code": "ABC"}"#,
        #"{"id": "x", "from": 1960}"#, #"{"id": "x", "from": 1960, "code": "A"}"#,
        #"{"id": "x", "from": 1960, "code": "ABCD"}"#, #"{"id": "x", "from": 1960, "code": "ABC", "pattern": "star"}"#,
        #"{"id": "x", "from": 1960, "code": "ABC", "color": "ff00", "source": "a"}"#,
        #"{"id": "x", "from": 1960, "code": "ABC", "color": "ff0000"}"#,
        #"{"id": "x", "from": 1960, "code": "ABC", "source": "a"}"#,
    ])
    func refusesAnEntryThatCannotBeRight(json: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(TeamEntry.self, from: Data(json.utf8)) }
    }

    @Test func anOldSeasonShowsTheTeamAsItWas() {
        let mercedes = Team(id: "mercedes", name: "Mercedes")
        #expect(mercedes.plate(in: 1955).code == mercedes.plate(in: 2026).code)
        #expect(mercedes.plate(in: 1955).color != mercedes.plate(in: 2026).color)
        // A tobacco sponsor's colours are never shown, and a season without an entry has none, but the pattern stays.
        let mclaren = Team(id: "mclaren", name: "McLaren")
        #expect(mclaren.plate(in: 1988).color == nil)
        #expect(mclaren.plate(in: 1988).pattern == mclaren.plate(in: 2026).pattern)
        // Without an end it goes on.
        #expect(mclaren.plate(in: 2040) == mclaren.plate(in: 2026))
    }

    /// These must never change: that is what makes an automatic mark the team's own.
    @Test func aTeamWithoutAnEntryGetsItsOwnMark() {
        func mark(_ id: String, _ name: String) -> String {
            let plate = Team(id: id, name: name).plate(in: 2030)
            #expect(plate.color == nil)
            return "\(plate.code) \(plate.pattern)"
        }
        #expect(mark("kojima", "Kojima") == "KOJ halves")
        #expect(mark("lotus-brm", "Lotus-BRM") == "LBR \(Team(id: "lotus-brm", name: "").plate(in: 1965).pattern)")
        #expect(mark("de_tomaso-osca", "De Tomaso-Osca").hasPrefix("DTO "))
        #expect(mark("newcomer", "Écurie F1 Team").hasPrefix("ECU "))
        #expect(mark("newcomer", "...").hasPrefix("NEW "))
    }

    // MARK: The drawing

    @MainActor
    @Test func everyCodeFitsOnItsPlate() throws {
        let area = CGSize(width: 60, height: 30)
        for code in Set(Self.years.flatMap { Self.plates(in: $0) }.map(\.code)) {
            let mark = TeamMark(plate(code, nil, .bars))
            #expect(try !isTruncated(mark, in: area), "\(code)")
            try expectLegible(mark, in: area)
        }
        #expect(try !isTruncated(TeamMark(plate("WWW", nil, .bars)), in: area))
    }

    /// The front alone: no letters, so none without colours. A favourite without a team leaves its place empty.
    @MainActor
    @Test func theFrontKeepsItsPlace() {
        func width(_ plates: [TeamPlate], _ mode: WidgetRenderingMode) -> Int? {
            let front = TeamMarkFront(plates: plates).environment(\.widgetRenderingMode, mode)
            return ImageRenderer(content: front).cgImage?.width
        }
        let one = plate("ABC", nil, .bars)
        #expect(width([one], .fullColor) == 9)
        #expect(width([one, plate("DEF", nil, .dots)], .fullColor) == 9)
        #expect(width([], .fullColor) == 9)
        #expect(width([one], .accented) == nil)
    }

    /// Tinted and clear Home Screens: the letters and the band are all that is left.
    @MainActor
    @Test func thePatternsDifferWithoutColour() throws {
        for mode in [WidgetRenderingMode.accented, .vibrant] {
            func draw(_ color: Color.Resolved?, _ pattern: TeamPlate.Pattern) throws -> [Pixel] {
                try pixels(
                    of: TeamMark(plate("ABC", color, pattern)).environment(\.widgetRenderingMode, mode))
            }
            let drawings = try TeamPlate.Pattern.allCases.map { try draw(nil, $0) }
            #expect(Set(drawings).count == drawings.count)
            // No colour is left, whatever the entry says.
            #expect(try draw(Color.Resolved(red: 1, green: 0, blue: 0), .bar) == draw(nil, .bar))
        }
    }

    private func plate(
        _ code: String, _ color: Color.Resolved?, _ pattern: TeamPlate.Pattern = .plain
    ) -> TeamPlate {
        TeamPlate(name: "Example", code: code, color: color, pattern: pattern)
    }
}

/// How people see colours: all of them, or without telling red from green, in its two forms.
private enum Sight: CaseIterable {
    case full, withoutRed, withoutGreen

    /// From Machado, Oliveira and Fernandes, "A Physiologically-based Model for Simulation of Color Vision
    /// Deficiency", 2009, for linear RGB.
    var matrix: [SIMD3<Float>] {
        switch self {
        case .full: [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        case .withoutRed:
            [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
        case .withoutGreen:
            [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
        }
    }
}

/// How far apart two colours look, in Oklab: 0 for the same one, and 1 for black and white.
private func distance(_ one: Color.Resolved, _ other: Color.Resolved, _ sight: Sight) -> Float {
    func times(_ rows: [SIMD3<Float>], _ value: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3((rows[0] * value).sum(), (rows[1] * value).sum(), (rows[2] * value).sum())
    }
    func lab(_ color: Color.Resolved) -> SIMD3<Float> {
        let seen = times(sight.matrix, [color.linearRed, color.linearGreen, color.linearBlue])
            .clamped(lowerBound: .zero, upperBound: .one)
        let cones = times(
            [
                [0.4122215, 0.5363325, 0.0514460], [0.2119035, 0.6806995, 0.1073970],
                [0.0883025, 0.2817188, 0.6299787],
            ], seen)
        return times(
            [
                [0.2104543, 0.7936178, -0.0040720], [1.9779985, -2.4285922, 0.4505937],
                [0.0259040, 0.7827718, -0.8086758],
            ], SIMD3(cbrt(cones.x), cbrt(cones.y), cbrt(cones.z)))
    }
    let difference = lab(one) - lab(other)
    return (difference * difference).sum().squareRoot()
}
