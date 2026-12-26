import ParcFermeKit
import SwiftUI
import WidgetKit

/// The next race as a poster, and the season below it.
struct HomeView: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(ReminderModel.self) private var reminders
    @Environment(StandingsModel.self) private var standings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var season = SeasonStore.shared.season(at: .now)
    /// Only for the big race. The season above has everything else.
    @State private var upNext = SeasonStore.shared.upNext(at: .now)
    @State private var sharedRace: BigRaceOutlook?
    @State private var bigRaceSuggestion: BigRace?
    @State private var championship = Championship.drivers
    /// The moment that the screens show. Stored, and not read while drawing: each new moment gives the poster a new
    /// schedule, which draws it again.
    @State private var now = Date.now
    /// Passed down, because a row whose race has not changed is not drawn again when the device moves to another zone.
    @State private var timeZone = TimeZone.current
    @State private var clockChanged = Date.distantPast
    @State private var path: [Screen] = []
    @State private var followedSeries = BigRaceStore.shared.activeSeries
    @State private var hasWidget = true
    @State private var isFetching = false

    /// What the path can hold. A tap on a widget empties it, so every link of this screen belongs here.
    enum Screen: Hashable {
        case settings, theme, standings, bigRaces
        case race(Race.ID)
        case bigRace(BigRace.ID)
        case series(BigRace.Series)
        case alarm(SessionReference)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let season {
                    SeasonList(
                        season: season, now: now, bigRace: upNext.bigRace, sharedRace: sharedRace,
                        showsWidgetHint: !hasWidget, followedSeries: followedSeries, seriesNow: upNext.now,
                        bigRaceSuggestion: bigRaceSuggestion)
                } else {
                    ContentUnavailableView("No calendar yet", systemImage: "calendar")
                        .posterTitle(themes.theme.line)
                        .posterScreen()
                }
            }
            .toolbar {
                // Like the back button, not in the accent: glass can be brighter than the field.
                let color = themes.theme.onScreen(in: colorScheme).text
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Screen.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .tint(color)
                }
                ToolbarItem {
                    NavigationLink(value: Screen.theme) {
                        Label("Theme", systemImage: "paintpalette")
                    }
                    .tint(color)
                }
                ToolbarItem {
                    NavigationLink(value: Screen.standings) {
                        Label("Standings", systemImage: "trophy")
                    }
                    .tint(color)
                }
            }
            .navigationDestination(for: Screen.self) { screen in
                destination(screen)
            }
        }
        .tint(themes.theme.tint(for: colorScheme))
        .environment(\.timeZone, timeZone)
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in timeZone = .current }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            clockChanged = .now
        }
        .onChange(of: reminders.suggestedRaceToOpen, initial: true) {
            if let id = reminders.suggestedRaceToOpen {
                reminders.suggestedRaceToOpen = nil
                path = [.bigRace(id)]
            }
        }
        .onOpenURL { link in
            if let championship = Championship(link: link) {
                self.championship = championship
                path = [.standings]
            } else if let id = BigRace.id(in: link) {
                path = BigRace.bundled.contains { $0.id == id } ? [.bigRace(id)] : []
            } else {
                // The widget can have a newer calendar than this screen.
                season = SeasonStore.shared.season(at: .now)
                let race = season?.races.first { $0.id == Race.id(in: link) }
                path = race.map { [.race($0.id)] } ?? []
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            timeZone = .current
            followedSeries = BigRaceStore.shared.activeSeries
            season = SeasonStore.shared.season(at: .now)
            standings.update()
            hasWidget = (try? await WidgetCenter.shared.currentConfigurations().isEmpty) != true
            // A favourite may have been chosen in a widget since the last time.
            await WatchLink.shared.send()
        }
        // On its own: iOS can take long to answer about notifications, and the calendar must not wait for that.
        .task(id: Planning(phase: scenePhase, season: season)) {
            guard scenePhase == .active else { return }
            await reminders.sync()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            isFetching = true
            defer { isFetching = false }
            if await SeasonUpdater.live?.refresh(isOpening: true) == true {
                season = SeasonStore.shared.season(at: .now)
                WidgetCenter.shared.reloadAllTimelines()
                await WatchLink.shared.send()
            }
            // After the calendar, which says whether there is a new result.
            if await SeasonUpdater.live?.refresh(.standings) == true {
                standings.update()
                WidgetCenter.shared.reloadAllTimelines()
                // With the switch on, the watch may show the new result too.
                await WatchLink.shared.send()
            }
        }
        .task(id: Moment(phase: scenePhase, season: season, timeZone: timeZone)) {
            guard scenePhase == .active, let season else { return }
            for change in season.changes(from: .now, in: timeZone) {
                guard (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil else { return }
                now = max(change, .now)
            }
            // The season is over: the next one follows, if it is known.
            self.season = SeasonStore.shared.season(at: now)
        }
        // Also after the settings, which can turn the big races off.
        .task(
            id: BigRaceMoment(
                phase: scenePhase, season: season, timeZone: timeZone, path: path, settings: reminders.settings,
                clockChanged: clockChanged)
        ) {
            guard scenePhase == .active else { return }
            let races = BigRaceStore.shared.races
            let followed = BigRaceStore.shared.followedRaces
            @MainActor func show(_ now: Date) -> Date? {
                upNext = SeasonStore.shared.upNext(at: now, in: timeZone)
                sharedRace = season?.sharedRace(at: now, of: followed, in: timeZone)
                let suggestion = season.map { season in
                    ReminderPlan.bigRaceSuggestion(
                        season: season, bigRaces: races, settings: reminders.settings, now: now, timeZone: timeZone)
                }
                bigRaceSuggestion = suggestion?.race
                return suggestion?.nextChange
            }
            var nextSuggestionChange = show(.now)
            // A week can begin without a change of what comes first.
            while let change = [
                upNext.nextChange, sharedRace?.nextChange, nextSuggestionChange,
                followed.isEmpty ? nil : Day(upNext.now, in: timeZone).end(in: timeZone),
            ].compactMap(\.self).min() {
                guard (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil else { return }
                nextSuggestionChange = show(max(change, .now))
            }
        }
        .onChange(of: path.isEmpty) { reminders.setShowsList(path.isEmpty) }
        .keepsReminders(reminders)
    }

    /// What the reminders depend on, beside their settings.
    private struct Planning: Equatable {
        let phase: ScenePhase
        let season: Season?
    }

    /// What the moments to wait for depend on.
    private struct Moment: Equatable {
        let phase: ScenePhase
        let season: Season?
        let timeZone: TimeZone
    }

    private struct BigRaceMoment: Equatable {
        let phase: ScenePhase
        let season: Season?
        let timeZone: TimeZone
        let path: [Screen]
        let settings: ReminderSettings
        let clockChanged: Date
    }

    @ViewBuilder
    private func destination(_ screen: Screen) -> some View {
        switch screen {
        case .settings: SettingsView { followedSeries = BigRaceStore.shared.activeSeries }
        case .theme: ThemeView()
        case .race(let id): raceView(id)
        case .bigRaces: BigRaceList(now: upNext.now)
        case .bigRace(let id): bigRaceView(id)
        case .series(let series): SeriesView(series: series, season: season, now: upNext.now)
        case .alarm(let session): AlarmView(session: session)
        case .standings: StandingsView(championship: $championship, isFetching: isFetching)
        }
    }

    @ViewBuilder
    private func bigRaceView(_ id: BigRace.ID) -> some View {
        if let race = BigRace.bundled.first(where: { $0.id == id }) {
            // A widget can replace one race with another, which needs a clock of its own.
            BigRaceView(race: race, timeZone: timeZone, linkedSeries: linkedSeries(of: race)).id(id)
        }
    }

    /// The series that this race's screen links to: one that somebody follows, unless they have come from its season.
    private func linkedSeries(of race: BigRace) -> BigRace.Series? {
        let followed = BigRaceStore.shared.activeSeries
        // Not what this screen has led to: its row would go while the season slides over it.
        let before = path.prefix { $0 != .bigRace(race.id) }
        return race.series.flatMap { series in
            followed.contains(series) && !before.contains(.series(series)) ? series : nil
        }
    }

    /// Sets a start that the person has chosen, or goes back to the official one with nil.
    private func setStart(_ start: Date?, of session: SessionKind, in race: Race, of season: Season) throws {
        try SeasonStore.shared.choices.change { choices in
            choices.setStart(start, of: session, in: race, of: season)
        }
        self.season = SeasonStore.shared.season(at: .now)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await reminders.sync() }
        Task { await WatchLink.shared.send() }
    }

    @ViewBuilder
    private func raceView(_ id: Race.ID) -> some View {
        if let season, let race = season.races.first(where: { $0.id == id }) {
            RaceView(race: race, outlook: season.outlook(at: now, in: timeZone)) { start, session in
                try setStart(start, of: session, in: race, of: season)
            }
        } else {
            // A new calendar can come while the race is open.
            ContentUnavailableView("This race is no longer in the calendar", systemImage: "calendar")
                .posterScreen()
        }
    }
}

extension SeasonUpdater {
    /// Nil when the app is only running to host its tests, which must not use the network.
    static let live: SeasonUpdater? = {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return nil }
        return SeasonUpdater(store: .shared, client: JolpicaClient(userAgent: AppIdentity.current.userAgent))
    }()
}

#Preview {
    HomeView()
        .environment(ThemeModel())
        .environment(ReminderModel())
        .environment(StandingsModel())
}
