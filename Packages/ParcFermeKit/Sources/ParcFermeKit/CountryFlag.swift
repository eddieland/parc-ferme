import ImageIO
import SwiftUI
import WidgetKit

/// The small drawn flag of a country, to stand beside a race's name. The files are made by `design/flags/print.py`.
///
/// Nothing, and no gap, if the country has no flag here, where the system shows pictures without their colours, because
/// many flags look alike there, and beside very large text, which needs the room more. VoiceOver skips it, so the text
/// says the country: see `Race.spokenName`.
public struct CountryFlag: View {
    let country: String

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.dynamicTypeSize) private var textSize
    /// Up to a third more at the largest size before the accessibility sizes.
    @ScaledMetric private var height: Double

    /// - Parameters:
    ///   - country: where the race is held.
    ///   - height: at the default text size.
    public init(_ country: String, height: Double = 20) {
        self.country = country
        _height = ScaledMetric(wrappedValue: height, relativeTo: .headline)
    }

    public var body: some View {
        if renderingMode == .fullColor, !textSize.isAccessibilitySize, let image = flagImage(of: country) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                .frame(height: height)
                // So that it never makes a line of text higher.
                .padding(.vertical, -height / 4)
                // Its middle is at the middle of the capital letters beside it.
                .alignmentGuide(.firstTextBaseline) { [height] flag in flag[VerticalAlignment.center] + height * 0.3 }
        }
    }
}

/// A text and, right after it, the flag of a country, if both fit at full size: the text never gives way.
public struct FlaggedText: View {
    let text: Text
    let country: String?

    public init(_ text: Text, country: String?) {
        self.text = text
        self.country = country
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            if let country {
                // Any wider, and "Qualifying" would have no flag in the small widget of the smallest iPhone.
                HStack(alignment: .firstTextBaseline, spacing: 3.5) {
                    text
                    CountryFlag(country)
                }
            }
            text
        }
    }
}

extension Race {
    /// What VoiceOver says for the name: with the country, unless the name or the town says it already.
    public func spokenName(withPlace: Bool) -> String {
        let text = [name, withPlace ? place : nil].compactMap(\.self).joined(separator: ", ")
        let words = " " + folded(text)
        let names = flagCode(of: country).flatMap { code in spellings.first { $0.key == code }?.value } ?? [country]
        return names.contains { words.contains(" " + folded($0)) } ? text : "\(text), \(country)"
    }
}

/// The file's code, the country's two ISO letters, or nil if there is no flag for it. The case, accents and anything
/// that is not a letter do not matter.
func flagCode(of country: String) -> String? {
    flagCodes[letters(of: country)]
}

/// Not kept: it is about 57 KB, and quick to read again.
func flagImage(of country: String) -> CGImage? {
    guard let code = flagCode(of: country),
        let url = Bundle.module.url(forResource: "flag-\(code)", withExtension: "png"),
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

private func letters(of text: String) -> String { folded(text).filter(\.isLetter) }

private func folded(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
}

/// The spellings of each country, first as the published calendar has it.
private let spellings: KeyValuePairs = [
    "ae": ["UAE", "United Arab Emirates"],
    "ar": ["Argentina"],
    "at": ["Austria"],
    "au": ["Australia"],
    "az": ["Azerbaijan"],
    "be": ["Belgium"],
    "bh": ["Bahrain"],
    "br": ["Brazil", "Brasil"],
    "ca": ["Canada"],
    "cn": ["China", "People's Republic of China"],
    "de": ["Germany"],
    "es": ["Spain"],
    "fr": ["France"],
    "gb": ["UK", "United Kingdom", "Great Britain", "Britain"],
    "hu": ["Hungary"],
    "in": ["India"],
    "it": ["Italy"],
    "jp": ["Japan"],
    "kr": ["Korea", "South Korea", "Republic of Korea"],
    "ma": ["Morocco"],
    "mc": ["Monaco"],
    "mx": ["Mexico"],
    "my": ["Malaysia"],
    "nl": ["Netherlands", "The Netherlands", "Holland"],
    "pt": ["Portugal"],
    "qa": ["Qatar"],
    "rw": ["Rwanda"],
    "sa": ["Saudi Arabia", "KSA", "Kingdom of Saudi Arabia"],
    "sg": ["Singapore"],
    "th": ["Thailand"],
    "tr": ["Türkiye", "Turkey"],
    "us": ["USA", "US", "United States", "United States of America"],
    "za": ["South Africa"],
]

private let flagCodes = Dictionary(
    uniqueKeysWithValues: spellings.flatMap { code, names in names.map { (letters(of: $0), code) } })
