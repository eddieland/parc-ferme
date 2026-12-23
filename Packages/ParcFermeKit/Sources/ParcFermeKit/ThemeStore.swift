import Foundation

/// Keeps the chosen theme where both the app and its widgets can read it.
public struct ThemeStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The store in the App Group, or the bundle's own defaults in a build without that entitlement.
    public static var shared: ThemeStore {
        let identity = AppIdentity.current
        guard identity.sharedContainerURL != nil, let defaults = UserDefaults(suiteName: identity.appGroupID) else {
            return ThemeStore(defaults: .standard)
        }
        return ThemeStore(defaults: defaults)
    }

    public var theme: Theme {
        get {
            let id = defaults.string(forKey: "theme")
            return Theme.all.first { $0.id == id } ?? .lime
        }
        nonmutating set { defaults.set(newValue.id, forKey: "theme") }
    }

    /// Whether the app icon follows the theme.
    public var matchesAppIcon: Bool {
        get { defaults.object(forKey: "matchesAppIcon") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "matchesAppIcon") }
    }
}
