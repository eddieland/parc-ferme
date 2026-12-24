import SwiftUI

/// What a team's mark says in one season: a code, a colour and a pattern. `TeamMark` draws it, always in the same way.
///
/// A team with an entry in `Resources/team-marks.json` looks as that says. Every other team gets a mark by itself from
/// its ID and name, always the same one: grey, because a colour here always means that somebody looked it up.
public struct TeamPlate: Hashable, Sendable {
    /// How the band at the front of the plate is drawn: the second sign beside the code, also without any colour. The
    /// order must never change, because the automatic marks count on it.
    enum Pattern: String, CaseIterable, Decodable {
        case plain, bar, bars, slant, halves, dots, chevron, steps
    }

    /// What VoiceOver says.
    let name: String
    /// Two or three letters.
    let code: String
    /// Nil without a colour that is known for certain.
    let color: Color.Resolved?
    /// The band's, if it is not that of the letters.
    let bandColor: Color.Resolved?
    let pattern: Pattern

    /// The colour of the plate.
    var ground: Color.Resolved { color ?? Self.unknown }

    /// Black or white, whichever is easier to read on the plate: one of them has 4.5:1 on every colour there is.
    var ink: Color.Resolved {
        let light = 0.2126 * ground.linearRed + 0.7152 * ground.linearGreen + 0.0722 * ground.linearBlue
        // Where both have the same contrast.
        return light > 0.179 ? Color.Resolved(red: 0, green: 0, blue: 0) : Color.Resolved(red: 1, green: 1, blue: 1)
    }

    static let unknown = Color.Resolved(red: 0.357, green: 0.4, blue: 0.451)
}

extension Team {
    /// The team as it was in this season.
    func plate(in year: Int) -> TeamPlate {
        let entry = TeamEntry.all[id]?.first { $0.years.contains(year) }
        return TeamPlate(
            name: shortName, code: entry?.code ?? automaticCode, color: entry?.color, bandColor: entry?.bandColor,
            pattern: entry?.pattern ?? automaticPattern)
    }

    /// "KOJ" for Kojima, "LBR" for Lotus-BRM, "DTO" for De Tomaso-Osca.
    private var automaticCode: String {
        let plain = shortName.folding(options: .diacriticInsensitive, locale: nil)
        let words = plain.split { !$0.isLetter && !$0.isNumber }
        let letters =
            switch words.count {
            case 0: id.prefix(3)
            case 1: words[0].prefix(3)
            case 2: words[0].prefix(1) + words[1].prefix(2)
            default: Substring(words.prefix(3).compactMap(\.first))
            }
        return letters.uppercased()
    }

    /// Not Swift's own hash, which is another one each time that the app starts.
    private var automaticPattern: TeamPlate.Pattern {
        let hash = id.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        let all = TeamPlate.Pattern.allCases
        return all[Int(hash % UInt64(all.count))]
    }
}

/// One line of `Resources/team-marks.json`: how a team looks from one season until another.
struct TeamEntry: Decodable {
    let id: String
    let years: ClosedRange<Int>
    let code: String
    /// Left out if the sources do not agree, or if it was only a tobacco sponsor's: the plate is grey then.
    let color: Color.Resolved?
    let bandColor: Color.Resolved?
    /// Left out, it is the automatic one.
    let pattern: TeamPlate.Pattern?
    /// Which of the file's sources names the colour.
    let source: String?

    private enum CodingKeys: CodingKey {
        case id, from, to, code, color, bandColor, pattern, source
    }

    /// Throws if anything cannot be right.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func check(_ isRight: Bool, _ key: CodingKeys, _ problem: String) throws {
            guard isRight else {
                throw DecodingError.dataCorruptedError(forKey: key, in: values, debugDescription: problem)
            }
        }
        func color(_ key: CodingKeys) throws -> Color.Resolved? {
            guard let text = try values.decodeIfPresent(String.self, forKey: key) else { return nil }
            let hex = UInt32(text, radix: 16)
            try check(text.count == 6 && hex != nil, key, "Not six hexadecimal digits")
            func part(_ shift: UInt32) -> Float { Float((hex ?? 0) >> shift & 0xff) / 255 }
            return Color.Resolved(red: part(16), green: part(8), blue: part(0))
        }

        id = try values.decode(String.self, forKey: .id)
        let from = try values.decode(Int.self, forKey: .from)
        // Without an end it still looks like this.
        let to = try values.decodeIfPresent(Int.self, forKey: .to) ?? .max
        try check(1950 <= from && from <= to, .from, "Before 1950, or after its end")
        years = from...to
        code = try values.decode(String.self, forKey: .code)
        try check(code.wholeMatch(of: /[A-Z0-9]{2,3}/) != nil, .code, "Not two or three capitals")
        self.color = try color(.color)
        bandColor = try color(.bandColor)
        pattern = try values.decodeIfPresent(TeamPlate.Pattern.self, forKey: .pattern)
        try check(bandColor == nil || (pattern ?? .plain) != .plain, .bandColor, "It has no band")
        source = try values.decodeIfPresent(String.self, forKey: .source)
        try check((self.color == nil) == (source == nil), .source, "A colour needs one, and only a colour")
    }

    struct List: Decodable {
        let sources: [String: URL]
        let marks: [TeamEntry]
    }

    static let list: List = {
        guard let url = Bundle.module.url(forResource: "team-marks", withExtension: "json") else {
            fatalError("The list of team marks is missing")
        }
        do {
            return try JSONDecoder().decode(List.self, from: Data(contentsOf: url))
        } catch {
            fatalError("The list of team marks cannot be read: \(error)")
        }
    }()

    /// By the API's ID.
    static let all = Dictionary(grouping: list.marks, by: \.id)
}
