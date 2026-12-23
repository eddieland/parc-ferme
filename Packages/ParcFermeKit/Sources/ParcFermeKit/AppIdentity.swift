import Foundation

/// The names set in `Config/App.xcconfig`, read back from the running bundle's Info.plist.
///
/// The app and the widget extension each carry them, so code never repeats a name or an ID.
public struct AppIdentity: Equatable, Sendable {
    public let displayName: String
    public let appGroupID: String

    /// Returns nil if a value is missing, empty, or still holds an unexpanded build setting.
    public init?(infoDictionary: [String: Any]) {
        func value(_ key: String) -> String? {
            guard let text = infoDictionary[key] as? String, !text.isEmpty, !text.contains("$(") else { return nil }
            return text
        }
        guard let displayName = value("CFBundleDisplayName"), let appGroupID = value("AppGroupID") else { return nil }
        self.displayName = displayName
        self.appGroupID = appGroupID
    }

    public static let current: AppIdentity = {
        guard let identity = AppIdentity(infoDictionary: Bundle.main.infoDictionary ?? [:]) else {
            fatalError("CFBundleDisplayName or AppGroupID is missing from this bundle's Info.plist")
        }
        return identity
    }()

    /// The folder the app and its widgets share, or nil if this build does not have the App Group entitlement.
    public var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }
}
