import Foundation
import Testing

@testable import ParcFermeKit

/// Nil in a simulator, and before the first build.
private let builtApp: URL? = ProcessInfo.processInfo.environment["BUILT_APP"]
    .map { URL(filePath: $0) }
    .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }

/// Reads the property lists of the app that `make build` made, and of the widgets and the watch app inside it, where a
/// mistake in the project files would show. `make test-kit` says where that app is.
@Suite(.enabled(if: builtApp != nil, "There is no built app: run `make build` first."))
struct BuiltAppTests {
    private static let widgetExtension = "com.apple.widgetkit-extension"

    let app: [String: Any]
    let appID: String

    init() throws {
        app = try Self.info(of: "")
        appID = try #require(app["CFBundleIdentifier"] as? String)
    }

    @Test func theWidgetsShareTheAppsIdentity() throws {
        let identity = try #require(AppIdentity(infoDictionary: app))
        #expect(identity.appGroupID == "group.\(appID)")

        let widgets = try Self.info(of: "PlugIns/ParcFermeWidgets.appex")
        #expect(widgets["CFBundleIdentifier"] as? String == "\(appID).widgets")
        #expect(AppIdentity(infoDictionary: widgets) == identity)
        // With any other value the app still builds and runs, but iOS does not offer its widgets.
        #expect(Self.extensionPoint(of: widgets) == Self.widgetExtension)
    }

    /// iOS can only switch to an icon that is named in the app's Info.plist.
    @Test func everyThemeHasItsAppIcon() throws {
        let icons = try #require(app["CFBundleIcons"] as? [String: Any])
        #expect(icons["CFBundlePrimaryIcon"] != nil)
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(Set(alternates.keys) == Set(Theme.all.compactMap(\.alternateIconName)))
    }

    /// No screen is designed for landscape.
    @Test func staysInPortrait() {
        #expect(app["UISupportedInterfaceOrientations"] as? [String] == ["UIInterfaceOrientationPortrait"])
    }

    /// The iPhone app carries the watch app, and iOS installs it only if these IDs fit together.
    @Test func carriesTheWatchApp() throws {
        let watch = try Self.info(of: "Watch/ParcFermeWatch.app")
        #expect(watch["CFBundleIdentifier"] as? String == "\(appID).watchkitapp")
        #expect(watch["WKCompanionAppBundleIdentifier"] as? String == appID)
        #expect(watch["CFBundleIcons"] != nil)

        let complications = try Self.info(of: "Watch/ParcFermeWatch.app/PlugIns/ParcFermeWatchWidgets.appex")
        #expect(complications["CFBundleIdentifier"] as? String == "\(appID).watchkitapp.widgets")
        #expect(Self.extensionPoint(of: complications) == Self.widgetExtension)

        // The same name and App Group as on the iPhone, which is where both look for the data.
        let identity = try #require(AppIdentity(infoDictionary: app))
        for info in [watch, complications] { #expect(AppIdentity(infoDictionary: info) == identity) }
    }

    /// iOS runs the refresh only if the Info.plist names it and the background mode is on.
    @Test func backgroundRefreshIsDeclared() {
        #expect(app["BGTaskSchedulerPermittedIdentifiers"] as? [String] == ["\(appID).refresh"])
        #expect(app["UIBackgroundModes"] as? [String] == ["fetch"])
    }

    /// Without this text, iOS lets the app set no alarm at all.
    @Test func alarmsAreExplained() throws {
        #expect(try #require(app["NSAlarmKitUsageDescription"] as? String).isEmpty == false)
    }

    /// Of the app itself, if the path is empty.
    private static func info(of path: String) throws -> [String: Any] {
        let app = try #require(builtApp)
        let bundle = try #require(Bundle(url: path.isEmpty ? app : app.appending(path: path)))
        return try #require(bundle.infoDictionary)
    }

    private static func extensionPoint(of info: [String: Any]) -> String? {
        (info["NSExtension"] as? [String: Any])?["NSExtensionPointIdentifier"] as? String
    }
}
