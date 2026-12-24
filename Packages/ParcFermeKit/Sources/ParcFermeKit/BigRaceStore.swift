import Foundation

/// Whether the big races may show, saved where the app, the widgets and the complications can all read it.
public struct BigRaceStore {
    private let defaults: UserDefaults

    /// Tests pass their own defaults. Everything else uses `shared`.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The store in the App Group, as `ThemeStore.shared`.
    public static var shared: Self { Self(defaults: AppIdentity.current.sharedDefaults) }

    /// On until somebody turns it off.
    public var isOn: Bool {
        get { defaults.object(forKey: "showsBigRaces") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "showsBigRaces") }
    }

    /// The races to count down to: none when it is off.
    public var races: [BigRace] { isOn ? BigRace.bundled : [] }
}
