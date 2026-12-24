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

    /// The iPhone app carries the watch app, and iOS installs it only if these IDs fit together.
    @Test func carriesTheWatchApp() throws {
        let folder = Bundle.main.bundleURL.appending(path: "Watch/ParcFermeWatch.app")
        let watch = try #require(Bundle(url: folder))
        #expect(watch.bundleIdentifier == "\(appID).watchkitapp")
        #expect(watch.object(forInfoDictionaryKey: "WKCompanionAppBundleIdentifier") as? String == appID)
        #expect(watch.object(forInfoDictionaryKey: "CFBundleIcons") != nil)

        let complications = try #require(Bundle(url: folder.appending(path: "PlugIns/ParcFermeWatchWidgets.appex")))
        #expect(complications.bundleIdentifier == "\(appID).watchkitapp.widgets")
        let settings = try #require(complications.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(settings["NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension")

        // The same name and App Group as on the iPhone, which is where both look for the data.
        for bundle in [watch, complications] {
            #expect(AppIdentity(infoDictionary: bundle.infoDictionary ?? [:]) == AppIdentity.current)
        }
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
