import Foundation

/// What the watch cannot know by itself: the theme, whose row always shows in the standings, whether big races may
/// show, the series that are followed, and the person's own starts. All are chosen on the iPhone, which sends them.
/// Everything else the watch fetches itself.
public struct PhoneChoices: Equatable, Sendable {
    public let theme: Theme
    /// The IDs of the favourites, as in the API.
    public let favourites: [Championship: String]
    public let showsBigRaces: Bool
    /// The series besides Formula 1 that are followed.
    public let followedSeries: Set<BigRace.Series>
    /// What is chosen for single sessions. Nil if the iPhone does not say or cannot read it: then the watch keeps what
    /// it has.
    public let sessions: SessionChoices?
    /// When the iPhone last found a change in the calendar. A watch whose calendar is older asks for it again.
    public let calendarChange: Date?

    public init(
        theme: Theme, favourites: [Championship: String], showsBigRaces: Bool = true,
        followedSeries: Set<BigRace.Series> = [], sessions: SessionChoices? = nil, calendarChange: Date? = nil
    ) {
        self.theme = theme
        self.favourites = favourites
        self.showsBigRaces = showsBigRaces
        self.followedSeries = followedSeries
        self.sessions = sessions
        self.calendarChange = calendarChange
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
        // Nor of a series that this app does not know yet.
        followedSeries = Set((message["followedSeries"] as? [String] ?? []).compactMap(BigRace.Series.init))
        sessions = (message["sessions"] as? Data).flatMap { try? JSONDecoder().decode(SessionChoices.self, from: $0) }
        calendarChange = message["calendarChange"] as? Date
    }

    public var message: [String: Any] {
        var message: [String: Any] = ["theme": theme.id, "bigRaces": showsBigRaces ? "on" : "off"]
        for (championship, id) in favourites { message[championship.rawValue] = id }
        message["followedSeries"] = followedSeries.map(\.rawValue).sorted()
        message["sessions"] = sessions.flatMap { try? JSONEncoder().encode($0) }
        message["calendarChange"] = calendarChange
        return message
    }
}

/// Keeps the iPhone's choices on the watch, for the app and its complications.
public struct PhoneChoicesStore {
    private let defaults: UserDefaults
    private let seasons: SeasonStore

    /// Tests pass their own. Everything else uses `shared`.
    public init(defaults: UserDefaults, seasons: SeasonStore) {
        self.defaults = defaults
        self.seasons = seasons
    }

    /// In the App Group, where the app and its complications find it.
    public static var shared: Self { Self(defaults: AppIdentity.current.sharedDefaults, seasons: .shared) }

    /// The last that came. Before the first it is Lime, and no favourite.
    public var choices: PhoneChoices {
        get {
            PhoneChoices(
                theme: ThemeStore(defaults: defaults).theme,
                favourites: Championship.allCases.reduce(into: [:]) { $0[$1] = defaults.string(forKey: key($1)) },
                showsBigRaces: BigRaceStore(defaults: defaults).isOn,
                followedSeries: BigRaceStore(defaults: defaults).followed, sessions: try? seasons.choices.choices(),
                calendarChange: seasons.phoneChange)
        }
        nonmutating set {
            // Where every widget and screen reads it.
            ThemeStore(defaults: defaults).theme = newValue.theme
            BigRaceStore(defaults: defaults).isOn = newValue.showsBigRaces
            BigRaceStore(defaults: defaults).followed = newValue.followedSeries
            for championship in Championship.allCases {
                defaults.set(newValue.favourites[championship], forKey: key(championship))
            }
            // If one of them cannot be saved, the next run of the app gets the message again.
            if let sessions = newValue.sessions { _ = try? seasons.choices.change { $0 = sessions } }
            if let change = newValue.calendarChange { seasons.phoneChange = change }
        }
    }

    private func key(_ championship: Championship) -> String { "favourite-\(championship.rawValue)" }
}
