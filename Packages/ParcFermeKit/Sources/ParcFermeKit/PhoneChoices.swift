import Foundation

/// What the watch cannot know by itself: the theme, whose row always shows in the standings, and whether big races may
/// show. All are chosen on the iPhone, which sends them. Everything else the watch fetches itself.
public struct PhoneChoices: Equatable, Sendable {
    public let theme: Theme
    /// The IDs of the favourites, as in the API.
    public let favourites: [Championship: String]
    public let showsBigRaces: Bool

    public init(theme: Theme, favourites: [Championship: String], showsBigRaces: Bool = true) {
        self.theme = theme
        self.favourites = favourites
        self.showsBigRaces = showsBigRaces
    }

    /// The favourite to send, from those of the widgets on the iPhone. Each widget has its own, and iOS gives them in
    /// no fixed order, so the one that was sent last stays for as long as a widget has it.
    public static func favourite(of widgets: [String], last: String?) -> String? {
        if let last, widgets.contains(last) { return last }
        return widgets.min()
    }

    // MARK: As a message

    /// Nil if this is not such a message. A theme from a newer app on the iPhone gives Lime, as in `ThemeStore`.
    public init?(message: [String: Any]) {
        guard let id = message["theme"] as? String else { return nil }
        theme = Theme.all.first { $0.id == id } ?? .lime
        favourites = Championship.allCases.reduce(into: [:]) { $0[$1] = message[$1.rawValue] as? String }
        // An older app on the iPhone does not say.
        showsBigRaces = message["bigRaces"] as? String != "off"
    }

    public var message: [String: String] {
        favourites.reduce(into: ["theme": theme.id, "bigRaces": showsBigRaces ? "on" : "off"]) { message, favourite in
            message[favourite.key.rawValue] = favourite.value
        }
    }
}

/// Keeps the iPhone's choices on the watch, for the app and its complications.
public struct PhoneChoicesStore {
    private let defaults: UserDefaults

    /// Tests pass their own defaults. Everything else uses `shared`.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// In the App Group, where the app and its complications find it.
    public static var shared: Self { Self(defaults: AppIdentity.current.sharedDefaults) }

    /// The last that came. Before the first it is Lime, and no favourite.
    public var choices: PhoneChoices {
        get {
            PhoneChoices(
                theme: ThemeStore(defaults: defaults).theme,
                favourites: Championship.allCases.reduce(into: [:]) { $0[$1] = defaults.string(forKey: key($1)) },
                showsBigRaces: BigRaceStore(defaults: defaults).isOn)
        }
        nonmutating set {
            // Where every widget and screen reads it.
            ThemeStore(defaults: defaults).theme = newValue.theme
            BigRaceStore(defaults: defaults).isOn = newValue.showsBigRaces
            for championship in Championship.allCases {
                defaults.set(newValue.favourites[championship], forKey: key(championship))
            }
        }
    }

    private func key(_ championship: Championship) -> String { "favourite-\(championship.rawValue)" }
}
