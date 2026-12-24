import Foundation

/// The names set in `Config/App.xcconfig`, read back from the running bundle's Info.plist.
///
/// The app and the widget extension each carry them, so code never repeats a name or an ID.
public struct AppIdentity: Equatable, Sendable {
    public let displayName: String
    public let version: String
    public let appGroupID: String

    /// Returns nil if a value is missing, empty, or still holds an unexpanded build setting.
    public init?(infoDictionary: [String: Any]) {
        func value(_ key: String) -> String? {
            guard let text = infoDictionary[key] as? String, !text.isEmpty, !text.contains("$(") else { return nil }
            return text
        }
        guard let displayName = value("CFBundleDisplayName"), let version = value("CFBundleShortVersionString"),
            let appGroupID = value("AppGroupID")
        else { return nil }
        self.displayName = displayName
        self.version = version
        self.appGroupID = appGroupID
    }

    public static let current: AppIdentity = {
        guard let identity = Self(infoDictionary: Bundle.main.infoDictionary ?? [:]) else {
            fatalError(
                "CFBundleDisplayName, CFBundleShortVersionString or AppGroupID is missing from this bundle's Info.plist"
            )
        }
        return identity
    }()

    /// How the app names itself to a web API, such as `ExampleApp/1.2.3`.
    public var userAgent: String {
        // A product name in this header can have only these characters.
        let product = displayName.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return "\(product.isEmpty ? "App" : product)/\(version)"
    }

    /// The folder the app and its widgets share, or nil if this build does not have the App Group entitlement.
    public var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    /// The settings they share, or the bundle's own in such a build.
    var sharedDefaults: UserDefaults {
        guard sharedContainerURL != nil else { return .standard }
        return UserDefaults(suiteName: appGroupID) ?? .standard
    }
}
