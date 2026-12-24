import ParcFermeKit
import SwiftUI
import WidgetKit

/// The season as a plain list.
struct HomeView: View {
    @Environment(ThemeModel.self) private var themes
    @Environment(ReminderModel.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var season = SeasonStore.shared.season(at: .now)
    @State private var standings = Self.readStandings()
    @State private var championship = Championship.drivers
    @State private var path: [Screen] = []
    @State private var openedRace: Race.ID?
    @State private var hasWidget = true

    /// What the path can hold. A tap on a widget empties it, so every link of this screen belongs here.
    enum Screen: Hashable {
        case settings, theme, standings
        case alarm(SessionReference)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let season {
                    SeasonList(
                        season: season, now: .now, showsWidgetHint: !hasWidget,
                        standings: standings[championship]?.label, openedRace: $openedRace)
                } else {
                    ContentUnavailableView("No calendar yet", systemImage: "calendar")
                }
            }
            .navigationTitle(AppIdentity.current.displayName)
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
            }
            .navigationDestination(for: Screen.self) { screen in
                switch screen {
                case .settings: SettingsView()
                case .theme: ThemeView()
                case .alarm(let session): AlarmView(session: session)
                case .standings: StandingsView(championship: $championship, outlooks: standings)
                }
            }
        }
        .tint(themes.theme.tint(for: colorScheme))
        .onOpenURL { link in
            if let championship = Championship(link: link) {
                self.championship = championship
                path = [.standings]
            } else {
                path = []
                openedRace = Race.id(in: link)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            season = SeasonStore.shared.season(at: .now)
            standings = Self.readStandings()
            hasWidget = (try? await WidgetCenter.shared.currentConfigurations().isEmpty) != true
            await reminders.sync()
            if await SeasonUpdater.live?.refresh() == true {
                season = SeasonStore.shared.season(at: .now)
                WidgetCenter.shared.reloadAllTimelines()
                await reminders.sync()
            }
            // After the calendar, which says whether there is a new result.
            if await SeasonUpdater.live?.refresh(.standings) == true {
                standings = Self.readStandings()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        .keepsReminders(reminders)
    }

    private static func readStandings() -> [Championship: StandingsOutlook] {
        Dictionary(
            uniqueKeysWithValues: Championship.allCases.map { ($0, SeasonStore.shared.standings($0, at: .now)) })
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
    let season: Season
    let now: Date
    let showsWidgetHint: Bool
    let standings: StandingsOutlook.Label?
    /// The race that a tap on a widget asked for. Cleared once it has been shown.
    @Binding var openedRace: Race.ID?

    var body: some View {
        ScrollViewReader { list in
            content.task(id: openedRace) {
                guard let openedRace else { return }
                withAnimation { list.scrollTo(openedRace, anchor: .center) }
                // Cancelled when another race is opened: that one stays highlighted.
                guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                withAnimation { self.openedRace = nil }
            }
        }
    }

    private var content: some View {
        List {
            ThemeBanner(theme: themes.theme, season: season, now: now)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            AlarmSection()
            Section {
                NavigationLink(value: HomeView.Screen.standings) {
                    LabeledContent("Standings") {
                        if let standings { Text(standings.text) }
                    }
                }
            }
            Section {
                ForEach(season.races) { race in
                    RaceRow(race: race, isOver: race.isOver(at: now))
                        .listRowBackground(race.id == openedRace ? Rectangle().fill(.tint.opacity(0.25)) : nil)
                }
            } header: {
                VStack(alignment: .leading, spacing: 8) {
                    if showsWidgetHint {
                        Text("To add the widget, touch and hold the Home Screen, then tap Edit.")
                            .font(.footnote)
                            .fontWeight(.regular)
                    }
                    Text("\(String(season.year)) season")
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if season.isOver(at: now) {
                        Text("The season is over. The next one appears here when its calendar is out.")
                    }
                    SourceText(source: season.source)
                    Text("Unofficial. Not associated with Formula 1.")
                }
                .padding(.top, 8)
            }
        }
    }
}

private struct RaceRow: View {
    let race: Race
    let isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(race.name)
                    .font(.headline)
                    .strikethrough(race.status == .cancelled)
                Spacer(minLength: 8)
                if race.isSprintWeekend {
                    Text("Sprint")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Text("\(race.locality), \(race.country)")
                .foregroundStyle(.secondary)
            switch race.status {
            case .scheduled:
                Text("\(race.dateText()) · Race \(race.raceTimeText())")
            case .notConfirmed:
                Text("\(race.dateText()) · Not confirmed")
            case .cancelled:
                Text("\(race.dateText()) · Cancelled")
            }
            if let note = race.note, race.status != .cancelled, !isOver {
                Text(note)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .foregroundStyle(isOver || race.status == .cancelled ? .secondary : .primary)
        .accessibilityElement(children: .combine)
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
