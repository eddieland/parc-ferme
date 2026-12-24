import SwiftUI

/// The colours, pattern and app icon that the owner can choose. Themes are named for their look.
public struct Theme: Identifiable, Equatable, Sendable {
    /// Saved on the device and used in file names, so it must never change.
    public let id: String
    /// Without the emoji, so this is also what VoiceOver should read.
    public let name: String
    public var emoji: String?

    /// The car's paint. It and `ground` must match `design/recolor.py`, which makes the app icons.
    public let car: Color
    /// Behind the car in the app icon.
    public let ground: Color
    /// Behind a widget's text, with `text` and `accent` readable on it.
    public let field: Color
    public let text: Color
    public let accent: Color
    public var pattern: ThemePattern?
    public var patternColor: Color = .clear

    let lightTint: Color
    let darkTint: Color

    /// The field moved away from the text's colour, for a shadow behind the text.
    var lift: Color {
        isLight ? field.mix(with: .white, by: 0.55) : field.mix(with: .black, by: 0.6)
    }

    /// Whether the field is light, with dark text on it.
    public var isLight: Bool { text != .white }

    /// For text that steps back, such as a session that is over. It is as pale as every theme can still be read.
    public static let quietOpacity = 0.82

    public var title: String { [emoji, name].compactMap(\.self).joined(separator: " ") }

    /// Nil for the default theme, whose icon is the app's main one.
    public var alternateIconName: String? { self == .lime ? nil : "AppIcon-\(id)" }

    /// The theme's colour for text and controls, readable on the system backgrounds.
    public func tint(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? darkTint : lightTint
    }
}

extension Theme {
    /// The default.
    public static let lime = Theme(
        id: "lime", name: "Lime",
        car: Color(hex: 0x9ee00a),
        ground: Color(hex: 0x33c6fb), field: Color(hex: 0x10204a), text: .white, accent: Color(hex: 0xa8ee1f),
        lightTint: Color(hex: 0x527505), darkTint: Color(hex: 0xa8ee1f))

    /// Every theme, in the order shown. To add one, also add its car and ground to `design/recolor.py` and run that.
    public static let all = [
        lime,
        Theme(
            id: "ice", name: "Ice",
            car: Color(hex: 0x00cdb8),
            ground: Color(hex: 0x66737b), field: Color(hex: 0x12201f), text: .white, accent: Color(hex: 0x00d7c0),
            pattern: .rays, patternColor: Color(hex: 0x00d7c0),
            lightTint: Color(hex: 0x00796c), darkTint: Color(hex: 0x00d7c0)),
        Theme(
            id: "redHot", name: "Red Hot",
            car: Color(hex: 0xe3141e),
            ground: Color(hex: 0xffcf24), field: Color(hex: 0xbf0f1a), text: .white, accent: Color(hex: 0xffd633),
            pattern: .band, patternColor: Color(hex: 0xffd633),
            lightTint: Color(hex: 0xd7131c), darkTint: Color(hex: 0xff615a)),
        Theme(
            id: "charge", name: "Charge",
            car: Color(hex: 0x2446b4),
            ground: Color(hex: 0xf2444c), field: Color(hex: 0x1b2a6b), text: .white, accent: Color(hex: 0xffd02e),
            pattern: .sun, patternColor: Color(hex: 0xf2444c),
            lightTint: Color(hex: 0x2446b4), darkTint: Color(hex: 0x7b94e5)),
        Theme(
            id: "tangerine", name: "Tangerine",
            car: Color(hex: 0xff8000),
            ground: Color(hex: 0x4cc3f7), field: Color(hex: 0xff8000),
            text: Color(hex: 0x201307), accent: Color(hex: 0x201307),
            pattern: .swoosh, patternColor: Color(hex: 0x4cc3f7),
            lightTint: Color(hex: 0xa85400), darkTint: Color(hex: 0xff8000)),
        Theme(
            id: "runway", name: "Runway",
            car: Color(hex: 0xcda349),
            ground: Color(hex: 0x1d6b4a), field: Color(hex: 0x0e3a28), text: .white, accent: Color(hex: 0xe8c46c),
            pattern: .ribbon, patternColor: Color(hex: 0xc3202f),
            lightTint: Color(hex: 0x1d6b4a), darkTint: Color(hex: 0xe8c46c)),
        Theme(
            id: "blueberry", name: "Blueberry",
            car: Color(hex: 0x3a5cff),
            ground: Color(hex: 0xe6ebf8), field: Color(hex: 0xf1f4fe),
            text: Color(hex: 0x14225e), accent: Color(hex: 0x1d3fd6),
            pattern: .slashes, patternColor: Color(hex: 0x1d3fd6),
            lightTint: Color(hex: 0x1d3fd6), darkTint: Color(hex: 0x778fff)),
        Theme(
            id: "workshop", name: "Workshop",
            car: Color(hex: 0xe00025),
            ground: Color(hex: 0xc9ced3), field: Color(hex: 0xf3f3f4),
            text: Color(hex: 0x1b1b1d), accent: Color(hex: 0xcc001e),
            pattern: .blocks, patternColor: Color(hex: 0x1b1b1d),
            lightTint: Color(hex: 0xcc001e), darkTint: Color(hex: 0xff5e76)),
        Theme(
            id: "disco", name: "Disco",
            car: Color(hex: 0xc3c9ce),
            ground: Color(hex: 0xee1237), field: Color(hex: 0x1f2225), text: .white, accent: Color(hex: 0xff6577),
            pattern: .dots, patternColor: Color(hex: 0xee1237),
            lightTint: Color(hex: 0xd70f31), darkTint: Color(hex: 0xff6577)),
        Theme(
            id: "riptide", name: "Riptide",
            car: Color(hex: 0x1257f0),
            ground: Color(hex: 0x9ad8ff), field: Color(hex: 0x0c2c8c), text: .white, accent: Color(hex: 0x7fd0ff),
            pattern: .waves, patternColor: Color(hex: 0x7fd0ff),
            lightTint: Color(hex: 0x1257f0), darkTint: Color(hex: 0x7fd0ff)),
        Theme(
            id: "loaded", name: "Loaded", emoji: "💸",
            car: Color(hex: 0x007f66),
            ground: Color(hex: 0xcfe83a), field: Color(hex: 0x00594c), text: .white, accent: Color(hex: 0xd3f03a),
            pattern: .pinstripes, patternColor: Color(hex: 0xd3f03a),
            lightTint: Color(hex: 0x007a62), darkTint: Color(hex: 0xd3f03a)),
        Theme(
            id: "blackTie", name: "Black Tie",
            car: Color(hex: 0x3a4048),
            ground: Color(hex: 0xdcbc72), field: Color(hex: 0x101113), text: .white, accent: Color(hex: 0xe3c27a),
            pattern: .chevrons, patternColor: Color(hex: 0xe3c27a),
            lightTint: Color(hex: 0x856721), darkTint: Color(hex: 0xe3c27a)),
    ]
}

extension Team {
    /// Close to the paint of its cars, for a small mark only. Nil for a team that is not known here.
    var color: Color? { Self.colors[id] }

    /// By the API's IDs.
    static let colors: [String: Color] = [
        "alpine": Color(hex: 0xff87bc),
        "aston_martin": Color(hex: 0x00755f),
        "audi": Color(hex: 0xb8bcc0),
        "cadillac": Color(hex: 0x2b2d30),
        "ferrari": Color(hex: 0xdc0418),
        "haas": Color(hex: 0xf2f2f2),
        "mclaren": Color(hex: 0xff8000),
        "mercedes": Color(hex: 0x00d2be),
        "rb": Color(hex: 0x6c98ff),
        "red_bull": Color(hex: 0x23408e),
        "williams": Color(hex: 0x1868db),
    ]
}

extension Color {
    fileprivate init(hex: UInt32) {
        func part(_ shift: UInt32) -> Double { Double(hex >> shift & 0xff) / 255 }
        self.init(red: part(16), green: part(8), blue: part(0))
    }
}
