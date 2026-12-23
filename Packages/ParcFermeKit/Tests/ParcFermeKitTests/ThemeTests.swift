import Foundation
import SwiftUI
import Testing

@testable import ParcFermeKit

struct ThemeTests {
    /// A saved choice and the icon files depend on these, so an ID may be added but never changed.
    @Test func idsAreStable() {
        #expect(
            Theme.all.map(\.id) == [
                "lime", "ice", "redHot", "charge", "tangerine", "runway", "blueberry", "workshop", "disco", "riptide",
                "loaded", "blackTie",
            ])
        #expect(Set(Theme.all.map(\.id)).count == Theme.all.count)
    }

    @Test func onlyTheDefaultUsesTheMainIcon() {
        #expect(Theme.all.filter { $0.alternateIconName == nil } == [.lime])
    }

    @Test func onlyLoadedHasAnEmojiAndItsNameLeavesItOut() {
        #expect(Theme.all.filter { $0.emoji != nil }.map(\.title) == ["💸 Loaded"])
        #expect(Theme.all.last { $0.emoji != nil }?.name == "Loaded")
    }

    @Test(arguments: Theme.all)
    func textIsReadable(theme: Theme) {
        #expect(contrast(theme.text, theme.field) >= 4.5)
        #expect(contrast(theme.accent, theme.field) >= 4.5)
    }

    /// Against the system's white and grouped grey in light mode, and black and its raised greys in dark mode.
    @Test(arguments: Theme.all)
    func tintsAreReadable(theme: Theme) {
        for white in [1, 0.949] {
            #expect(contrast(theme.tint(for: .light), Color(white: white)) >= 4.5)
        }
        for white in [0, 0.11, 0.173] {
            #expect(contrast(theme.tint(for: .dark), Color(white: white)) >= 4.5)
        }
    }

    @Test(arguments: Theme.all)
    func carImageIsBundled(theme: Theme) {
        #expect(Bundle.module.url(forResource: theme.carImageName, withExtension: "png") != nil)
    }

    @Test(arguments: Theme.all)
    func patternReachesBehindTheCar(theme: Theme) {
        guard let pattern = theme.pattern else { return }
        let bounds = pattern.path.boundingRect
        #expect(!bounds.isEmpty)
        #expect(bounds.maxX >= ThemePattern.size.width * 0.7)
    }

    private func contrast(_ one: Color, _ other: Color) -> Float {
        let values = [one, other].map { color in
            let color = color.resolve(in: EnvironmentValues())
            return 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue + 0.05
        }
        return values.max()! / values.min()!
    }
}
