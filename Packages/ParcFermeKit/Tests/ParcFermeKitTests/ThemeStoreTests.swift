import Foundation
import Testing

@testable import ParcFermeKit

final class ThemeStoreTests {
    private let suite = "ThemeStoreTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private var store: ThemeStore { ThemeStore(defaults: defaults) }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit {
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func startsWithLimeAndAMatchingIcon() {
        #expect(store.theme == .lime)
        #expect(store.matchesAppIcon)
    }

    @Test(arguments: Theme.all)
    func remembersTheTheme(theme: Theme) {
        store.theme = theme
        #expect(defaults.string(forKey: "theme") == theme.id)
        #expect(store.theme == theme)
    }

    @Test func remembersTheIconChoice() {
        store.matchesAppIcon = false
        #expect(!store.matchesAppIcon)
        store.matchesAppIcon = true
        #expect(store.matchesAppIcon)
    }

    @Test func unknownThemeFallsBackToLime() {
        store.theme = Theme.all[1]
        defaults.set("gone", forKey: "theme")
        #expect(store.theme == .lime)
    }
}
