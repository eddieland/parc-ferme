import Foundation

/// Keeps the chosen theme where both the app and its widgets can read it.
public struct ThemeStore {
    private let defaults: UserDefaults

    /// Tests pass their own defaults. Everything else uses `shared`.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The store in the App Group, or the bundle's own defaults in a build without that entitlement.
    public static var shared: Self {
        let identity = AppIdentity.current
        guard identity.sharedContainerURL != nil, let defaults = UserDefaults(suiteName: identity.appGroupID) else {
            return Self(defaults: .standard)
        }
        return Self(defaults: defaults)
    }

    /// The chosen theme, or Lime if the saved ID is not known.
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
