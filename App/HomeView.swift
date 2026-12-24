import ParcFermeKit
import SwiftUI
import WidgetKit

/// The next race as a poster, and the season below it.
struct HomeView: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(ReminderModel.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var season = SeasonStore.shared.season(at: .now)
    /// Only for the big race. The season above has everything else.
    @State private var upNext = SeasonStore.shared.upNext(at: .now)
    @State private var standings = Self.readStandings()
    @State private var championship = Championship.drivers
    /// The moment that the screens show. Stored, and not read while drawing: each new moment gives the poster a new
    /// schedule, which draws it again.
    @State private var now = Date.now
    /// Passed down, because a row whose race has not changed is not drawn again when the device moves to another zone.
    @State private var timeZone = TimeZone.current
    @State private var path: [Screen] = []
    @State private var hasWidget = true
    @State private var isFetching = false

    /// What the path can hold. A tap on a widget empties it, so every link of this screen belongs here.
    enum Screen: Hashable {
        case settings, theme, standings, bigRaces
        case race(Race.ID)
        case bigRace(BigRace.ID)
        case alarm(SessionReference)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let season {
                    SeasonList(
                        season: season, now: now, bigRace: upNext.bigRace, showsWidgetHint: !hasWidget)
                } else {
                    ContentUnavailableView("No calendar yet", systemImage: "calendar")
                        .posterTitle(themes.theme.line)
                        .posterScreen()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Screen.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem {
                    NavigationLink(value: Screen.theme) {
                        Label("Theme", systemImage: "paintpalette")
                    }
                }
                ToolbarItem {
                    NavigationLink(value: Screen.standings) {
                        Label("Standings", systemImage: "trophy")
                    }
                }
            }
            .navigationDestination(for: Screen.self) { screen in
                Group { destination(screen) }
                    .tint(themes.theme.tint(for: colorScheme))
            }
        }
        // For the bar's own buttons, which take it from here.
        .tint(themes.theme.onScreen(in: colorScheme).accent)
        .environment(\.timeZone, timeZone)
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in timeZone = .current }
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
            season = SeasonStore.shared.season(at: .now)
            standings = Self.readStandings()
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
                standings = Self.readStandings()
                WidgetCenter.shared.reloadAllTimelines()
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
        .task(id: BigRaceMoment(phase: scenePhase, season: season, timeZone: timeZone, path: path)) {
            guard scenePhase == .active else { return }
            upNext = SeasonStore.shared.upNext(at: .now, in: timeZone)
            while let change = upNext.nextChange {
                guard (try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow))) != nil else { return }
                upNext = SeasonStore.shared.upNext(at: max(change, .now), in: timeZone)
            }
        }
        .onChange(of: path.isEmpty) { reminders.setShowsList(path.isEmpty) }
        .keepsReminders(reminders)
    }

    private static func readStandings() -> [Championship: StandingsOutlook] {
        Dictionary(
            uniqueKeysWithValues: Championship.allCases.map { ($0, SeasonStore.shared.standings($0, at: .now)) })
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
    }

    @ViewBuilder
    private func destination(_ screen: Screen) -> some View {
        switch screen {
        case .settings: SettingsView()
        case .theme: ThemeView()
        case .race(let id): raceView(id)
        case .bigRaces: BigRaceList(now: upNext.now)
        case .bigRace(let id): bigRaceView(id)
        case .alarm(let session): AlarmView(session: session)
        case .standings: StandingsView(championship: $championship, outlooks: standings, isFetching: isFetching)
        }
    }

    @ViewBuilder
    private func bigRaceView(_ id: BigRace.ID) -> some View {
        if let race = BigRace.bundled.first(where: { $0.id == id }) {
            // A widget can replace one race with another, which needs a clock of its own.
            BigRaceView(race: race, timeZone: timeZone).id(id)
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

private struct SeasonList: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(\.colorScheme) private var colorScheme
    let season: Season
    let now: Date
    let bigRace: BigRaceOutlook?
    let showsWidgetHint: Bool

    var body: some View {
        let theme = themes.theme.onScreen(in: colorScheme)
        // The season starts with the race that is next, which is the poster. What is over comes last, the latest first.
        let outlook = season.outlook(at: now)
        let next = outlook.session?.race
        let coming = season.races.filter { !$0.isOver(at: now) && $0.id != next?.id }
        let past = Array(season.races.filter { $0.isOver(at: now) }.reversed())
        List {
            Group {
                Group {
                    if let next {
                        NavigationLink(value: HomeView.Screen.race(next.id)) {
                            VStack(alignment: .leading, spacing: 0) {
                                poster(theme)
                                NextRaceDetails(race: next, isUnderWay: outlook.isUnderWay)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    } else {
                        poster(theme)
                    }
                }
                .listRowSeparator(.hidden, edges: .top)
                StartNewsSection()
                AlarmSection()
                if let bigRace {
                    NavigationLink(value: HomeView.Screen.bigRace(bigRace.race.id)) { BigRaceRow(outlook: bigRace) }
                        .navigationLinkIndicatorVisibility(.hidden)
                }
                if showsWidgetHint {
                    Text("To add the widget, touch and hold the Home Screen, then tap the brush and Add Widget.")
                        .font(.footnote)
                }
                ForEach(coming) { race in
                    NavigationLink(value: HomeView.Screen.race(race.id)) { RaceRow(race: race, accent: theme.accent) }
                        .navigationLinkIndicatorVisibility(.hidden)
                }
                if !past.isEmpty {
                    PosterHeading(text: "Past races")
                    ForEach(past) { race in
                        NavigationLink(value: HomeView.Screen.race(race.id)) { PastRaceRow(race: race) }
                            .navigationLinkIndicatorVisibility(.hidden)
                    }
                }
                footer
            }
            .posterRow(theme)
            PosterFoot(theme: theme)
                .listRowInsets(EdgeInsets())
                .listRowBackground(theme.field)
                .listRowSeparator(.hidden)
        }
        .posterTitle(themes.theme.line)
        .posterScreen()
    }

    private func poster(_ theme: Theme) -> some View {
        SeasonPoster(theme: theme, season: season, now: now)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if season.isOver(at: now) {
                Text("The \(String(season.year)) season is over. The next one appears here when its calendar is out.")
            }
            SourceText(source: season.source)
            Text("Unofficial. Not associated with Formula 1.")
        }
        .font(.footnote)
        .listRowSeparator(.hidden, edges: .bottom)
    }
}

/// What the poster does not say about its race.
private struct NextRaceDetails: View {
    let race: Race
    /// The poster then says which session is on, in place of when the race is.
    let isUnderWay: Bool

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(facts.joined(separator: " · "))
            if race.status == .scheduled { RaceTimeLabels(race: race) }
            if let note = race.note { Text(note) }
        }
        .font(.subheadline)
        .quiet()
    }

    private var facts: [String] {
        var facts = [race.dateText(in: timeZone)]
        if isUnderWay { facts.append(String(localized: "Race \(race.raceTimeText(in: timeZone))")) }
        if race.isSprintWeekend { facts.append(String(localized: "Sprint")) }
        return facts
    }
}

/// Whether the race's time is the viewer's own, and whether it is at night.
private struct RaceTimeLabels: View {
    let race: Race

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        if race.sessions.last(where: { $0.kind == .race })?.own != nil { OwnTimeLabel() }
        if let night = race.raceTime?.start?.nightName(in: timeZone) { NightLabel(night: night) }
    }
}

private struct RaceRow: View {
    let race: Race
    let accent: Color

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        PosterDayRow(day: day, country: race.status == .cancelled ? nil : race.country) {
            Group {
                if let day {
                    Text("\(Text(day, format: Date.FormatStyle(timeZone: timeZone).month())) · \(race.shortName)")
                } else {
                    Text(race.shortName)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(accent)
            .accessibilityHidden(true)
            Text(race.locality)
                .strikethrough(race.status == .cancelled)
                .font(.posterTitle)
                .accessibilityLabel(race.spokenName(withPlace: true))
            Group {
                switch race.status {
                case .scheduled:
                    time
                    RaceTimeLabels(race: race)
                case .notConfirmed: Text("\(dates) · Not confirmed")
                case .cancelled: Text("\(dates) · Cancelled")
                }
                if let note = race.note, race.status != .cancelled { Text(note) }
            }
            .font(.subheadline)
            .quiet()
        }
        .accessibilityElement(children: .combine)
    }

    private var day: Date? { race.raceTime?.day(in: timeZone).noon(in: timeZone) }
    private var dates: String { race.dateText(in: timeZone) }

    @ViewBuilder private var time: some View {
        let start = race.raceTimeText(in: timeZone)
        if race.isSprintWeekend {
            Text("\(start) · Sprint").accessibilityLabel("\(dates), Race \(start), Sprint weekend")
        } else {
            Text(start).accessibilityLabel("\(dates), Race \(start)")
        }
    }
}

/// A race that is over: its name and its dates.
private struct PastRaceRow: View {
    let race: Race

    @Environment(\.timeZone) private var timeZone

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                name.lineLimit(1)
                Spacer(minLength: 8)
                dates
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                dates
            }
        }
        .quiet()
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(race.name).strikethrough(race.status == .cancelled)
    }

    private var dates: some View {
        race.status == .cancelled ? Text("Cancelled") : Text(race.dateText(in: timeZone))
    }
}

/// Where the calendar comes from. The API's license asks for the credit.
struct SourceText: View {
    let source: Season.Source

    var body: some View {
        switch source {
        case .bundled(let day):
            Text(
                """
                Calendar and times as published by the FIA on \
                \(day.noon(in: .current), format: .dateTime.day().month().year()).
                """)
        case .api(let date):
            Text(
                """
                Race data adapted from [Jolpica F1](https://github.com/jolpica/jolpica-f1), \
                [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). \
                Updated \(date, format: .dateTime.day().month().hour().minute()).
                """)
        }
    }
}

#Preview {
    HomeView()
        .environment(ThemeModel())
        .environment(ReminderModel())
}
