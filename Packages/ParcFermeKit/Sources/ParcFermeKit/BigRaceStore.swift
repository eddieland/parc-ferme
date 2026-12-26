import Foundation

/// Whether the big races may show, and which series somebody follows, saved where the app, the widgets and the
/// complications can all read it.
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

    /// The series that somebody follows: none at first. It is kept while the big races are off, and then does nothing.
    public var followed: Set<BigRace.Series> {
        get { Set((defaults.stringArray(forKey: "followedSeries") ?? []).compactMap(BigRace.Series.init)) }
        nonmutating set { defaults.set(newValue.map(\.rawValue).sorted(), forKey: "followedSeries") }
    }

    /// The series whose seasons and races can be shown now.
    public var activeSeries: Set<BigRace.Series> { isOn ? followed : [] }

    /// The races to count down to: none when it is off.
    public var races: [BigRace] { isOn ? listed : [] }

    /// The races of the list in the app, which can be read while it is off too: what everybody sees, and the series
    /// that is followed.
    public var listed: [BigRace] {
        let followed = activeSeries
        return BigRace.bundled.filter { race in
            !race.isForFollowersOnly || race.series.map(followed.contains) == true
        }
    }

    /// The races of the series that somebody follows, also the ones that everybody sees. None while it is off.
    public var followedRaces: [BigRace] {
        let followed = followed
        return races.filter { $0.series.map(followed.contains) == true }
    }

    /// The races in the app that do not show, because of what the person chose. That is no news to them.
    public var hidden: [BigRace] {
        let shown = Set(races)
        return BigRace.bundled.filter { !shown.contains($0) }
    }
}

/// The two seasons on the iPhone's first screen. The choice lives only as long as that screen.
public enum HomeSeason: Hashable, Sendable {
    case formula1, wec

    /// Falls back to Formula 1 if WEC is no longer followed or the big races are off.
    public func available(in series: Set<BigRace.Series>) -> Self {
        series.contains(.wec) ? self : .formula1
    }

    /// A deliberate swipe toward the leading or trailing edge, in points. Vertical drags still scroll the list.
    public func afterSwipe(towardLeading: Double, vertical: Double) -> Self {
        guard abs(towardLeading) >= 48, abs(towardLeading) > 1.5 * abs(vertical) else { return self }
        return towardLeading > 0 ? .wec : .formula1
    }
}
