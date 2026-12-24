import Foundation
import ParcFermeKit
import Testing

@testable import ParcFerme

/// Checks what only the running app can tell. `BuiltAppTests` in the package reads its property lists.
struct BundleTests {
    @Test func sharedContainerIsReachable() {
        #expect(AppIdentity.current.sharedContainerURL != nil)
    }

    @Test func bundledCalendarIsReadable() {
        #expect(PublishedCalendar.bundled.isEmpty == false)
    }

    @Test func testsNeverUseTheNetwork() {
        #expect(SeasonUpdater.live == nil)
    }
}
