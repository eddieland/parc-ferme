import Foundation
import Testing

@testable import ParcFermeKit

struct PhoneChoicesTests {
    @Test(arguments: [[:], [.drivers: "one"], [.drivers: "one", .constructors: "two"]] as [[Championship: String]])
    func arriveAsTheyWereSent(favourites: [Championship: String]) {
        for theme in Theme.all {
            let choices = PhoneChoices(theme: theme, favourites: favourites)
            #expect(PhoneChoices(message: choices.message) == choices)
        }
    }

    @Test func anEmptyMessageChangesNothing() {
        #expect(PhoneChoices(message: [:]) == nil)
    }

    /// The app on the iPhone can be newer than the one on the watch.
    @Test func whatIsNotKnownDoesNoHarm() {
        let choices = PhoneChoices(message: ["theme": "later", "drivers": "one", "sent": Date.now, "more": 1])
        #expect(choices == PhoneChoices(theme: .lime, favourites: [.drivers: "one"]))
    }

    @Test func areKeptAndCleared() throws {
        let name = "PhoneChoicesTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PhoneChoicesStore(defaults: defaults)
        #expect(store.choices == PhoneChoices(theme: .lime, favourites: [:]))
        let choices = PhoneChoices(theme: Theme.all[3], favourites: [.drivers: "one", .constructors: "two"])
        store.choices = choices
        #expect(store.choices == choices)
        // The next-session complication reads only the theme.
        #expect(ThemeStore(defaults: defaults).theme == Theme.all[3])
        store.choices = PhoneChoices(theme: .lime, favourites: [.constructors: "two"])
        #expect(store.choices.favourites == [.constructors: "two"])
    }

    @Test(
        arguments: [
            ([], nil, nil), ([], "one", nil), (["one"], nil, "one"), (["two", "one"], nil, "one"),
            (["one", "two"], "two", "two"), (["one", "two"], "three", "one"),
        ] as [([String], String?, String?)])
    func oneOfSeveralFavouritesStays(widgets: [String], last: String?, sent: String?) {
        #expect(PhoneChoices.favourite(of: widgets, last: last) == sent)
        #expect(PhoneChoices.favourite(of: widgets.reversed(), last: last) == sent)
    }
}
