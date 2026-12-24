import Foundation
import ParcFermeKit
import Testing

@testable import ParcFerme

/// Checks the built app and the widget extension inside it, where a mistake in the project files would show.
struct BundleTests {
    let appID: String
    let widgets: Bundle

    init() throws {
        appID = try #require(Bundle.main.bundleIdentifier)
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        widgets = try #require(Bundle(url: plugIns.appending(path: "ParcFermeWidgets.appex")))
    }

    @Test func idsDeriveFromTheAppID() {
        #expect(widgets.bundleIdentifier == "\(appID).widgets")
        #expect(AppIdentity.current.appGroupID == "group.\(appID)")
    }

    @Test func widgetsShareTheAppsIdentity() throws {
        let identity = try #require(AppIdentity(infoDictionary: widgets.infoDictionary ?? [:]))
        #expect(identity == AppIdentity.current)
    }

    /// With any other value the app still builds and runs, but iOS does not offer its widgets.
    @Test func widgetsAreOfferedToTheSystem() throws {
        let settings = try #require(widgets.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(settings["NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension")
    }

    @Test func sharedContainerIsReachable() {
        #expect(AppIdentity.current.sharedContainerURL != nil)
    }

    /// iOS can only switch to an icon that is named in the app's Info.plist.
    @Test func everyThemeHasItsAppIcon() throws {
        let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        #expect(icons["CFBundlePrimaryIcon"] != nil)
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(Set(alternates.keys) == Set(Theme.all.compactMap(\.alternateIconName)))
    }

    @Test func bundledCalendarIsReadable() {
        #expect(PublishedCalendar.bundled.isEmpty == false)
    }

    /// iOS runs the refresh only if the Info.plist names it and the background mode is on.
    @Test func backgroundRefreshIsDeclared() {
        #expect(BackgroundRefresh.id == "\(appID).refresh")
        #expect(Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] == ["fetch"])
    }

    /// Without this text, iOS lets the app set no alarm at all.
    @Test func alarmsAreExplained() throws {
        let text = Bundle.main.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription") as? String
        #expect(try #require(text).isEmpty == false)
    }

    @Test func testsNeverUseTheNetwork() {
        #expect(SeasonUpdater.live == nil)
    }
}
